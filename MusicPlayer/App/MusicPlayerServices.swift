import Foundation

@MainActor
struct MusicPlayerServices {
    let authorization: any LibraryAuthorizing
    let library: any LibraryLoading
    let collections: (any CollectionLoading)?
    let player: any MusicPlaying
    let orderEntries: ([LibraryEntry]) -> [LibraryEntry]

    static func make(arguments: [String] = ProcessInfo.processInfo.arguments) -> Self {
        #if DEBUG
        if arguments.contains("-demoLibrary") {
            let demo = DemoMusicServices(arguments: arguments)
            return Self(
                authorization: demo, library: demo, collections: demo, player: demo,
                orderEntries: arguments.contains("-demoReverseOrder") ? { Array($0.reversed()) } : orderWithSystemRandomness
            )
        }
        #endif

        let store = LiveSongStore()
        let player = LiveSystemMusicPlayer(store: store)
        #if DEBUG
        let diagnostics = PlaybackDiagnostics.requested(arguments: arguments)
        var authorization = LiveMusicAuthorization()
        authorization.onRead = diagnostics?.recordAuthorization
        let library = LiveLibraryLoader(authorization: authorization, store: store)
        library.diagnostics = diagnostics
        player.diagnostics = diagnostics
        player.queueSubmissionTrace = QueueSubmissionTrace.requested(arguments: arguments)
        let orderEntries = diagnostics?.timingShuffle(orderWithSystemRandomness) ?? orderWithSystemRandomness
        #else
        let authorization = LiveMusicAuthorization()
        let library = LiveLibraryLoader(authorization: authorization, store: store)
        let orderEntries = orderWithSystemRandomness
        #endif
        return Self(
            authorization: authorization,
            library: library,
            collections: LiveCollectionLoader(authorization: authorization, store: store),
            player: player,
            orderEntries: orderEntries
        )
    }

    func makeModel() -> LibraryScreenModel {
        LibraryScreenModel(authorization: authorization, library: library, player: player,
                           collections: collections, orderEntries: orderEntries)
    }

    private static func orderWithSystemRandomness(_ entries: [LibraryEntry]) -> [LibraryEntry] {
        var generator = SystemRandomNumberGenerator()
        return ArtistSpacingShuffle.order(entries, using: &generator)
    }
}
