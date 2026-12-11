import Foundation
import Observation

@MainActor
@Observable
final class LibraryCoordinator {
    private(set) var authorizationStatus: LibraryAuthorizationStatus = .notDetermined
    private(set) var snapshot: LibrarySnapshot?
    private(set) var submittedPlayback: SubmittedPlayback?
    private(set) var isSubmittingQueue = false

    var isLoadingLibrary: Bool { loadID != nil }

    private let player: any MusicPlaying
    private let authorization: any LibraryAuthorizing
    private let library: any LibraryLoading
    private let orderEntries: ([LibraryEntry]) -> [LibraryEntry]
    private var loadID: UUID?
    private var contentsID = UUID()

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
        snapshot = loaded
    }

    func shuffleLibrary() async throws {
        guard checkAuthorization(), !isLoadingLibrary, !isSubmittingQueue,
              let snapshot, !snapshot.entries.isEmpty else { return }

        isSubmittingQueue = true
        defer { isSubmittingQueue = false }
        let order = orderEntries(snapshot.entries)
        let source = contentsID
        do {
            try await player.submitQueue(order, generation: snapshot.generation)
        } catch let error as LiveSystemMusicPlayer.PreparedQueuePlaybackError {
            recordSubmission(order, source: source, startFailed: true)
            throw error
        }
        recordSubmission(order, source: source, startFailed: false)
    }

    private func recordSubmission(_ order: [LibraryEntry], source: UUID, startFailed: Bool) {
        guard checkAuthorization(), contentsID == source else { return }
        submittedPlayback = SubmittedPlayback(
            sourceTitle: "Library", mode: .smartShuffle, entries: order, startFailed: startFailed
        )
    }

    private func clearSubmission() {
        contentsID = UUID()
        submittedPlayback = nil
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
