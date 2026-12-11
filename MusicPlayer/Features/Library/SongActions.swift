import SwiftUI

struct SongActions: View {
    let entry: LibraryEntry
    let links: CollectionLinks
    let openCollection: (CollectionID) -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        if let album = links.album {
            Button("Go to Album", systemImage: "square.stack") { openCollection(album) }
        }
        if let artist = links.artist {
            Button("Go to Artist", systemImage: "music.mic") { openCollection(artist) }
        }
        if let url = entry.shareURL {
            ShareLink(item: url)
            Button("Open in Apple Music", systemImage: "arrow.up.right") { openURL(url) }
        }
    }
}

struct ActionableSongRow: View {
    let model: LibraryScreenModel
    let entry: LibraryEntry
    var showsAlbum = true
    var trackNumber: Int? = nil
    var isCurrent = false
    let canPlay: Bool
    let play: () -> Void

    @Environment(\.collectionPath) private var collectionPath
    @State private var showsActions = false
    @State private var links = CollectionLinks()
    @State private var resolvingLinks = false
    @State private var destination: CollectionID?

    var body: some View {
        HStack(spacing: 4) {
            Button(action: play) {
                LibrarySongRow(entry: entry, showsAlbum: showsAlbum, trackNumber: trackNumber, isCurrent: isCurrent)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.primary)
            .disabled(!canPlay)
            .accessibilityIdentifier("song.\(entry.id)")
            .contextMenu {
                SongActions(entry: entry, links: links, openCollection: navigate)
                Button("More Actions", systemImage: "ellipsis.circle") { showsActions = true }
            }

            Button {
                showsActions = true
            } label: {
                Label("More actions for \(entry.title)", systemImage: "ellipsis")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("song.more.\(entry.id)")
        }
        .sheet(isPresented: $showsActions, onDismiss: followDestination) {
            NavigationStack {
                List {
                    SongActions(entry: entry, links: links) { id in
                        destination = id
                        showsActions = false
                    }
                    if resolvingLinks {
                        ProgressView("Finding album and artist…")
                    } else if links == CollectionLinks(), entry.shareURL == nil {
                        Text("No additional actions are available for this recording.")
                            .foregroundStyle(.secondary)
                    }
                }
                .navigationTitle(entry.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showsActions = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
            .task(id: model.libraryGeneration) { await resolveLinks() }
        }
        .onChange(of: model.libraryGeneration) {
            links = .init()
            if !model.canBrowse {
                destination = nil
                showsActions = false
            }
        }
    }

    private func resolveLinks() async {
        guard model.canBrowse else { return }
        resolvingLinks = true
        defer { resolvingLinks = false }
        let resolved = await model.collections?.links(for: entry)
        guard !Task.isCancelled else { return }
        links = resolved ?? .init()
    }

    private func followDestination() {
        defer { destination = nil }
        if let destination { navigate(destination) }
    }

    private func navigate(_ id: CollectionID) {
        if model.canBrowse { collectionPath?.wrappedValue.append(.detail(id)) }
    }
}
