import SwiftUI

struct CollectionBrowser: View {
    private enum AlbumSort: Hashable { case title, artist, release }

    let kind: CollectionKind
    let model: CollectionModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var query = ""
    @State private var sort: AlbumSort = .title

    var body: some View {
        Group {
            switch model.summaries[kind] {
            case .none, .loading:
                ProgressView("Loading \(kind.titleText.lowercased())…")
            case .failed(let message):
                ContentUnavailableView {
                    Label("Couldn’t Load Collections", systemImage: "exclamationmark.circle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Retry") { Task { await model.loadSummaries(kind) } }
                        .buttonStyle(.bordered)
                }
            case .loaded(let summaries):
                let visible = filtered(summaries)
                if summaries.isEmpty {
                    ContentUnavailableView("No \(kind.titleText)", systemImage: kind.symbol)
                } else if visible.isEmpty {
                    ContentUnavailableView.search
                } else if kind == .album && !dynamicTypeSize.isAccessibilitySize {
                    albumGrid(visible)
                } else {
                    summaryList(visible)
                }
            }
        }
        .navigationTitle(kind.title)
        .searchable(text: $query, prompt: "Filter \(kind.titleText)")
        .toolbar {
            if kind == .album {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Sort Albums", systemImage: "arrow.up.arrow.down") {
                        Picker("Sort Albums", selection: $sort) {
                            Text("Title").tag(AlbumSort.title)
                            Text("Artist").tag(AlbumSort.artist)
                            Text("Release Date").tag(AlbumSort.release)
                        }
                    }
                }
            }
        }
    }

    private func albumGrid(_ summaries: [CollectionSummary]) -> some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 16)], alignment: .leading, spacing: 20) {
                ForEach(summaries) { summary in
                    NavigationLink(value: LibraryRoute.detail(summary.id)) {
                        CollectionTile(summary: summary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("collection.link.\(summary.id.rawID)")
                }
            }
            .padding()
        }
    }

    private func summaryList(_ summaries: [CollectionSummary]) -> some View {
        List(summaries) { summary in
            NavigationLink(value: LibraryRoute.detail(summary.id)) {
                HStack(spacing: 12) {
                    ArtworkTile(url: summary.thumbnailURL, symbol: kind.symbol)
                        .frame(width: 48, height: 48)
                    VStack(alignment: .leading) {
                        Text(summary.name)
                        if let subtitle = summary.subtitle, !subtitle.isEmpty {
                            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
            .accessibilityIdentifier("collection.link.\(summary.id.rawID)")
        }
    }

    private func filtered(_ summaries: [CollectionSummary]) -> [CollectionSummary] {
        let index = LibraryQuery(entries: [], collections: summaries)
        let matches = index.globalResults(matching: query)?.collections ?? summaries
        return matches.sorted { lhs, rhs in
            if kind == .album {
                switch sort {
                case .title: break
                case .artist:
                    let a = lhs.subtitle ?? ""
                    let b = rhs.subtitle ?? ""
                    if a.isEmpty != b.isEmpty { return !a.isEmpty }
                    let order = a.localizedStandardCompare(b)
                    if order != .orderedSame { return order == .orderedAscending }
                case .release:
                    if lhs.releaseDate != rhs.releaseDate {
                        return (lhs.releaseDate ?? .distantPast) > (rhs.releaseDate ?? .distantPast)
                    }
                }
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }
}

struct CollectionTile: View {
    let summary: CollectionSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ArtworkTile(url: summary.thumbnailURL, symbol: summary.id.kind.symbol)
            Text(summary.name).font(.headline)
            if let subtitle = summary.subtitle, !subtitle.isEmpty {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
