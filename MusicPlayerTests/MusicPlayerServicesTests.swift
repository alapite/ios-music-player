import Testing
@testable import MusicPlayer

@MainActor
struct MusicPlayerServicesTests {
    @Test func ordinaryLaunchUsesLiveAuthorizationLibraryAndPlayback() {
        let services = MusicPlayerServices.make(arguments: ["MusicPlayer"])

        #expect(services.authorization is LiveMusicAuthorization)
        #expect(services.library is LiveLibraryLoader)
        #expect(services.collections is LiveCollectionLoader)
        #expect(services.player is LiveSystemMusicPlayer)
    }

    #if DEBUG
    @Test func queueTracingIsOptInForLivePlayback() throws {
        let ordinary = MusicPlayerServices.make(arguments: ["MusicPlayer"])
        let tracing = MusicPlayerServices.make(arguments: ["MusicPlayer", "-traceShuffleQueue"])
        let ordinaryPlayer = try #require(ordinary.player as? LiveSystemMusicPlayer)
        let tracedPlayer = try #require(tracing.player as? LiveSystemMusicPlayer)

        #expect(ordinaryPlayer.queueSubmissionTrace == nil)
        #expect(tracedPlayer.queueSubmissionTrace?.fileURL.lastPathComponent == "MusicPlayerShuffleTrace.json")
    }

    @Test func debugDemoLoadsAndShufflesWithoutLiveAdapters() async throws {
        let services = MusicPlayerServices.make(arguments: ["MusicPlayer", "-demoLibrary", "-traceShuffleQueue"])
        #expect(services.authorization is DemoMusicServices)
        #expect(services.library is DemoMusicServices)
        #expect(services.player is DemoMusicServices)
        #expect(services.authorization.status == .authorized)
        var states = services.player.playbackStates().makeAsyncIterator()
        #expect(await states.next()?.status == .stopped)

        let snapshot = try await services.library.load()
        let order = services.orderEntries(snapshot.entries)
        try await services.player.submitQueue(order, generation: snapshot.generation)

        let playing = await states.next()
        #expect(snapshot.entries.count > 1)
        #expect(playing?.status == .playing)
        #expect(playing?.songID == order.first?.songID)
    }

    @Test func playingDemoStartsWithAnExistingTrack() async {
        let services = MusicPlayerServices.make(arguments: ["MusicPlayer", "-demoLibrary", "-demoPlaying"])
        var states = services.player.playbackStates().makeAsyncIterator()

        let state = await states.next()
        #expect(state?.status == .playing)
        #expect(state?.title != nil)
    }

    @Test func demoPreviousReturnsToTheEarlierEntryAndStopsAtTheFirst() async throws {
        let services = MusicPlayerServices.make(arguments: ["-demoLibrary"])
        let snapshot = try await services.library.load()
        try await services.player.submitQueue(snapshot.entries, generation: snapshot.generation)
        try await services.player.skipToNextEntry()
        var states = services.player.playbackStates().makeAsyncIterator()
        #expect(await states.next()?.songID == snapshot.entries[1].songID)

        try await services.player.skipToPreviousEntry()
        #expect(await states.next()?.songID == snapshot.entries[0].songID)
        try await services.player.skipToPreviousEntry()
        #expect(await states.next()?.songID == snapshot.entries[0].songID)
    }

    @Test func demoDoesNotTouchLiveServices() async throws {
        let services = MusicPlayerServices.make(arguments: ["-demoLibrary", "-demoReverseOrder", "-traceShuffleQueue"])
        let demo = try #require(services.authorization as? DemoMusicServices)
        #expect(services.library as? DemoMusicServices === demo)
        #expect(services.collections as? DemoMusicServices === demo)
        #expect(services.player as? DemoMusicServices === demo)
        let snapshot = try await services.library.load()
        #expect(services.orderEntries(snapshot.entries) == Array(snapshot.entries.reversed()))

        let detail = try await demo.detail(id: .init(kind: .playlist, rawID: "evening-drive"), generation: snapshot.generation)
        var updates = demo.playbackStates().makeAsyncIterator()
        #expect(await updates.next()?.status == .stopped)
        try await services.player.submitQueue(detail.playableEntries, generation: snapshot.generation)
        for expected in ["night-drive", "coast-road", "night-drive", "playlist-only"] {
            #expect(await updates.next()?.songID == expected)
            try await services.player.skipToNextEntry()
        }
        #expect(await updates.next()?.status == .stopped)
    }
    #endif
}
