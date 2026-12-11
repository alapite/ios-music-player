import SwiftUI

struct SearchScreen: View {
    @Bindable var model: LibraryScreenModel

    private struct Request: Equatable {
        let text: String
        let generation: LibraryGeneration?
        let summaries: [CollectionSummary]
    }

    var body: some View {
        let request = Request(text: model.globalQuery, generation: model.libraryGeneration,
                              summaries: model.collections?.allSummaries ?? [])
        Group {
            if !model.canBrowse {
                ContentUnavailableView("Library Unavailable", systemImage: "music.note",
                                       description: Text("Connect Music in the Library tab to search."))
            } else if request.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ContentUnavailableView("Search Your Library", systemImage: "magnifyingglass",
                                       description: Text("Find songs, albums, artists, and playlists."))
            } else if let result = model.globalSearch.result {
                if result.songs.isEmpty && result.collections.isEmpty {
                    ContentUnavailableView.search
                } else {
                    resultsList(result, generation: request.generation)
                }
            } else {
                ProgressView("Searching…")
            }
        }
        .navigationTitle("Search")
        .searchable(text: $model.globalQuery, prompt: "Search Library")
        .disabled(!model.canBrowse)
        .task(id: request) { await model.searchLibrary(request.text, summaries: request.summaries) }
    }

    private func resultsList(_ result: LibraryQuery.Results, generation: LibraryGeneration?) -> some View {
        List {
            if !result.songs.isEmpty {
                Section("Songs") {
                    ForEach(result.songs) { entry in
                        Button {
                            guard let generation else { return }
                            Task {
                                await model.submit(.from(entry.id), rows: result.songs, sourceTitle: "Search", generation: generation)
                            }
                        } label: {
                            LibrarySongRow(entry: entry)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .disabled(!model.canSubmitSelection)
                        .accessibilityIdentifier("song.\(entry.id)")
                    }
                }
            }
            ForEach(CollectionKind.allCases, id: \.self) { kind in
                let matches = result.collections.filter { $0.id.kind == kind }
                if !matches.isEmpty {
                    Section(kind.title) {
                        ForEach(matches) { summary in
                            NavigationLink(value: LibraryRoute.detail(summary.id)) {
                                VStack(alignment: .leading) {
                                    Text(summary.name)
                                    if let subtitle = summary.subtitle {
                                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
    }
}
