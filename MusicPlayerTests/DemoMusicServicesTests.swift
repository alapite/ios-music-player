#if DEBUG
import Testing
@testable import MusicPlayer

@MainActor
struct DemoMusicServicesTests {
    @Test func demoHasAllBrowsingCases() async throws {
        let services = MusicPlayerServices.make(arguments: ["-demoLibrary"])
        let snapshot = try await services.library.load()
        let collections = try #require(services.collections)
        #expect(snapshot.entries.filter { $0.title == "Night Drive" }.map(\.albumTitle) == ["Northbound", "After Hours"])
        #expect(!snapshot.entries.contains { $0.songID == "playlist-only" })
        let evening = try await collections.detail(id: .init(kind: .playlist, rawID: "evening-drive"), generation: snapshot.generation)
        #expect(evening.rows.map { $0.entry?.songID } == ["night-drive", "coast-road", "night-drive", nil, "playlist-only"])
        let northbound = try await collections.detail(id: .init(kind: .album, rawID: "northbound"), generation: snapshot.generation)
        #expect(northbound.playableEntries.map(\.discNumber) == [1, 1, 2])
        let playlists = try await collections.summaries(kind: .playlist, generation: snapshot.generation)
        #expect(playlists.map(\.id.rawID) == ["evening-drive", "read-only", "empty-playlist"])
        let empty = try await collections.detail(id: .init(kind: .playlist, rawID: "empty-playlist"), generation: snapshot.generation)
        #expect(empty.rows.isEmpty)
    }

    @Test func demoModifiersAreReproducible() async throws {
        let large = MusicPlayerServices.make(arguments: ["-demoLibrary", "-demoLarge"])
        #expect(try await large.library.load().entries.count == 10_000)
        let empty = MusicPlayerServices.make(arguments: ["-demoLibrary", "-demoEmpty"])
        #expect(try await empty.library.load().entries.isEmpty)
        let denied = MusicPlayerServices.make(arguments: ["-demoLibrary", "-demoDenied"])
        #expect(denied.authorization.status == .denied)
        let fails = MusicPlayerServices.make(arguments: ["-demoLibrary", "-demoFailOnce"])
        let snapshot = try await fails.library.load()
        let song = try #require(snapshot.entries.first)
        var states = fails.player.playbackStates().makeAsyncIterator()
        #expect(await states.next()?.status == .stopped)

        await #expect(throws: PreparedQueuePlaybackError.self) {
            try await fails.player.submitQueue([song], generation: snapshot.generation)
        }
        #expect(await states.next()?.songID == song.songID)
        try await fails.player.play()
        #expect(await states.next()?.status == .playing)
        try await fails.player.submitQueue([song], generation: snapshot.generation)
    }
}
#endif
