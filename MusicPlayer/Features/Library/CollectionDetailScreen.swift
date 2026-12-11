import SwiftUI

struct CollectionDetailScreen: View {
    let id: CollectionID
    let model: LibraryScreenModel
    let collections: CollectionModel

    var body: some View {
        Group {
            switch collections.details[id] {
            case .none, .loading:
                ProgressView("Loading tracks…")
            case .failed(let message):
                ContentUnavailableView {
                    Label("Couldn’t Load Tracks", systemImage: "exclamationmark.circle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Retry") { Task { await collections.loadDetail(id) } }
                        .buttonStyle(.bordered)
                }
            case .loaded(let handle):
                detailList(handle)
            }
        }
        .navigationTitle(collections.detail(id)?.detail.summary.name ?? "Collection")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.libraryGeneration) { await collections.loadDetail(id) }
    }

    private func detailList(_ handle: CollectionModel.DetailHandle) -> some View {
        let detail = handle.detail
        let playable = detail.playableEntries
        let canPlay = model.canSubmitSelection && collections.isCurrent(handle) && !playable.isEmpty
        let playingSong = model.uniquelyPlayingSong(in: playable)
        return List {
            Section {
                CollectionHeader(detail: detail, playable: playable, canPlay: canPlay) { selection in
                    Task { await model.submit(selection, from: handle) }
                }
                .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 16, trailing: 0))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            if detail.rows.isEmpty {
                Section { ContentUnavailableView("Empty Collection", systemImage: id.kind.symbol) }
            } else if id.kind == .album && detail.rows.contains(where: { $0.discNumber != nil }) {
                let discs = detail.rows.reduce(into: [Int?: [CollectionDetail.Row]]()) { groups, row in
                    groups[row.discNumber, default: []].append(row)
                }
                ForEach(discs.keys.sorted { ($0 ?? .max) < ($1 ?? .max) }, id: \.self) { disc in
                    Section {
                        rows(discs[disc] ?? [], handle: handle, canPlay: canPlay, playingSong: playingSong)
                    } header: {
                        if let disc { Text("Disc \(disc)") }
                        else { Text("Other Tracks") }
                    }
                }
            } else {
                Section { rows(detail.rows, handle: handle, canPlay: canPlay, playingSong: playingSong) }
            }
        }
        .listStyle(.plain)
    }

    private func rows(
        _ rows: [CollectionDetail.Row], handle: CollectionModel.DetailHandle, canPlay: Bool, playingSong: String?
    ) -> some View {
        ForEach(rows) { row in
            if let entry = row.entry {
                ActionableSongRow(model: model, entry: entry, showsAlbum: id.kind != .album,
                                  trackNumber: id.kind == .album ? row.trackNumber : nil,
                                  isCurrent: entry.songID == playingSong, canPlay: canPlay) {
                    Task { await model.submit(.from(entry.id), from: handle) }
                }
            } else {
                Button(action: {}) {
                    HStack(spacing: 12) {
                        ArtworkTile(url: nil).frame(width: 42, height: 42)
                        VStack(alignment: .leading) {
                            Text(row.title)
                            if let artist = row.artist { Text(artist).font(.subheadline) }
                            Text("Unavailable").font(.footnote)
                        }
                    }
                    .foregroundStyle(.secondary)
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .combine)
                }
                .disabled(true)
                .buttonStyle(.borderless)
                .accessibilityIdentifier("song.\(row.id)")
            }
        }
    }
}

private struct CollectionHeader: View {
    let detail: CollectionDetail
    let playable: [LibraryEntry]
    let canPlay: Bool
    let submit: (PlaybackSelection) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var duration: String? {
        let seconds = playable.compactMap(\.duration).filter { $0.isFinite && $0 > 0 }.reduce(0, +)
        guard seconds > 0 else { return nil }
        return Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated,
                                                          maximumUnitCount: 2))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
            layout {
                ArtworkTile(url: detail.summary.artworkURL, symbol: detail.summary.id.kind.symbol)
                    .frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 4) {
                    Text(detail.summary.name)
                        .font(.system(.title2, design: .serif, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle = detail.summary.subtitle, !subtitle.isEmpty {
                        Text(subtitle).foregroundStyle(.secondary)
                    }
                    if let release = detail.summary.releaseDate {
                        Text(release, format: .dateTime.year()).foregroundStyle(.secondary)
                    }
                }
            }
            HStack(spacing: 8) {
                Text("^[\(playable.count) playable track](inflect: true)")
                if let duration { Text(duration).accessibilityLabel("Known duration \(duration)") }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            if detail.rows.count > playable.count {
                Text("\(detail.rows.count - playable.count) unavailable")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if playable.isEmpty {
                Text("There are no playable tracks in this collection.")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            let actions = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            actions {
                Button("Play", systemImage: "play.fill") { submit(.play) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("collection.play")
                Button("Smart Shuffle", systemImage: "shuffle") { submit(.smartShuffle) }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("collection.shuffle")
            }
            .controlSize(.large)
            .disabled(!canPlay)
        }
        .padding(.horizontal, 16)
    }
}
