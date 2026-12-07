import Testing
@testable import MusicPlayer

@MainActor
struct MusicPlayerServicesTests {
    @Test func ordinaryLaunchUsesLiveAuthorizationLibraryAndPlayback() {
        let services = MusicPlayerServices.make(arguments: ["MusicPlayer"])

        #expect(services.authorization is LiveMusicAuthorization)
        #expect(services.library is LiveLibraryLoader)
        #expect(services.player is LiveSystemMusicPlayer)
    }

    #if DEBUG
    @Test func debugDemoLoadsAndShufflesWithoutLiveAdapters() async throws {
        let services = MusicPlayerServices.make(arguments: ["MusicPlayer", "-demoLibrary"])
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
    #endif
}
