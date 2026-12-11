import Foundation
import MusicKit

@MainActor
final class LiveLibraryLoader: LibraryLoading {
    enum LoadError: Error, Equatable {
        case notAuthorized(LibraryAuthorizationStatus)
    }

    typealias FetchPage = @MainActor (_ offset: Int, _ limit: Int) async throws -> [Song]

    private let authorization: any LibraryAuthorizing
    private let store: LiveSongStore
    private let pageSize: Int
    private let fetchPage: FetchPage
    private var activeLoad: UUID?

    init(
        authorization: any LibraryAuthorizing,
        store: LiveSongStore,
        pageSize: Int = 100,
        fetchPage: @escaping FetchPage = LiveLibraryLoader.fetchMusicKitPage
    ) {
        precondition(pageSize > 0)
        self.authorization = authorization
        self.store = store
        self.pageSize = pageSize
        self.fetchPage = fetchPage
    }

    func load() async throws -> LibrarySnapshot {
        try requireAuthorization()
        try Task.checkCancellation()
        let loadID = UUID()
        activeLoad = loadID
        defer {
            if activeLoad == loadID {
                activeLoad = nil
            }
        }

        var songs: [Song] = []
        var offset = 0
        while true {
            let result: Result<[Song], Error>
            do {
                result = .success(try await fetchPage(offset, pageSize))
            } catch {
                result = .failure(error)
            }
            try validate(loadID)
            let page = try result.get()
            guard !page.isEmpty else { break }

            songs.append(contentsOf: page.filter { $0.playParameters != nil })
            // MusicKit offsets count every returned item, even when a page is short or has unplayable songs.
            offset += page.count
        }

        let entries = Self.entries(for: songs)
        try validate(loadID)
        let generation = store.publish(songs)
        return LibrarySnapshot(generation: generation, entries: entries)
    }

    func invalidate() {
        activeLoad = nil
        store.invalidate()
    }

    private func validate(_ loadID: UUID) throws {
        try requireAuthorization()
        guard activeLoad == loadID else { throw CancellationError() }
        try Task.checkCancellation()
    }

    private func requireAuthorization() throws {
        let status = authorization.status
        guard status == .authorized else {
            invalidate()
            throw LoadError.notAuthorized(status)
        }
    }

    private static func entries(for songs: [Song]) -> [LibraryEntry] {
        var occurrences: [String: Int] = [:]
        return songs.map { song in
            let songID = song.id.rawValue
            let occurrence = occurrences[songID, default: 0]
            occurrences[songID] = occurrence + 1
            let artist = song.artistName
            let artwork = song.artwork
            return LibraryEntry(
                occurrenceID: "\(occurrence):\(songID)",
                songID: songID,
                title: song.title,
                artist: artist.isEmpty ? nil : artist,
                albumTitle: song.albumTitle,
                discNumber: song.discNumber,
                trackNumber: song.trackNumber,
                duration: song.duration,
                addedDate: song.libraryAddedDate,
                thumbnailURL: artwork?.url(width: 160, height: 160),
                artworkURL: artwork?.url(width: 900, height: 900),
                shareURL: song.url
            )
        }
    }

    private static func fetchMusicKitPage(offset: Int, limit: Int) async throws -> [Song] {
        var request = MusicLibraryRequest<Song>()
        request.limit = limit
        request.offset = offset
        request.includeOnlyDownloadedContent = false
        let response = try await request.response()
        return Array(response.items)
    }
}
