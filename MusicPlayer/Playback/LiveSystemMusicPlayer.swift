import Combine
import Foundation
import MusicKit
import UIKit

@MainActor
final class LiveSystemMusicPlayer: MusicPlaying {
    enum Rejection: Error, Equatable {
        case emptyQueue
        case submissionInProgress
    }

    private let store: LiveSongStore
    private let driver: any SystemPlaybackDriving
    private var submitting = false
    private var observations: [UUID: AnyCancellable] = [:]
    private var foregroundObservation: AnyCancellable?

    #if DEBUG
    var queueSubmissionTrace: QueueSubmissionTrace?
    var diagnostics: PlaybackDiagnostics?
    #endif

    init(
        store: LiveSongStore,
        driver: any SystemPlaybackDriving = SystemMusicPlayerDriver(),
        notifications: NotificationCenter = .default
    ) {
        self.store = store
        self.driver = driver
        foregroundObservation = notifications.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { @Sendable [weak self] _ in
                Task { @MainActor in self?.driver.refreshObservation() }
            }
    }

    func submitQueue(_ entries: [LibraryEntry], generation: LibraryGeneration) async throws {
        guard !submitting else { throw Rejection.submissionInProgress }
        guard !entries.isEmpty else { throw Rejection.emptyQueue }

        #if DEBUG
        var timer = diagnostics?.beginSubmission()
        #endif
        let songs: [Song]
        do {
            songs = try store.resolve(generation: generation, songIDs: entries.map(\.songID))
        } catch {
            #if DEBUG
            if let timer {
                diagnostics?.recordSubmission(count: entries.count, timer: timer, failure: ("resolution failed", error))
            }
            #endif
            throw error
        }
        try Task.checkCancellation()

        submitting = true
        defer { submitting = false }
        #if DEBUG
        timer?.finish("resolution")
        if let timer { diagnostics?.willAssign(entries.map(\.songID), timer: timer) }
        #endif
        // Resolution and assignment share a single main-actor turn.
        driver.disableShuffle()
        driver.replaceQueue(with: songs)
        #if DEBUG
        timer?.finish("assignment")
        let trace = queueSubmissionTrace
        let submittedAt = trace.map { _ in Date.now }
        defer {
            // Write after the play attempt so disk I/O does not delay starting playback.
            if let trace, let submittedAt {
                trace.record(songs, submittedAt: submittedAt)
            }
        }
        #endif
        do {
            try await driver.play()
            #if DEBUG
            timer?.finish("play")
            if let timer { diagnostics?.recordSubmission(count: songs.count, timer: timer) }
            #endif
        } catch {
            #if DEBUG
            timer?.finish("play")
            if let timer {
                diagnostics?.recordSubmission(count: songs.count, timer: timer, failure: ("start failed", error))
            }
            #endif
            throw PreparedQueuePlaybackError(cause: error)
        }
    }

    func playbackStates() -> AsyncStream<PlaybackState> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(
            of: PlaybackState.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.observations[id] = nil }
        }
        var latest = readPlaybackState()
        continuation.yield(latest)
        #if DEBUG
        diagnostics?.recordObservation(latest)
        #endif
        let subscription = driver.observeChanges { [weak self] in
            guard let self else { return }
            let current = self.readPlaybackState()
            guard current != latest else { return }
            latest = current
            #if DEBUG
            diagnostics?.recordObservation(current)
            #endif
            continuation.yield(current)
        }
        observations[id] = AnyCancellable {
            subscription.cancel()
            continuation.finish()
        }
        return stream
    }

    func play() async throws {
        try await reportingFailure(of: "play") { try await driver.play() }
    }

    func pause() {
        driver.pause()
    }

    func skipToNextEntry() async throws {
        try await reportingFailure(of: "next") { try await driver.skipToNextEntry() }
    }

    func skipToPreviousEntry() async throws {
        try await reportingFailure(of: "previous") { try await driver.skipToPreviousEntry() }
    }

    private func reportingFailure(of command: String, _ operation: () async throws -> Void) async throws {
        do {
            try await operation()
        } catch {
            #if DEBUG
            diagnostics?.recordTransportFailure(command, error: error)
            #endif
            throw error
        }
    }

    private func readPlaybackState() -> PlaybackState {
        let entry = driver.currentEntry
        let song: Song?
        if case let .song(resolved)? = entry?.item {
            song = resolved
        } else {
            song = entry?.transientItem as? Song
        }
        return PlaybackState(
            status: Self.status(for: driver.playbackStatus),
            songID: song?.id.rawValue,
            title: entry?.title,
            artist: song?.artistName ?? entry?.subtitle,
            artworkURL: entry?.artwork?.url(width: 160, height: 160)
        )
    }

    private static func status(for status: MusicKit.MusicPlayer.PlaybackStatus) -> PlaybackState.Status {
        switch status {
        case .stopped: .stopped
        case .playing: .playing
        case .paused: .paused
        case .interrupted: .interrupted
        case .seekingForward: .seekingForward
        case .seekingBackward: .seekingBackward
        @unknown default: .unknown
        }
    }
}
