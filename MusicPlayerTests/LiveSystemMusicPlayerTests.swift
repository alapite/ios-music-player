import Combine
import Foundation
import MusicKit
import Testing
import UIKit
@testable import MusicPlayer

typealias KitPlayer = MusicKit.MusicPlayer

@MainActor
struct LiveSystemMusicPlayerTests {
    @Test func submitsTheExactOrderIncludingRepeatedSongIDs() async throws {
        let store = LiveSongStore()
        let first = try MusicKitFixture.song("first")
        let second = try MusicKitFixture.song("second")
        let generation = store.publish([first, second])
        let fixture = Fixture(store: store)
        let entries = [
            LibraryFixture.entry("copy-2", songID: "second"),
            LibraryFixture.entry("first"),
            LibraryFixture.entry("copy-1", songID: "second"),
        ]

        try await fixture.adapter.submitQueue(entries, generation: generation)

        #expect(fixture.driver.commands == [.disableShuffle, .replace([second, first, second]), .play])
        #expect(fixture.driver.shuffleMode == .off)
    }

    @Test func resolutionFailuresLeaveTheQueueAndNativeShuffleAlone() async throws {
        let store = LiveSongStore()
        let song = try MusicKitFixture.song("first")
        let generation = store.publish([song])
        let fixture = Fixture(store: store)

        await #expect(throws: LiveSongStore.ResolutionError.missingSong("missing")) {
            try await fixture.adapter.submitQueue(
                [LibraryFixture.entry("first"), LibraryFixture.entry("missing")],
                generation: generation
            )
        }
        _ = store.publish([song])
        await #expect(throws: LiveSongStore.ResolutionError.staleGeneration) {
            try await fixture.adapter.submitQueue([LibraryFixture.entry("first")], generation: generation)
        }

        #expect(fixture.driver.commands.isEmpty)
        #expect(fixture.driver.shuffleMode == .songs)
    }

    @Test func emptySubmissionLeavesTheCurrentSessionAlone() async throws {
        let store = LiveSongStore()
        let generation = store.publish([])
        let fixture = Fixture(store: store)

        await #expect(throws: LiveSystemMusicPlayer.Rejection.emptyQueue) {
            try await fixture.adapter.submitQueue([], generation: generation)
        }

        #expect(fixture.driver.commands.isEmpty)
    }

    @Test func failedPlayReportsTheCauseAndRetryUsesThePreparedQueue() async throws {
        let fixture = Fixture()
        let song = try MusicKitFixture.song("first")
        let generation = fixture.store.publish([song])
        fixture.driver.playError = .unavailable

        do {
            try await fixture.adapter.submitQueue([LibraryFixture.entry("first")], generation: generation)
            Issue.record("A failed playback start must be reported.")
        } catch let error as PreparedQueuePlaybackError {
            #expect(error.cause as? RecordingPlaybackDriver.Failure == .unavailable)
        }
        #expect(fixture.driver.commands == [.disableShuffle, .replace([song]), .play])
        #expect(fixture.driver.shuffleMode == .off)

        fixture.driver.playError = nil
        try await fixture.adapter.play()

        #expect(fixture.driver.commands == [.disableShuffle, .replace([song]), .play, .play])
        #expect(fixture.driver.shuffleMode == .off)
    }

    @Test func overlappingShuffleCannotReplaceTheQueueDuringPlaybackStart() async throws {
        let fixture = Fixture()
        let first = try MusicKitFixture.song("first")
        let second = try MusicKitFixture.song("second")
        let generation = fixture.store.publish([first, second])
        fixture.driver.beforePlayCompletes = {
            await #expect(throws: LiveSystemMusicPlayer.Rejection.submissionInProgress) {
                try await fixture.adapter.submitQueue([LibraryFixture.entry("second")], generation: generation)
            }
        }

        try await fixture.adapter.submitQueue([LibraryFixture.entry("first")], generation: generation)
        #expect(fixture.driver.commands == [.disableShuffle, .replace([first]), .play])

        try await fixture.adapter.submitQueue([LibraryFixture.entry("second")], generation: generation)
        #expect(fixture.driver.commands == [.disableShuffle, .replace([first]), .play, .disableShuffle, .replace([second]), .play])
    }

    @Test func canceledSubmissionDoesNotTouchThePlayer() async throws {
        let fixture = Fixture()
        let generation = fixture.store.publish([try MusicKitFixture.song("first")])
        let submission = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await fixture.adapter.submitQueue([LibraryFixture.entry("first")], generation: generation)
        }

        await #expect(throws: CancellationError.self) { try await submission.value }
        #expect(fixture.driver.commands.isEmpty)
    }

    @Test func transportDelegatesWithoutUndoingLaterNativeShuffleChanges() async throws {
        let fixture = Fixture()
        let song = try MusicKitFixture.song("first")
        let generation = fixture.store.publish([song])
        try await fixture.adapter.submitQueue([LibraryFixture.entry("first")], generation: generation)
        fixture.driver.shuffleMode = .songs

        fixture.adapter.pause()
        try await fixture.adapter.skipToNextEntry()
        try await fixture.adapter.skipToPreviousEntry()
        try await fixture.adapter.play()

        #expect(Array(fixture.driver.commands.suffix(4)) == [.pause, .skip, .previous, .play])
        #expect(fixture.driver.shuffleMode == .songs)
    }

    @Test func initialObservationReportsTheExistingSessionWithoutCommands() async throws {
        let fixture = Fixture()
        let outsideSong = try MusicKitFixture.song("outside", title: "Already Playing", artist: "External Artist")
        fixture.driver.currentEntry = KitPlayer.Queue.Entry(outsideSong)
        fixture.driver.playbackStatus = .playing

        var states = fixture.adapter.playbackStates().makeAsyncIterator()
        let state = await states.next()

        #expect(state == PlaybackState(status: .playing, songID: "outside", title: "Already Playing", artist: "External Artist"))
        #expect(fixture.driver.commands.isEmpty)
    }

    @Test func observationIncludesAvailableArtwork() async throws {
        let fixture = Fixture()
        let song = try MusicKitFixture.song("covered", metadata: [
            "artwork": ["url": "https://example.com/{w}x{h}.jpg", "width": 1200, "height": 1200],
        ])
        fixture.driver.currentEntry = KitPlayer.Queue.Entry(song)

        var states = fixture.adapter.playbackStates().makeAsyncIterator()

        #expect(await states.next()?.artworkURL?.absoluteString == "https://example.com/160x160.jpg")
    }

    @Test func observationReportsExternalPauseAndSkipAfterSubmittingAQueue() async throws {
        let fixture = Fixture()
        let song = try MusicKitFixture.song("first")
        let external = try MusicKitFixture.song("external", title: "External Skip")
        let generation = fixture.store.publish([song])
        try await fixture.adapter.submitQueue([LibraryFixture.entry("first")], generation: generation)
        fixture.driver.currentEntry = KitPlayer.Queue.Entry(song)
        fixture.driver.playbackStatus = .playing
        var states = fixture.adapter.playbackStates().makeAsyncIterator()
        #expect(await states.next()?.status == .playing)

        fixture.driver.playbackStatus = .paused
        fixture.driver.emitChange()
        let paused = await states.next()
        #expect(paused?.status == .paused)
        #expect(paused?.songID == "first")

        fixture.driver.currentEntry = KitPlayer.Queue.Entry(external)
        fixture.driver.emitChange()
        let skipped = await states.next()
        #expect(skipped?.songID == "external")
        #expect(skipped?.title == "External Skip")
        #expect(fixture.driver.commands == [.disableShuffle, .replace([song]), .play])
    }

    @Test func foregroundActivationRereadsStateWithoutChangingThePlayer() async throws {
        let fixture = Fixture()
        var states = fixture.adapter.playbackStates().makeAsyncIterator()
        #expect(await states.next() == PlaybackState(status: .stopped, songID: nil, title: nil, artist: nil))

        fixture.driver.currentEntry = KitPlayer.Queue.Entry(try MusicKitFixture.song("background-skip"))
        fixture.driver.playbackStatus = .paused
        fixture.notifications.post(name: UIApplication.didBecomeActiveNotification, object: nil)

        let refreshed = await states.next()
        #expect(refreshed?.songID == "background-skip")
        #expect(refreshed?.status == .paused)
        #expect(fixture.driver.commands.isEmpty)
    }

    @Test func submitsAllTenThousandEntriesInOrderToTheRecordingPlayer() async throws {
        let fixture = Fixture()
        let library = PaginatedLibraryFixture()
        let generation = fixture.store.publish(try library.songPages().flatMap { $0 })
        let order = Array(library.entryPages.flatMap { $0 }.reversed())

        try await fixture.adapter.submitQueue(order, generation: generation)

        #expect(fixture.driver.commands.count == 3)
        guard case let .replace(songs)? = fixture.driver.commands.dropFirst().first else {
            Issue.record("The complete queue should be assigned once before starting playback.")
            return
        }
        #expect(songs.count == 10_000)
        #expect(songs.map(\.id.rawValue) == order.map(\.songID))
    }

    #if DEBUG
    @Test func traceRecordsResolvedSongOrderAndSurvivesPlaybackFailure() async throws {
        let fixture = Fixture()
        let first = try MusicKitFixture.song("first", title: "First Title")
        let second = try MusicKitFixture.song("second", title: "Second Title")
        let generation = fixture.store.publish([first, second])
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let trace = try #require(QueueSubmissionTrace.requested(arguments: ["-traceShuffleQueue"], directory: directory))
        fixture.adapter.queueSubmissionTrace = trace
        fixture.driver.playError = .unavailable

        await #expect(throws: PreparedQueuePlaybackError.self) {
            try await fixture.adapter.submitQueue([
                LibraryFixture.entry("second-copy", songID: "second", title: "Displayed title"),
                LibraryFixture.entry("first"),
                LibraryFixture.entry("second"),
            ], generation: generation)
        }

        let original = try Data(contentsOf: trace.fileURL)
        let report = try TraceReport.decode(original)
        #expect(report.count == 3)
        #expect(report.songs.map(\.songID) == ["second", "first", "second"])
        #expect(report.songs.map(\.title) == ["Second Title", "First Title", "Second Title"])

        fixture.driver.playError = nil
        try await fixture.adapter.play()

        #expect(try Data(contentsOf: trace.fileURL) == original)
    }

    @Test func rejectedQueueLeavesTheLastSuccessfulSubmissionTraceIntact() async throws {
        let fixture = Fixture()
        let generation = fixture.store.publish([try MusicKitFixture.song("first")])
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let trace = try #require(QueueSubmissionTrace.requested(arguments: ["-traceShuffleQueue"], directory: directory))
        fixture.adapter.queueSubmissionTrace = trace
        try await fixture.adapter.submitQueue([LibraryFixture.entry("first")], generation: generation)
        let original = try Data(contentsOf: trace.fileURL)

        await #expect(throws: LiveSongStore.ResolutionError.missingSong("missing")) {
            try await fixture.adapter.submitQueue([LibraryFixture.entry("missing")], generation: generation)
        }

        #expect(try Data(contentsOf: trace.fileURL) == original)
    }

    @Test func unavailableTraceDirectoryDoesNotPreventPlayback() async throws {
        let fixture = Fixture()
        let song = try MusicKitFixture.song("first")
        let generation = fixture.store.publish([song])
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try Data().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let trace = try #require(QueueSubmissionTrace.requested(arguments: ["-traceShuffleQueue"], directory: file))
        fixture.adapter.queueSubmissionTrace = trace

        try await fixture.adapter.submitQueue([LibraryFixture.entry("first")], generation: generation)

        #expect(fixture.driver.commands == [.disableShuffle, .replace([song]), .play])
        #expect(!FileManager.default.fileExists(atPath: trace.fileURL.path))
    }
    #endif
}

