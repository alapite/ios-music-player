import Foundation
import MusicKit
import Testing
@testable import MusicPlayer

@MainActor
struct LiveCollectionLoaderTests {
    @Test func summaryKindsFailIndependently() async throws {
        let album = try collectionItem(Album.self, id: "same", type: "albums", name: "North")
        let artist = try collectionItem(Artist.self, id: "same", type: "artists", name: "Mira")
        let store = LiveSongStore()
        let generation = store.publish([])
        var albumOffsets: [Int] = []
        let loader = LiveCollectionLoader(authorization: CollectionAccess(), store: store, fetchPage: { kind, offset, limit in
            #expect(limit == 100)
            switch kind {
            case .album:
                albumOffsets.append(offset)
                return offset == 0 ? [.album(album), .album(album)] : []
            case .artist: return offset == 0 ? [.artist(artist)] : []
            case .playlist: throw Failure.unavailable
            }
        })

        let albums = try await loader.summaries(kind: .album, generation: generation)
        await #expect(throws: Failure.unavailable) {
            try await loader.summaries(kind: .playlist, generation: generation)
        }
        let artists = try await loader.summaries(kind: .artist, generation: generation)
        #expect(try await loader.summaries(kind: .album, generation: generation) == albums)
        #expect(albums.map(\.id) == [CollectionID(kind: .album, rawID: "same")])
        #expect(artists.map(\.id) == [CollectionID(kind: .artist, rawID: "same")])
        #expect(albumOffsets == [0, 2])
    }

    @Test func concurrentSummaryReadsShareTheSamePageRequest() async throws {
        let album = try collectionItem(Album.self, id: "one", type: "albums", name: "North")
        let store = LiveSongStore()
        let generation = store.publish([])
        let arrivals = AsyncStream.makeStream(of: Void.self)
        var arrivalsIterator = arrivals.stream.makeAsyncIterator()
        var firstPage: CheckedContinuation<Void, Never>?
        var offsets: [Int] = []
        let loader = LiveCollectionLoader(authorization: CollectionAccess(), store: store, fetchPage: { _, offset, _ in
            offsets.append(offset)
            guard offset == 0 else { return [] }
            if offsets.count == 1 {
                await withCheckedContinuation { continuation in
                    firstPage = continuation
                    arrivals.continuation.yield()
                }
            }
            return [.album(album)]
        })

        let first = Task { try await loader.summaries(kind: .album, generation: generation) }
        _ = await arrivalsIterator.next()
        let second = Task {
            arrivals.continuation.yield()
            return try await loader.summaries(kind: .album, generation: generation)
        }
        _ = await arrivalsIterator.next()
        firstPage?.resume()

        let firstResult = try await first.value
        let secondResult = try await second.value
        #expect(firstResult == secondResult)
        #expect(offsets == [0, 1])
    }

    @Test func playlistKeepsDuplicatesAndUnavailablePositions() async throws {
        let playlist = try collectionItem(Playlist.self, id: "evening", type: "playlists", name: "Evening")
        let song = try MusicKitFixture.song("one", playable: true)
        let unavailable = try MusicKitFixture.song("unavailable")
        let store = LiveSongStore()
        let generation = store.publish([song])
        var failBatch = true
        let loader = LiveCollectionLoader(authorization: CollectionAccess(), store: store, fetchRows: { _ in
            LiveCollectionLoader.RowPage(rows: [.song(song), .unavailable(title: "Video", artist: "Mira")]) {
                if failBatch { throw Failure.unavailable }
                return .init(rows: [.song(song), .song(unavailable), .unavailable(title: "Missing", artist: nil)])
            }
        }, fetchPage: { _, offset, _ in offset == 0 ? [.playlist(playlist)] : [] })
        let id = CollectionID(kind: .playlist, rawID: "evening")

        await #expect(throws: Failure.unavailable) {
            try await loader.detail(id: id, generation: generation)
        }
        failBatch = false
        let detail = try await loader.detail(id: id, generation: generation)
        #expect(detail.rows.map(\.title) == ["one", "Video", "one", "unavailable", "Missing"])
        #expect(detail.playableEntries.map(\.songID) == ["one", "one"])
        #expect(detail.playableEntries.map(\.id) == [detail.rows[0].id, detail.rows[2].id])
        #expect(Set(detail.rows.map(\.id)).count == 5)
    }

    @Test func playlistOnlySongsResolveWithoutInvalidatingLibrary() async throws {
        let playlist = try collectionItem(Playlist.self, id: "evening", type: "playlists", name: "Evening")
        let original = try MusicKitFixture.song("shared", title: "Original", playable: true)
        let copy = try MusicKitFixture.song("shared", title: "Playlist metadata", playable: true)
        let exclusive = try MusicKitFixture.song("exclusive", playable: true)
        let unavailable = try MusicKitFixture.song("unavailable")
        let store = LiveSongStore()
        let generation = store.publish([original])
        let loader = LiveCollectionLoader(authorization: CollectionAccess(), store: store, fetchRows: { _ in
            .init(rows: [.song(exclusive), .song(copy), .song(exclusive), .song(unavailable)])
        }, fetchPage: { _, offset, _ in offset == 0 ? [.playlist(playlist)] : [] })

        let detail = try await loader.detail(id: .init(kind: .playlist, rawID: "evening"), generation: generation)
        let resolved = try store.resolve(generation: generation, songIDs: detail.playableEntries.map(\.songID))
        #expect(resolved.map(\.title) == ["exclusive", "Original", "exclusive"])
        #expect(throws: LiveSongStore.ResolutionError.missingSong("unavailable")) {
            try store.resolve(generation: generation, songIDs: ["unavailable"])
        }
    }
}

private enum Failure: Error { case unavailable }

private func collectionItem<Item: Decodable>(_ item: Item.Type, id: String, type: String, name: String) throws -> Item {
    let data = try JSONSerialization.data(withJSONObject: [
        "id": id, "type": type,
        "attributes": ["name": name, "artistName": "Mira", "trackCount": 2],
    ])
    return try JSONDecoder().decode(item, from: data)
}

@MainActor
private final class CollectionAccess: LibraryAuthorizing {
    var status: LibraryAuthorizationStatus = .authorized
    func request() async -> LibraryAuthorizationStatus {
        Issue.record("Collections must not request access.")
        return status
    }
}
