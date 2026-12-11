import Foundation
import Observation

@MainActor
@Observable
final class LibraryCoordinator {
    private struct Submission {
        let sourceTitle: String
        let mode: SubmittedPlayback.Mode
        let entries: [LibraryEntry]
        let generation: LibraryGeneration
        let isCurrent: () -> Bool

        func record(startFailed: Bool) -> SubmittedPlayback {
            SubmittedPlayback(sourceTitle: sourceTitle, mode: mode, entries: entries, startFailed: startFailed)
        }
    }

    private struct SubmissionRetry {
        let submission: Submission
        let startOnly: Bool
        let message: String
        let expectedSongID: String?
    }

    private(set) var authorizationStatus: LibraryAuthorizationStatus = .notDetermined
    private(set) var snapshot: LibrarySnapshot?
    private(set) var submittedPlayback: SubmittedPlayback?
    private(set) var isSubmittingQueue = false

    var isLoadingLibrary: Bool { loadID != nil }
    var submissionFailure: (message: String, startOnly: Bool)? {
        guard let pendingRetry, pendingRetry.submission.isCurrent() else { return nil }
        return (pendingRetry.message, pendingRetry.startOnly)
    }

    private let player: any MusicPlaying
    private let authorization: any LibraryAuthorizing
    private let library: any LibraryLoading
    private let orderEntries: ([LibraryEntry]) -> [LibraryEntry]
    private var loadID: UUID?
    private var contentsID = UUID()
    private var pendingRetry: SubmissionRetry?
    private var observedSongID: String?
    private var observedSongRevision = UUID()

    init(
        authorization: any LibraryAuthorizing,
        library: any LibraryLoading,
        player: any MusicPlaying,
        orderEntries: @escaping ([LibraryEntry]) -> [LibraryEntry]
    ) {
        self.authorization = authorization
        self.library = library
        self.player = player
        self.orderEntries = orderEntries
    }

    func launch() async throws {
        guard checkAuthorization() else { return }
        try Task.checkCancellation()
        let request = UUID()
        loadID = request
        defer {
            if loadID == request {
                loadID = nil
            }
        }

        let result: Result<LibrarySnapshot, Error>
        do {
            result = .success(try await library.load())
        } catch {
            result = .failure(error)
        }
        guard checkAuthorization(), loadID == request else { return }
        try Task.checkCancellation()
        let loaded = try result.get()
        if loaded.entries != snapshot?.entries {
            clearSubmission()
        }
        if loaded.generation != snapshot?.generation {
            clearSubmissionRetry()
        }
        snapshot = loaded
    }

    func shuffleLibrary() async throws {
        guard checkAuthorization(), let snapshot else { return }
        try await submit(.smartShuffle, rows: snapshot.entries, sourceTitle: "Library", generation: snapshot.generation)
    }

    /// `isCurrent` allows a collection to validate its detail revision in the same turn as submission.
    func submit(
        _ selection: PlaybackSelection,
        rows: [LibraryEntry],
        sourceTitle: String,
        generation: LibraryGeneration,
        isCurrent: @escaping () -> Bool = { true }
    ) async throws {
        guard checkAuthorization(), !isLoadingLibrary, !isSubmittingQueue else { return }
        clearSubmissionRetry()
        guard snapshot?.generation == generation, isCurrent() else { return }
        try Task.checkCancellation()
        let order = selection.resolve(rows, order: orderEntries)
        guard !order.isEmpty else { return }
        let mode: SubmittedPlayback.Mode = selection == .smartShuffle ? .smartShuffle : .play
        let submission = Submission(sourceTitle: sourceTitle, mode: mode, entries: order,
                                    generation: generation, isCurrent: isCurrent)
        try await execute(submission, startOnly: false)
    }

    func retrySubmission() async throws {
        guard checkAuthorization(), !isLoadingLibrary, !isSubmittingQueue, let pendingRetry else { return }
        clearSubmissionRetry()
        let submission = pendingRetry.submission
        guard snapshot?.generation == submission.generation, submission.isCurrent() else { return }
        try await execute(submission, startOnly: pendingRetry.startOnly)
    }

    func clearSubmissionRetry() {
        pendingRetry = nil
    }

    func observeCurrentSong(_ songID: String?) {
        guard let songID else { return }
        if songID != observedSongID {
            observedSongID = songID
            observedSongRevision = UUID()
        }
        if let expected = pendingRetry?.expectedSongID, expected != songID {
            clearSubmissionRetry()
        }
    }

    private func execute(_ submission: Submission, startOnly: Bool) async throws {
        try Task.checkCancellation()
        isSubmittingQueue = true
        defer { isSubmittingQueue = false }
        let source = contentsID
        let initialSongRevision = observedSongRevision
        let initialSongID = observedSongID
        let result: Result<Void, Error>
        do {
            if startOnly {
                try await player.play()
            } else {
                try await player.submitQueue(submission.entries, generation: submission.generation)
            }
            result = .success(())
        } catch {
            result = .failure(error)
        }

        guard checkAuthorization(), contentsID == source else { return }
        switch result {
        case .success:
            submittedPlayback = submission.record(startFailed: false)
        case .failure(let error):
            let prepared = startOnly || error is PreparedQueuePlaybackError
            if prepared {
                submittedPlayback = submission.record(startFailed: true)
            }
            let expected = prepared ? submission.entries.first?.songID : initialSongID
            let differentSongObserved = observedSongRevision != initialSongRevision
                && expected != nil && expected != observedSongID
            let cancelled = Task.isCancelled || error is CancellationError
                || (error as? PreparedQueuePlaybackError)?.cause is CancellationError
            if !cancelled, !differentSongObserved,
               snapshot?.generation == submission.generation, submission.isCurrent() {
                pendingRetry = SubmissionRetry(submission: submission, startOnly: prepared,
                                               message: error.localizedDescription, expectedSongID: expected)
            }
            throw error
        }
    }

    private func clearSubmission() {
        contentsID = UUID()
        submittedPlayback = nil
        clearSubmissionRetry()
    }

    @discardableResult
    func checkAuthorization() -> Bool {
        let status = authorization.status
        let statusChanged = authorizationStatus != status
        authorizationStatus = status
        guard status == .authorized else {
            if statusChanged || snapshot != nil || loadID != nil {
                library.invalidate()
                clearSubmission()
            }
            loadID = nil
            snapshot = nil
            return false
        }
        return true
    }
}
