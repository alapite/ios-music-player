import Foundation

@MainActor
struct MusicPlayerServices {
    let authorization: any LibraryAuthorizing
    let library: any LibraryLoading
    let player: any MusicPlaying
    let orderEntries: ([LibraryEntry]) -> [LibraryEntry]

    static func make(arguments: [String] = ProcessInfo.processInfo.arguments) -> Self {
        #if DEBUG
        if arguments.contains("-demoLibrary") {
            let demo = DemoMusicServices(startPlaying: arguments.contains("-demoPlaying"))
            return Self(authorization: demo, library: demo, player: demo, orderEntries: orderWithSystemRandomness)
        }
        #endif

        let authorization = LiveMusicAuthorization()
        let store = LiveSongStore()
        let player = LiveSystemMusicPlayer(store: store)
        #if DEBUG
        player.queueSubmissionTrace = QueueSubmissionTrace.requested(arguments: arguments)
        #endif
        return Self(
            authorization: authorization,
            library: LiveLibraryLoader(authorization: authorization, store: store),
            player: player,
            orderEntries: orderWithSystemRandomness
        )
    }

    func makeModel() -> LibraryScreenModel {
        LibraryScreenModel(authorization: authorization, library: library, player: player, orderEntries: orderEntries)
    }

    private static func orderWithSystemRandomness(_ entries: [LibraryEntry]) -> [LibraryEntry] {
        var generator = SystemRandomNumberGenerator()
        return ArtistSpacingShuffle.order(entries, using: &generator)
    }
}
