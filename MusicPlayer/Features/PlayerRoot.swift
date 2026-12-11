import SwiftUI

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
}

struct PlayerRoot: View {
    private enum Destination: Hashable { case library, queue, search }

    let model: LibraryScreenModel

    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: Destination = .library
    @State private var libraryPath: [LibraryRoute] = []
    @State private var searchPath: [LibraryRoute] = []

    var body: some View {
        TabView(selection: $selection) {
            Tab("Library", systemImage: "music.note.house", value: .library) {
                NavigationStack(path: $libraryPath) {
                    LibraryScreen(model: model)
                        .navigationDestination(for: LibraryRoute.self, destination: destination)
                }
            }
            Tab("Queue", systemImage: "list.bullet", value: .queue) {
                NavigationStack { QueueScreen(model: model) }
            }
            Tab(value: .search, role: .search) {
                NavigationStack(path: $searchPath) {
                    SearchScreen(model: model)
                        .navigationDestination(for: LibraryRoute.self, destination: destination)
                }
            }
        }
        .tabViewBottomAccessory {
            NowPlayingBar(
                playback: model.playback, failure: model.playbackFailure, isBusy: model.isPlaybackBusy,
                canRetry: model.canRetryPlayback,
                perform: { action in Task { await model.performPlayback(action) } },
                retry: { Task { await model.retryPlayback() } }
            )
        }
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
    private func destination(_ route: LibraryRoute) -> some View {
        switch route {
        case .songs:
            SongsScreen(model: model)
        case .collections(let kind):
            List {
                if case .loaded(let summaries) = model.collections?.summaries[kind] {
                    ForEach(summaries) { summary in
                        NavigationLink(summary.name, value: LibraryRoute.detail(summary.id))
                    }
                }
            }
            .navigationTitle(kind.title)
        case .detail(let id):
            List(model.collections?.detail(id)?.detail.rows ?? []) { row in Text(row.title) }
                .navigationTitle(model.collections?.detail(id)?.detail.summary.name ?? "Collection")
                .task(id: model.libraryGeneration) { await model.collections?.loadDetail(id) }
        }
    }
}
