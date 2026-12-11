import Foundation

struct LibraryQuery: Sendable {
    enum Scope: Sendable {
        case songs
        case global
    }

    enum SongSort: Equatable, Sendable {
        case title
        case artist
        case album
        case recentlyAdded
    }

    struct Results: Equatable, Sendable {
        let songs: [LibraryEntry]
        let collections: [CollectionSummary]
    }

    private struct IndexedSong: Sendable {
        let entry: LibraryEntry
        let title: String?
        let artist: String?
        let album: String?
        let searchable: String
    }

    private struct IndexedCollection: Sendable {
        let summary: CollectionSummary
        let searchable: String
    }

    private let locale: Locale
    private let indexedSongs: [IndexedSong]
    private let indexedCollections: [IndexedCollection]

    init(entries: [LibraryEntry], collections: [CollectionSummary] = [], locale: Locale = .current) {
        self.locale = locale
        indexedSongs = entries.map { entry in
            let title = Self.fold(entry.title, locale: locale)
            let artist = Self.fold(entry.artist, locale: locale)
            let album = Self.fold(entry.albumTitle, locale: locale)
            return IndexedSong(entry: entry, title: title, artist: artist, album: album,
                               searchable: [title, artist, album].compactMap { $0 }.joined(separator: "\n"))
        }
        indexedCollections = collections.map { summary in
            let name = Self.fold(summary.name, locale: locale)
            let subtitle = Self.fold(summary.subtitle, locale: locale)
            return IndexedCollection(summary: summary, searchable: [name, subtitle].compactMap { $0 }.joined(separator: "\n"))
        }
    }

    func songs(matching text: String, sort: SongSort = .title) -> [LibraryEntry] {
        songs(matching: tokens(in: text), sort: sort, checkCancellation: {})
    }

    @concurrent
    func filteredResults(matching text: String, sort: SongSort, scope: Scope) async throws -> Results? {
        try Task.checkCancellation()
        let tokens = tokens(in: text)
        switch scope {
        case .songs:
            return Results(
                songs: try songs(matching: tokens, sort: sort, checkCancellation: Task.checkCancellation),
                collections: []
            )
        case .global:
            return try globalResults(matching: tokens, sort: sort, checkCancellation: Task.checkCancellation)
        }
    }

    /// A blank global query has no results yet; the caller can show search guidance.
    func globalResults(matching text: String, sort: SongSort = .title) -> Results? {
        globalResults(matching: tokens(in: text), sort: sort, checkCancellation: {})
    }

    private func globalResults(
        matching tokens: [String],
        sort: SongSort,
        checkCancellation: () throws -> Void
    ) rethrows -> Results? {
        guard !tokens.isEmpty else { return nil }
        let matchingCollections = try indexedCollections.filter {
            try checkCancellation()
            return matches($0.searchable, tokens: tokens)
        }
        return Results(
            songs: try songs(matching: tokens, sort: sort, checkCancellation: checkCancellation),
            collections: matchingCollections.map(\.summary)
        )
    }

    static func albumTracks(_ entries: [LibraryEntry]) -> [LibraryEntry] {
        // Swift's stable sort preserves the original offset when track metadata ties.
        entries.sorted { lhs, rhs in
            let disc = compare(lhs.discNumber, rhs.discNumber, by: ascending)
            if disc != .orderedSame { return disc == .orderedAscending }
            return compare(lhs.trackNumber, rhs.trackNumber, by: ascending) == .orderedAscending
        }
    }

    private func songs(
        matching tokens: [String],
        sort: SongSort,
        checkCancellation: () throws -> Void
    ) rethrows -> [LibraryEntry] {
        let matchingSongs = tokens.isEmpty ? indexedSongs : try indexedSongs.filter {
            try checkCancellation()
            return matches($0.searchable, tokens: tokens)
        }
        return try matchingSongs.sorted { lhs, rhs in
            try checkCancellation()
            let primary: ComparisonResult
            switch sort {
            case .title: primary = .orderedSame
            case .artist: primary = compareNames(lhs.artist, rhs.artist)
            case .album: primary = compareNames(lhs.album, rhs.album)
            case .recentlyAdded:
                primary = Self.compare(lhs.entry.addedDate, rhs.entry.addedDate) { Self.ascending($1, $0) }
            }
            if primary != .orderedSame { return primary == .orderedAscending }
            return compareNames(lhs.title, rhs.title) == .orderedAscending
        }.map(\.entry)
    }

    private func compareNames(_ lhs: String?, _ rhs: String?) -> ComparisonResult {
        Self.compare(lhs, rhs) { $0.compare($1, locale: locale) }
    }

    private func tokens(in text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).compactMap { Self.fold(String($0), locale: locale) }
    }

    private func matches(_ searchable: String, tokens: [String]) -> Bool {
        tokens.allSatisfy { searchable.contains($0) }
    }

    private static func fold(_ value: String?, locale: Locale) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale)
    }

    private static func compare<T>(_ lhs: T?, _ rhs: T?, by compareValues: (T, T) -> ComparisonResult) -> ComparisonResult {
        switch (lhs, rhs) {
        case let (lhs?, rhs?): compareValues(lhs, rhs)
        case (_?, nil): .orderedAscending
        case (nil, _?): .orderedDescending
        case (nil, nil): .orderedSame
        }
    }

    private static func ascending<T: Comparable>(_ lhs: T, _ rhs: T) -> ComparisonResult {
        if lhs < rhs { return .orderedAscending }
        if rhs < lhs { return .orderedDescending }
        return .orderedSame
    }
}
