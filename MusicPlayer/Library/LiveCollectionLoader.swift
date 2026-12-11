import Foundation
import MusicKit

@MainActor
final class LiveCollectionLoader: CollectionLoading {
    enum Item {
        case album(Album)
        case artist(Artist)
        case playlist(Playlist)

        var summary: CollectionSummary {
            switch self {
            case .album(let album):
                CollectionSummary(
                    id: .init(kind: .album, rawID: album.id.rawValue), name: album.title, subtitle: album.artistName,
                    thumbnailURL: album.artwork?.url(width: 160, height: 160),
                    artworkURL: album.artwork?.url(width: 900, height: 900),
                    addedDate: album.libraryAddedDate, releaseDate: album.releaseDate
                )
            case .artist(let artist):
                CollectionSummary(
                    id: .init(kind: .artist, rawID: artist.id.rawValue), name: artist.name, subtitle: nil,
                    thumbnailURL: artist.artwork?.url(width: 160, height: 160),
                    artworkURL: artist.artwork?.url(width: 900, height: 900), addedDate: artist.libraryAddedDate
                )
            case .playlist(let playlist):
                CollectionSummary(
                    id: .init(kind: .playlist, rawID: playlist.id.rawValue), name: playlist.name,
                    subtitle: playlist.curatorName,
                    thumbnailURL: playlist.artwork?.url(width: 160, height: 160),
                    artworkURL: playlist.artwork?.url(width: 900, height: 900), addedDate: playlist.libraryAddedDate
                )
            }
        }
    }

    enum LoadError: LocalizedError {
        case accessLost
        case missingCollection
        case incompleteRelationship

        var errorDescription: String? {
            switch self {
            case .accessLost: "Music library access is unavailable."
            case .missingCollection: "This collection is no longer in your library."
            case .incompleteRelationship: "Music didn’t return all the tracks in this collection."
            }
        }
    }

    typealias FetchPage = @MainActor (CollectionKind, Int, Int) async throws -> [Item]
    typealias FetchRows = @MainActor (Item) async throws -> RowPage

    enum RawRow {
        case song(Song)
        case unavailable(title: String, artist: String?)

        func displayRow(id: String) -> CollectionDetail.Row {
            switch self {
            case .song(let song):
                let entry = song.playParameters == nil ? nil : LibraryEntry(song: song, occurrenceID: id)
                return .init(id: id, title: song.title, artist: song.artistName.isEmpty ? nil : song.artistName,
                             entry: entry, discNumber: song.discNumber, trackNumber: song.trackNumber)
            case .unavailable(let title, let artist):
                return .init(id: id, title: title.isEmpty ? "Unavailable item" : title, artist: artist, entry: nil)
            }
        }
    }

    struct RowPage {
        let rows: [RawRow]
        var next: (@MainActor () async throws -> RowPage)? = nil
    }

    private let authorization: any LibraryAuthorizing
    private let store: LiveSongStore
    private let fetchPage: FetchPage
    private let fetchRows: FetchRows
    private var generation: LibraryGeneration?
    private var items: [CollectionID: Item] = [:]
    private var cachedSummaries: [CollectionKind: [CollectionSummary]] = [:]
    private var summaryRequests: [CollectionKind: UUID] = [:]
    private var summaryTasks: [CollectionKind: Task<[CollectionSummary], Error>] = [:]
    private var detailRequests: [CollectionID: UUID] = [:]

    init(
        authorization: any LibraryAuthorizing,
        store: LiveSongStore,
        fetchRows: @escaping FetchRows = LiveCollectionLoader.fetchLibraryRows,
        fetchPage: @escaping FetchPage = LiveCollectionLoader.fetchLibraryPage
    ) {
        self.authorization = authorization
        self.store = store
        self.fetchRows = fetchRows
        self.fetchPage = fetchPage
    }

    func summaries(kind: CollectionKind, generation: LibraryGeneration) async throws -> [CollectionSummary] {
        try begin(generation)
        if let cached = cachedSummaries[kind] { return cached }
        let task = summaryTasks[kind] ?? startSummaryRead(kind: kind, generation: generation)
        let result = await task.result
        try validate(generation)
        return try result.get()
    }

