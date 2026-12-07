import SwiftUI

@main
struct MusicPlayerApp: App {
    @State private var coordinator = makeCoordinator()

    var body: some Scene {
        WindowGroup {
            Text("Music Player")
                .environment(coordinator)
                .task { try? await coordinator.launch() }
        }
    }

    private static func makeCoordinator() -> LibraryCoordinator {
        let services = ScaffoldMusicServices()
        return LibraryCoordinator(
            authorization: services,
            library: services,
            player: services,
            orderEntries: { entries in
                var generator = SystemRandomNumberGenerator()
                return ArtistSpacingShuffle.order(entries, using: &generator)
            }
        )
    }
}
