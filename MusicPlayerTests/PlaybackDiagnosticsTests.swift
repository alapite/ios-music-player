#if DEBUG
import Foundation
import MusicKit
import Testing
@testable import MusicPlayer

@MainActor
struct PlaybackDiagnosticsTests {
    private enum Failure: Error { case unavailable }

    @Test func diagnosticsAreOptIn() {
        #expect(PlaybackDiagnostics.requested(arguments: ["MusicPlayer"], directory: .temporaryDirectory) == nil)
    }

    @Test func diagnosticsAreOptInForLiveServices() throws {
        let ordinary = try #require(MusicPlayerServices.make(arguments: ["MusicPlayer"]).player as? LiveSystemMusicPlayer)
        let diagnosing = try #require(
            MusicPlayerServices.make(arguments: ["MusicPlayer", "-debugPlaybackDiagnostics"]).player as? LiveSystemMusicPlayer
        )

        #expect(ordinary.diagnostics == nil)
        #expect(diagnosing.diagnostics?.fileURL.lastPathComponent == "MusicPlayerDiagnostics.jsonl")
    }

    @Test func authorizationIsRecordedOnlyWhenItChanges() throws {
        let log = try Log()
        log.diagnostics.recordAuthorization(.notDetermined)
        log.diagnostics.recordAuthorization(.notDetermined)
        log.diagnostics.recordAuthorization(.authorized)

        #expect(try log.events().map(\.detail) == ["notDetermined", "authorized"])
    }

    @Test func libraryLoadSeparatesDiscoveredPlayableAndExcludedSongs() async throws {
        let log = try Log()
        let page = [try MusicKitFixture.song("playable", playable: true), try MusicKitFixture.song("excluded")]
        let loader = LiveLibraryLoader(authorization: Authorized(), store: LiveSongStore()) { offset, _ in offset == 0 ? page : [] }
        loader.diagnostics = log.diagnostics

        _ = try await loader.load()

        let event = try #require(try log.events().first)
        #expect(event.kind == "libraryLoaded")
        #expect(event.counts == ["discovered": 2, "playable": 1, "excluded": 1])
        #expect(event.milliseconds?["load"] != nil)
    }

    @Test func libraryFailureKeepsTheErrorDomainAndCode() async throws {
        let log = try Log()
        let loader = LiveLibraryLoader(authorization: Authorized(), store: LiveSongStore()) { _, _ in
            throw NSError(domain: "MusicKit", code: 42)
        }
        loader.diagnostics = log.diagnostics

        await #expect(throws: NSError.self) { _ = try await loader.load() }

        let event = try #require(try log.events().first)
        #expect(event.kind == "libraryFailed")
        #expect(event.errors == ["MusicKit 42"])
    }

    @Test func submissionTimesEachStageAndComparesObservedSongs() async throws {
        let log = try Log()
        let songs = try ["first", "second", "third"].map { try MusicKitFixture.song($0) }
        let store = LiveSongStore()
        let generation = store.publish(songs)
        let driver = RecordingPlaybackDriver()
        let player = LiveSystemMusicPlayer(store: store, driver: driver, notifications: NotificationCenter())
        player.diagnostics = log.diagnostics
        let states = player.playbackStates()
        let order = log.diagnostics.timingShuffle { $0 }(["first", "second", "third"].map { LibraryFixture.entry($0) })

        try await player.submitQueue(order, generation: generation)
        driver.playbackStatus = .playing
        for song in [songs[0], songs[1], songs[0], try MusicKitFixture.song("external")] {
            driver.currentEntry = MusicKit.MusicPlayer.Queue.Entry(song)
            driver.emitChange()
        }
        withExtendedLifetime(states) {}

        let events = try log.events()
        #expect(events.map(\.kind) == ["submission", "observed", "started", "observed", "observed", "observed"])
        let submission = try #require(events.first)
        #expect(submission.counts == ["submitted": 3])
        #expect(Set(try #require(submission.milliseconds).keys) == ["shuffle", "resolution", "assignment", "play"])
        #expect(events[2].milliseconds?["tapToPlaying"] != nil)
        #expect(events.filter { $0.kind == "observed" }.map(\.detail) == [
            "matches position 1", "matches position 2", "position 1, expected 3", "not in submitted order",
        ])
    }

    @Test func playbackFailureRecordsTheUnderlyingError() async throws {
        let log = try Log()
        let store = LiveSongStore()
        let generation = store.publish([try MusicKitFixture.song("first")])
        let driver = RecordingPlaybackDriver()
        driver.playError = .unavailable
        let player = LiveSystemMusicPlayer(store: store, driver: driver, notifications: NotificationCenter())
        player.diagnostics = log.diagnostics

        await #expect(throws: PreparedQueuePlaybackError.self) {
            try await player.submitQueue([LibraryFixture.entry("first")], generation: generation)
        }
        await #expect(throws: LiveSongStore.ResolutionError.self) {
            try await player.submitQueue([LibraryFixture.entry("missing")], generation: generation)
        }

        let events = try log.events()
        #expect(events.map(\.detail) == ["start failed", "resolution failed"])
        #expect(events.allSatisfy { $0.errors?.isEmpty == false })
    }

    @Test func underlyingErrorsAreListedOutermostFirst() {
        let inner = NSError(domain: "Inner", code: 7)
        let outer = NSError(domain: "Outer", code: 3, userInfo: [NSUnderlyingErrorKey: inner])

        #expect(PlaybackDiagnostics.codes(for: PreparedQueuePlaybackError(cause: outer)) == ["Outer 3", "Inner 7"])
    }

    @Test func anUnwritableLogCannotBlockPlayback() async throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try Data().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let diagnostics = try #require(PlaybackDiagnostics.requested(arguments: ["-debugPlaybackDiagnostics"], directory: file))
        let store = LiveSongStore()
        let generation = store.publish([try MusicKitFixture.song("first")])
        let driver = RecordingPlaybackDriver()
        let player = LiveSystemMusicPlayer(store: store, driver: driver, notifications: NotificationCenter())
        player.diagnostics = diagnostics

        try await player.submitQueue([LibraryFixture.entry("first")], generation: generation)

        #expect(driver.commands.last == .play)
    }

    private struct Authorized: LibraryAuthorizing {
        let status: LibraryAuthorizationStatus = .authorized
        func request() async -> LibraryAuthorizationStatus { status }
    }

    /// A diagnostics log in its own temporary directory.
    @MainActor
    private struct Log {
        struct Event: Decodable {
            let kind: String
            let detail: String?
            let counts: [String: Int]?
            let milliseconds: [String: Double]?
            let errors: [String]?
        }

        let diagnostics: PlaybackDiagnostics

        init() throws {
            let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
            diagnostics = try #require(
                PlaybackDiagnostics.requested(arguments: ["-debugPlaybackDiagnostics"], directory: directory)
            )
        }

        func events() throws -> [Event] {
            try Data(contentsOf: diagnostics.fileURL).split(separator: UInt8(ascii: "\n")).map {
                try JSONDecoder().decode(Event.self, from: Data($0))
            }
        }
    }
}
#endif