    private func startSummaryRead(
        kind: CollectionKind, generation: LibraryGeneration
    ) -> Task<[CollectionSummary], Error> {
        let request = UUID()
        summaryRequests[kind] = request
        let task = Task { [weak self] in
            guard let self else { throw CancellationError() }
            return try await readSummaries(kind: kind, generation: generation, request: request)
        }
        summaryTasks[kind] = task
        return task
    }

    private func readSummaries(
        kind: CollectionKind, generation: LibraryGeneration, request: UUID
    ) async throws -> [CollectionSummary] {
        defer {
            if summaryRequests[kind] == request {
                summaryRequests[kind] = nil
                summaryTasks[kind] = nil
            }
        }
        try validate(generation, current: summaryRequests[kind] == request)
        var offset = 0
        var collected: [CollectionSummary] = []
        var raw: [CollectionID: Item] = [:]
        while true {
            let page: [Item]
            do {
                page = try await fetchPage(kind, offset, 100)
            } catch {
                try validate(generation, current: summaryRequests[kind] == request)
                throw error
            }
            try validate(generation, current: summaryRequests[kind] == request)
            guard !page.isEmpty else { break }
            offset += page.count
            for item in page {
                let summary = item.summary
                guard summary.id.kind == kind, raw[summary.id] == nil else { continue }
                raw[summary.id] = item
                collected.append(summary)
            }
        }
        items.merge(raw) { _, latest in latest }
        cachedSummaries[kind] = collected
        return collected
    }

    func detail(id: CollectionID, generation: LibraryGeneration) async throws -> CollectionDetail {
        try begin(generation)
        let token = UUID()
        detailRequests[id] = token
        defer {
            if detailRequests[id] == token { detailRequests[id] = nil }
        }
        func checkRequest() throws {
            try validate(generation, current: detailRequests[id] == token)
        }
        do {
            if items[id] == nil {
                _ = try await summaries(kind: id.kind, generation: generation)
                try checkRequest()
            }
            guard let item = items[id] else { throw LoadError.missingCollection }
            var page = try await fetchRows(item)
            try checkRequest()
            var raw = page.rows
            while let next = page.next {
                page = try await next()
                try checkRequest()
                raw.append(contentsOf: page.rows)
            }
            try store.merge(raw.compactMap {
                if case .song(let song) = $0 { return song }
                return nil
            }, generation: generation)
            let rows = raw.enumerated().map { position, row in
                row.displayRow(id: CollectionDetail.occurrenceID(in: id, position: position))
            }
            return CollectionDetail(summary: item.summary, rows: Self.ordered(rows, kind: id.kind))
        } catch {
            try checkRequest()
            throw error
        }
    }

    func invalidateCollections() {
        for task in summaryTasks.values { task.cancel() }
        summaryTasks.removeAll()
        generation = nil
        items.removeAll()
        cachedSummaries.removeAll()
        summaryRequests.removeAll()
        detailRequests.removeAll()
    }

    func links(songID: String, generation: LibraryGeneration) async throws -> CollectionLinks {
        try begin(generation)
        guard let song = try store.resolve(generation: generation, songIDs: [songID]).first else { return .init() }
        let loaded = try await song.with([.albums, .artists], preferredSource: .library)
        try validate(generation)
        let album = try await uniqueLink(loaded.albums, kind: .album, generation: generation)
        let artist = try await uniqueLink(loaded.artists, kind: .artist, generation: generation)
        try validate(generation)
        return CollectionLinks(album: album, artist: artist)
    }

