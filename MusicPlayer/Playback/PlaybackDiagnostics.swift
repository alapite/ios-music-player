#if DEBUG
import Foundation
import OSLog

/// An opt-in, local log that narrows a failed device run to a single stage.
/// Each line of the file is one JSON event. Write failures are logged and never reach playback.
@MainActor
final class PlaybackDiagnostics {
    private struct Event: Encodable {
        let at = Date.now
        let kind: String
        var detail: String?
        var counts: [String: Int]?
        var milliseconds: [String: Double]?
        var errors: [String]?
    }

    /// Durations measured while submitting a queue, in milliseconds.
    struct SubmissionTimer {
        fileprivate let tappedAt: ContinuousClock.Instant
        fileprivate var stages: [String: Double] = [:]
        private var stageStart = ContinuousClock.now

        fileprivate init(shuffle: (start: ContinuousClock.Instant, milliseconds: Double)?) {
            tappedAt = shuffle?.start ?? stageStart
            stages["shuffle"] = shuffle?.milliseconds
        }

        mutating func finish(_ stage: String) {
            stages[stage] = PlaybackDiagnostics.milliseconds(since: stageStart)
            stageStart = .now
        }
    }

    let fileURL: URL
    private let encoder = JSONEncoder()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "MusicPlayer", category: "PlaybackDiagnostics")
    private var lastAuthorization: LibraryAuthorizationStatus?
    private var pendingShuffle: (start: ContinuousClock.Instant, milliseconds: Double)?
    private var submittedSongIDs: [String] = []
    private var lastPosition: Int?
    private var lastObservedSongID: String?
    private var awaitingStart: (tappedAt: ContinuousClock.Instant, assignedAt: ContinuousClock.Instant)?

    /// Starts a new log when `-debugPlaybackDiagnostics` is present, replacing the previous launch's file.
    static func requested(arguments: [String], directory: URL = .cachesDirectory) -> PlaybackDiagnostics? {
        guard arguments.contains("-debugPlaybackDiagnostics") else { return nil }
        return PlaybackDiagnostics(fileURL: directory.appending(path: "MusicPlayerDiagnostics.jsonl"))
    }

    private init(fileURL: URL) {
        self.fileURL = fileURL
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        attempt {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: fileURL)
        }
    }

    func recordAuthorization(_ status: LibraryAuthorizationStatus) {
        guard status != lastAuthorization else { return }
        lastAuthorization = status
        write(Event(kind: "authorization", detail: "\(status)"))
    }

    func recordLibraryLoad(discovered: Int, playable: Int, since start: ContinuousClock.Instant) {
        write(Event(kind: "libraryLoaded",
                    counts: ["discovered": discovered, "playable": playable, "excluded": discovered - playable],
                    milliseconds: ["load": Self.milliseconds(since: start)]))
    }

    func recordLibraryFailure(_ error: any Error, discovered: Int, since start: ContinuousClock.Instant) {
        write(Event(kind: "libraryFailed", counts: ["discovered": discovered],
                    milliseconds: ["load": Self.milliseconds(since: start)], errors: Self.codes(for: error)))
    }

    func timingShuffle(_ order: @escaping ([LibraryEntry]) -> [LibraryEntry]) -> ([LibraryEntry]) -> [LibraryEntry] {
        { [self] entries in
            let start = ContinuousClock.now
            let result = order(entries)
            pendingShuffle = (start, Self.milliseconds(since: start))
            return result
        }
    }

    func beginSubmission() -> SubmissionTimer {
        defer { pendingShuffle = nil }
        return SubmissionTimer(shuffle: pendingShuffle)
    }

    /// Call just before assignment, so changes published by the assignment are compared with the new order.
    func willAssign(_ songIDs: [String], timer: SubmissionTimer) {
        submittedSongIDs = songIDs
        lastPosition = nil
        lastObservedSongID = nil
        awaitingStart = (timer.tappedAt, .now)
    }

    func recordSubmission(count: Int, timer: SubmissionTimer, failure: (detail: String, error: any Error)? = nil) {
        write(Event(kind: "submission", detail: failure?.detail, counts: ["submitted": count],
                    milliseconds: timer.stages, errors: failure.map { Self.codes(for: $0.error) }))
    }

    func recordTransportFailure(_ command: String, error: any Error) {
        write(Event(kind: "transportFailed", detail: command, errors: Self.codes(for: error)))
    }

    func recordObservation(_ state: PlaybackState) {
        guard let songID = state.songID else { return }
        if songID != lastObservedSongID {
            lastObservedSongID = songID
            write(Event(kind: "observed", detail: comparison(songID)))
        }
        if let awaitingStart, state.status == .playing, songID == submittedSongIDs.first {
            self.awaitingStart = nil
            write(Event(kind: "started", milliseconds: [
                "tapToPlaying": Self.milliseconds(since: awaitingStart.tappedAt),
                "assignmentToPlaying": Self.milliseconds(since: awaitingStart.assignedAt),
            ]))
        }
    }

    /// The domain and code of an error and its underlying errors. Messages are omitted; they can name songs.
    static func codes(for error: any Error) -> [String] {
        var codes: [String] = []
        var next: (any Error)? = (error as? PreparedQueuePlaybackError)?.cause ?? error
        while let current = next, codes.count < 5 {
            let bridged = current as NSError
            codes.append("\(bridged.domain) \(bridged.code)")
            next = bridged.userInfo[NSUnderlyingErrorKey] as? any Error
        }
        return codes
    }

    private func comparison(_ songID: String) -> String {
        guard !submittedSongIDs.isEmpty else { return "no submission" }
        let expected = (lastPosition ?? -1) + 1
        if submittedSongIDs.indices.contains(expected), submittedSongIDs[expected] == songID {
            lastPosition = expected
            return "matches position \(expected + 1)"
        }
        let expectation = submittedSongIDs.indices.contains(expected) ? "\(expected + 1)" : "the end"
        guard let position = submittedSongIDs.firstIndex(of: songID) else { return "not in submitted order" }
        guard submittedSongIDs.lastIndex(of: songID) == position else {
            return "repeated song, expected \(expectation)"
        }
        lastPosition = position
        return "position \(position + 1), expected \(expectation)"
    }

    private func write(_ event: Event) {
        attempt {
            let line = try encoder.encode(event) + Data("\n".utf8)
            let file = try FileHandle(forWritingTo: fileURL)
            defer { try? file.close() }
            try file.seekToEnd()
            try file.write(contentsOf: line)
        }
    }

    private func attempt(_ operation: () throws -> Void) {
        do {
            try operation()
        } catch {
            logger.error("Could not save playback diagnostics: \(error.localizedDescription, privacy: .private)")
        }
    }

    private nonisolated static func milliseconds(since start: ContinuousClock.Instant) -> Double {
        (ContinuousClock.now - start) / .milliseconds(1)
    }
}
#endif
