import SwiftUI

struct SongsScreen: View {
    @Bindable var model: LibraryScreenModel
    @State private var position: ScrollPosition

    private struct Request: Equatable {
        let text: String
        let generation: LibraryGeneration?
        let sort: LibraryQuery.SongSort
    }

    init(model: LibraryScreenModel) {
        self.model = model
        _position = State(initialValue: ScrollPosition(y: model.songAnchor ?? 0))
    }

    var body: some View {
        let request = Request(text: model.songQuery, generation: model.libraryGeneration, sort: model.songSort)
        let result = model.songSearch.result(matching: request.text, sort: request.sort)
        let rows = result?.songs ?? []
        let playingSong = model.uniquelyPlayingSong(in: rows)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { entry in
                    VStack(spacing: 0) {
                        ActionableSongRow(model: model, entry: entry, isCurrent: entry.songID == playingSong,
                                          canPlay: model.canSubmitSelection) {
                            guard let generation = request.generation else { return }
                            Task { await model.submit(.from(entry.id), rows: rows, sourceTitle: "Songs", generation: generation) }
                        }
                        Divider()
                    }
                }
            }
            .padding(.horizontal)
        }
        .accessibilityIdentifier("songs.list")
        .scrollDismissesKeyboard(.immediately)
        .scrollPosition($position)
        .onScrollGeometryChange(for: Double.self) { geometry in
            max(0, Double(geometry.contentOffset.y + geometry.contentInsets.top))
        } action: { _, offset in
            if position.isPositionedByUser { model.songAnchor = offset }
        }
        .onChange(of: request.text) { position.scrollTo(edge: .top) }
        .onChange(of: request.sort) { position.scrollTo(edge: .top) }
        .overlay {
            if let result, result.songs.isEmpty {
                if request.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ContentUnavailableView("No Playable Songs", systemImage: "music.note")
                } else {
                    ContentUnavailableView.search(text: request.text)
                }
            }
        }
        .navigationTitle("Songs")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Sort Songs", systemImage: "arrow.up.arrow.down") {
                    Picker("Sort Songs", selection: $model.songSort) {
                        Text("Title").tag(LibraryQuery.SongSort.title)
                        Text("Artist").tag(LibraryQuery.SongSort.artist)
                        Text("Album").tag(LibraryQuery.SongSort.album)
                        Text("Recently Added").tag(LibraryQuery.SongSort.recentlyAdded)
                    }
                }
                .accessibilityIdentifier("songs.sort")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                TextField("Search Songs", text: $model.songQuery)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .accessibilityIdentifier("songs.search")
                if !model.songQuery.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { model.songQuery = "" }
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(.quaternary, in: .capsule)
            .padding(.horizontal)
            .padding(.vertical, 4)
            .background(.bar)
        }
        .task(id: request) { await model.songSearch.search(request.text, sort: request.sort) }
    }
}
