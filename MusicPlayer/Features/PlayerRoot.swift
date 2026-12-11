import SwiftUI

extension EnvironmentValues {
    @Entry var collectionPath: Binding<[LibraryRoute]>?
}

enum LibraryRoute: Hashable {
    case songs
    case collections(CollectionKind)
    case detail(CollectionID)
}

extension CollectionKind {
    var title: LocalizedStringKey {
        switch self {
        case .album: "Albums"
        case .artist: "Artists"
        case .playlist: "Playlists"
        }
    }

    var symbol: String {
        switch self {
        case .album: "square.stack"
        case .artist: "music.mic"
        case .playlist: "music.note.list"
        }
    }

    var titleText: String {
        switch self {
        case .album: String(localized: "Albums")
        case .artist: String(localized: "Artists")
        case .playlist: String(localized: "Playlists")
        }
    }
}

struct PlayerRoot: View {
    private enum Destination: Hashable { case library, queue, search }

    let model: LibraryScreenModel

    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: Destination = .library
    @State private var libraryPath: [LibraryRoute] = []
    @State private var searchPath: [LibraryRoute] = []

    var body: some View {
        accessoryTabs
            .task(id: scenePhase) {
                if scenePhase == .active { await model.refreshAuthorization() }
            }
            .task { await model.observePlayback() }
            .onChange(of: model.canBrowse) {
                if !model.canBrowse {
                    libraryPath.removeAll()
                    searchPath.removeAll()
                }
            }
    }

    @ViewBuilder
    private var accessoryTabs: some View {
        let bar = NowPlayingBar(
            playback: model.playback, failure: model.playbackFailure, isBusy: model.isPlaybackBusy,
            canRetry: model.canRetryPlayback,
            perform: { action in Task { await model.performPlayback(action) } },
            retry: { Task { await model.retryPlayback() } }
        )
        if #available(iOS 26.1, *) {
            tabs.tabViewBottomAccessory(isEnabled: bar.isVisible) { bar }
        } else {
            tabs.tabViewBottomAccessory { bar }
        }
    }

    private var tabs: some View {
        TabView(selection: $selection) {
            Tab("Library", systemImage: "music.note.house", value: .library) {
                NavigationStack(path: $libraryPath) {
                    LibraryScreen(model: model)
                        .navigationDestination(for: LibraryRoute.self, destination: destination)
                }
                .environment(\.collectionPath, $libraryPath)
            }
            Tab("Queue", systemImage: "list.bullet", value: .queue) {
                NavigationStack { QueueScreen(model: model) }
            }
            Tab(value: .search, role: .search) {
                NavigationStack(path: $searchPath) {
                    SearchScreen(model: model)
                        .navigationDestination(for: LibraryRoute.self, destination: destination)
                }
                .environment(\.collectionPath, $searchPath)
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: LibraryRoute) -> some View {
        switch route {
        case .songs:
            SongsScreen(model: model)
        case .collections(let kind):
            if let collections = model.collections {
                CollectionBrowser(kind: kind, model: collections)
            }
        case .detail(let id):
            if let collections = model.collections {
                CollectionDetailScreen(id: id, model: model, collections: collections)
            }
        }
    }
}
