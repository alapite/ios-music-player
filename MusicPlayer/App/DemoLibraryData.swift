#if DEBUG
import Foundation

struct DemoLibraryData {
    private static let date = Date(timeIntervalSince1970: 1_700_000_000)
    private static let night = song("night-drive", "Night Drive", "Mira", "Northbound", disc: 1, track: 1)
    private static let live = song("night-drive-live", "Night Drive", "Mira", "After Hours", disc: 1, track: 1)
    private static let coast = song("coast-road", "Coast Road", "Ellis", "Horizons", disc: 1, track: 1)
    private static let first = song("open-road", "Open Road", "Mira", "Northbound", disc: 1, track: 2)
    private static let second = song("morning-light", "Morning Light", "Mira", "Northbound", disc: 2, track: 1)
    private static let otherMira = song("blue-hours", "Blue Hours", "Mira", "Blue Hours", disc: 1, track: 1)
    private static let exclusive = song("playlist-only", "Harbour Lights", "Kai", "Harbour", disc: 1, track: 1)
    private static let standard = [night, live, coast, second, first, otherMira]

    private struct Collection {
        let summary: CollectionSummary
        let songs: [LibraryEntry?]
    }

    let entries: [LibraryEntry]
    private let collections: [Collection]

    init(large: Bool, empty: Bool) {
        if empty {
            entries = []
            collections = []
            return
        }
        entries = large ? Self.standard + (Self.standard.count..<10_000).map {
            let digits = String($0)
            let number = String(repeating: "0", count: 5 - digits.count) + digits
            return Self.song("demo-\(number)", "Studio Track \(number)", "Demo Artist \($0 % 30)", "Studio", disc: 1, track: $0)
        } : Self.standard
        collections = [
            Self.album("northbound", "Northbound", "Mira", [Self.second, Self.night, Self.first], added: Self.date),
            Self.album("after-hours", "After Hours", "Mira", [Self.live], added: Self.date.addingTimeInterval(-500)),
            Self.album("horizons", "Horizons", "Ellis", [Self.coast]),
            Self.album("blue-hours", "Blue Hours", "Mira", [Self.otherMira]),
            Self.collection(.artist, "mira", "Mira", "Northbound · After Hours", [Self.night, Self.live, Self.first, Self.second]),
            Self.collection(.artist, "mira-other", "Mira", "Blue Hours", [Self.otherMira]),
            Self.collection(.artist, "ellis", "Ellis", nil, [Self.coast]),
            Self.collection(.playlist, "evening-drive", "Evening Drive", nil,
                            [Self.night, Self.coast, Self.night, nil, Self.exclusive]),
            Self.collection(.playlist, "read-only", "Roadside Radio", "Read-only", [Self.coast]),
            Self.collection(.playlist, "empty-playlist", "Empty Playlist", nil, []),
        ]
    }

    func summaries(_ kind: CollectionKind) -> [CollectionSummary] {
        collections.map(\.summary).filter { $0.id.kind == kind }
    }

    func detail(_ id: CollectionID) -> CollectionDetail? {
        guard let collection = collections.first(where: { $0.summary.id == id }) else { return nil }
        var rows = collection.songs.enumerated().map { position, song -> CollectionDetail.Row in
            let occurrence = CollectionDetail.occurrenceID(in: id, position: position)
            let entry = song.map {
                LibraryEntry(occurrenceID: occurrence, songID: $0.songID, title: $0.title, artist: $0.artist,
                             albumTitle: $0.albumTitle, discNumber: $0.discNumber, trackNumber: $0.trackNumber,
                             duration: $0.duration, addedDate: $0.addedDate)
            }
            return .init(id: occurrence, title: song?.title ?? "Unavailable track", artist: song?.artist,
                         entry: entry, discNumber: song?.discNumber, trackNumber: song?.trackNumber)
        }
        switch id.kind {
        case .album:
            rows.sort { ($0.discNumber ?? .max, $0.trackNumber ?? .max) < ($1.discNumber ?? .max, $1.trackNumber ?? .max) }
        case .artist:
            rows.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .playlist: break
        }
        return CollectionDetail(summary: collection.summary, rows: rows)
    }

    func links(_ songID: String) -> CollectionLinks {
        func unique(_ kind: CollectionKind) -> CollectionID? {
            let matches = collections.filter { collection in
                collection.summary.id.kind == kind && collection.songs.contains { $0?.songID == songID }
            }
            return matches.count == 1 ? matches.first?.summary.id : nil
        }
        return .init(album: unique(.album), artist: unique(.artist))
    }

    private static func song(_ id: String, _ title: String, _ artist: String, _ album: String, disc: Int, track: Int) -> LibraryEntry {
        LibraryEntry(occurrenceID: id, songID: id, title: title, artist: artist, albumTitle: album,
                     discNumber: disc, trackNumber: track, duration: 213, addedDate: date)
    }

    private static func album(
        _ id: String, _ name: String, _ artist: String, _ songs: [LibraryEntry?], added: Date? = nil
    ) -> Collection {
        .init(summary: .init(id: .init(kind: .album, rawID: id), name: name, subtitle: artist,
                             addedDate: added, releaseDate: date.addingTimeInterval(-31_536_000)), songs: songs)
    }

    private static func collection(
        _ kind: CollectionKind, _ id: String, _ name: String, _ subtitle: String?, _ songs: [LibraryEntry?]
    ) -> Collection {
        .init(summary: .init(id: .init(kind: kind, rawID: id), name: name, subtitle: subtitle), songs: songs)
    }
}
#endif