    private func uniqueLink<T: MusicItem & Decodable>(
        _ first: MusicItemCollection<T>?, kind: CollectionKind, generation: LibraryGeneration
    ) async throws -> CollectionID? {
        guard var page = first else { return nil }
        var ids = Set<CollectionID>()
        while true {
            ids.formUnion(page.map { CollectionID(kind: kind, rawID: $0.id.rawValue) })
            guard ids.count <= 1 else { return nil }
            guard page.hasNextBatch else { break }
            guard let next = try await page.nextBatch() else { return nil }
            try validate(generation)
            page = next
        }
        guard let id = ids.first else { return nil }
        if items[id] != nil { return id }
        _ = try await summaries(kind: kind, generation: generation)
        try validate(generation)
        return items[id] == nil ? nil : id
    }

    private func begin(_ generation: LibraryGeneration) throws {
        try validate(generation)
        if self.generation != generation {
            invalidateCollections()
            self.generation = generation
        }
    }

    private func validate(_ generation: LibraryGeneration, current: Bool = true) throws {
        guard authorization.status == .authorized else {
            invalidateCollections()
            store.invalidate()
            throw LoadError.accessLost
        }
        guard current, store.isCurrent(generation) else { throw CancellationError() }
        try Task.checkCancellation()
    }

    private static func fetchLibraryPage(kind: CollectionKind, offset: Int, limit: Int) async throws -> [Item] {
        switch kind {
        case .album: try await fetch(Album.self, offset: offset, limit: limit).map(Item.album)
        case .artist: try await fetch(Artist.self, offset: offset, limit: limit).map(Item.artist)
        case .playlist: try await fetch(Playlist.self, offset: offset, limit: limit).map(Item.playlist)
        }
    }

    private static func fetch<T: MusicLibraryRequestable>(_ type: T.Type, offset: Int, limit: Int) async throws -> [T] {
        var request = MusicLibraryRequest<T>()
        request.offset = offset
        request.limit = limit
        return Array(try await request.response().items)
    }

    private static func fetchLibraryRows(_ item: Item) async throws -> RowPage {
        switch item {
        case .playlist(let playlist):
            let loaded = try await playlist.with([.entries], preferredSource: .library)
            guard let entries = loaded.entries else { throw LoadError.incompleteRelationship }
            return batch(entries) { row in
                if case .song(let song)? = row.item { return .song(song) }
                return .unavailable(title: row.title, artist: row.artistName.isEmpty ? nil : row.artistName)
            }
        case .album(let album):
            let loaded = try await album.with([.tracks], preferredSource: .library)
            guard let tracks = loaded.tracks else { throw LoadError.incompleteRelationship }
            return batch(tracks) { track in
                if case .song(let song) = track { return .song(song) }
                return .unavailable(title: track.title, artist: track.artistName)
            }
        case .artist(let artist):
            return try await artistPage(artist, offset: 0)
        }
    }

    private static func artistPage(_ artist: Artist, offset: Int) async throws -> RowPage {
        var request = MusicLibraryRequest<Song>()
        request.filter(matching: \.artists, contains: artist)
        request.offset = offset
        request.limit = 100
        let songs = try await request.response().items
        guard !songs.isEmpty else { return RowPage(rows: []) }
        return RowPage(rows: songs.map(RawRow.song)) {
            if songs.hasNextBatch {
                guard let next = try await songs.nextBatch() else { throw LoadError.incompleteRelationship }
                return batch(next, map: RawRow.song)
            }
            return try await artistPage(artist, offset: offset + songs.count)
        }
    }

    private static func batch<T: MusicItem & Decodable>(
        _ items: MusicItemCollection<T>, map: @escaping (T) -> RawRow
    ) -> RowPage {
        let rows = items.map(map)
        guard items.hasNextBatch else { return RowPage(rows: rows) }
        return RowPage(rows: rows) {
            guard let next = try await items.nextBatch() else { throw LoadError.incompleteRelationship }
            return batch(next, map: map)
        }
    }

    private static func ordered(_ rows: [CollectionDetail.Row], kind: CollectionKind) -> [CollectionDetail.Row] {
        switch kind {
        case .playlist: rows
        case .artist: rows.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .album:
            rows.sorted {
                ($0.discNumber ?? .max, $0.trackNumber ?? .max) < ($1.discNumber ?? .max, $1.trackNumber ?? .max)
            }
        }
    }
}
