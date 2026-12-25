import SwiftUI
import UIKit

struct LibraryScreen: View {
    let model: LibraryScreenModel

    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var recentlyAdded: [CollectionSummary] {
        let albums = model.collections?.allSummaries ?? []
        return Array(albums.compactMap { album -> (CollectionSummary, Date)? in
            guard album.id.kind == .album, let date = album.addedDate else { return nil }
            return (album, date)
        }.sorted { $0.1 > $1.1 }.prefix(10).map(\.0))
    }

    var body: some View {
        List {
            LibrarySleeve(
                canShuffle: model.canShuffle,
                isShuffling: model.isShuffling,
                playableCount: model.canBrowse ? model.entries.count : nil,
                shuffle: { Task { await model.performPlayback(.shuffle) } }
            )
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            if model.isRefreshingLibrary {
                ProgressView("Refreshing library…")
                    .controlSize(.small)
                    .font(.footnote)
            } else if let message = model.refreshFailure {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Couldn’t refresh the library").font(.subheadline.weight(.semibold))
                    Text(verbatim: message).font(.footnote).foregroundStyle(.secondary)
                    Button("Retry Library", action: refresh)
                }
            }

            if model.canBrowse {
                Section {
                    ForEach([CollectionKind.playlist, .album, .artist], id: \.self) { kind in
                        NavigationLink(value: LibraryRoute.collections(kind)) {
                            Label(kind.title, systemImage: kind.symbol)
                        }
                    }
                    NavigationLink(value: LibraryRoute.songs) {
                        Label("Songs", systemImage: "music.note")
                    }
                    .accessibilityIdentifier("library.songs")
                }
                let recent = recentlyAdded
                if !recent.isEmpty {
                    Section("Recently Added") {
                        if dynamicTypeSize.isAccessibilitySize {
                            ForEach(recent) { album in
                                NavigationLink(album.name, value: LibraryRoute.detail(album.id))
                            }
                        } else {
                            ScrollView(.horizontal) {
                                LazyHStack(alignment: .top, spacing: 12) {
                                    ForEach(recent) { album in
                                        NavigationLink(value: LibraryRoute.detail(album.id)) {
                                            CollectionTile(summary: album).frame(width: 136, alignment: .leading)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .scrollIndicators(.hidden)
                        }
                    }
                }
            }
            if model.phase != .ready {
                LibraryStatusView(
                    phase: model.phase,
                    connect: { Task { await model.connect() } },
                    retry: refresh,
                    openSettings: openMusicSettings
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .refreshable { await model.refreshAuthorization() }
        .navigationTitle("Library")
    }

    private func refresh() {
        Task { await model.refreshAuthorization() }
    }

    private func openMusicSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}