#if DEBUG
private struct TraceReport: Decodable {
    struct Song: Decodable {
        let songID: String
        let title: String
    }

    let submittedAt: Date
    let count: Int
    let songs: [Song]

    static func decode(_ data: Data) throws -> Self {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Self.self, from: data)
    }
}
#endif

@MainActor
private struct Fixture {
    let store: LiveSongStore
    let driver = RecordingPlaybackDriver()
    let notifications = NotificationCenter()
    let adapter: LiveSystemMusicPlayer

    init(store: LiveSongStore = LiveSongStore()) {
        self.store = store
        adapter = LiveSystemMusicPlayer(store: store, driver: driver, notifications: notifications)
    }
}

@MainActor
final class RecordingPlaybackDriver: SystemPlaybackDriving {
    enum Command: Equatable {
        case disableShuffle
        case replace([Song])
        case play
        case pause
        case skip
        case previous
    }

    enum Failure: Error {
        case unavailable
    }

    private let changes = PassthroughSubject<Void, Never>()
    private(set) var commands: [Command] = []
    var playbackStatus: KitPlayer.PlaybackStatus = .stopped
    var currentEntry: KitPlayer.Queue.Entry?
    var shuffleMode: KitPlayer.ShuffleMode = .songs
    var playError: Failure?
    var beforePlayCompletes: (@MainActor () async -> Void)?

    func disableShuffle() {
        commands.append(.disableShuffle)
        shuffleMode = .off
    }

    func replaceQueue(with songs: [Song]) {
        commands.append(.replace(songs))
    }

    func play() async throws {
        commands.append(.play)
        let beforePlayCompletes = beforePlayCompletes
        self.beforePlayCompletes = nil
        await beforePlayCompletes?()
        if let playError { throw playError }
    }

    func pause() { commands.append(.pause) }
    func skipToNextEntry() async throws { commands.append(.skip) }
    func skipToPreviousEntry() async throws { commands.append(.previous) }

    func observeChanges(_ onChange: @escaping @MainActor () -> Void) -> AnyCancellable {
        changes.sink { _ in onChange() }
    }

    func refreshObservation() { emitChange() }
    func emitChange() { changes.send() }
}
