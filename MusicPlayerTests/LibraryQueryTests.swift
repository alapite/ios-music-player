import Foundation
import Testing
@testable import MusicPlayer

struct LibraryQueryTests {
    private let locale = Locale(identifier: "en_US_POSIX")

    @Test func searchMatchesAcrossFields() {
        let a = LibraryFixture.entry("a", title: "Nïght Drive", artist: "Míra", albumTitle: "Northbound")
        let b = LibraryFixture.entry("b", title: "Night Drive", artist: "Mira", albumTitle: "Southbound")
        let collection = CollectionSummary(
            id: CollectionID(kind: .album, rawID: "1"), name: "Nórthbound", subtitle: "Mira"
        )
        let sameName = CollectionSummary(
            id: CollectionID(kind: .playlist, rawID: "1"), name: "Nórthbound", subtitle: nil
        )
        let query = LibraryQuery(entries: [b, a], collections: [collection, sameName], locale: locale)

        #expect(query.songs(matching: " \tNIGHT\nmira NORTH ") == [a])
        #expect(query.songs(matching: "mira unknown").isEmpty)
        #expect(query.songs(matching: " ").count == 2)
        #expect(query.globalResults(matching: "\n\t") == nil)
        #expect(query.globalResults(matching: "north mira")?.songs == [a])
        #expect(query.globalResults(matching: "north mira")?.collections == [collection])
        #expect(query.globalResults(matching: "north")?.collections == [collection, sameName])
        #expect(collection.id != sameName.id)
    }

    @Test func sortsSongsWithMissingValuesLastAndStableTitleTies() {
        let old = Date(timeIntervalSince1970: 100)
        let recent = Date(timeIntervalSince1970: 200)
        let a = LibraryFixture.entry("a", title: "Wind", artist: "Mira", albumTitle: "North", addedDate: recent)
        let b = LibraryFixture.entry("b", title: "Air", artist: "Mira", albumTitle: "North", addedDate: old)
        let c = LibraryFixture.entry("c", title: "Breeze", artist: "Ellis", addedDate: recent)
        let d = LibraryFixture.entry("d", title: "Áir", artist: "Mira", albumTitle: "North")
        let e = LibraryFixture.entry("e", title: "Aardvark")
        let query = LibraryQuery(entries: [d, a, b, c, e], locale: locale)

        #expect(query.songs(matching: "") == [e, d, b, c, a])
        #expect(query.songs(matching: "", sort: .artist) == [c, d, b, a, e])
        #expect(query.songs(matching: "", sort: .album) == [d, b, a, e, c])
        #expect(query.songs(matching: "", sort: .recentlyAdded) == [c, a, b, e, d])
    }

    @Test func albumTracksUseDiscThenTrackThenOriginalOffset() {
        let a = LibraryFixture.entry("a", discNumber: 2, trackNumber: 1)
        let b = LibraryFixture.entry("b", discNumber: 1, trackNumber: 2)
        let c = LibraryFixture.entry("c", discNumber: 1, trackNumber: 2)
        let d = LibraryFixture.entry("d", discNumber: 1)
        let e = LibraryFixture.entry("e", trackNumber: 1)
        let f = LibraryFixture.entry("f", discNumber: 1, trackNumber: 1)

        #expect(LibraryQuery.albumTracks([a, c, d, b, e, f]) == [f, c, b, d, a, e])
    }

    @MainActor
    @Test func olderQueryCannotOverwriteNewerResults() async {
        let older = LibraryFixture.entry("old", title: "Older Match")
        let second = LibraryFixture.entry("b", title: "Newer Zulu")
        let first = LibraryFixture.entry("a", title: "Néwer Alpha")
        let filler = (0..<9_997).map { LibraryFixture.entry("filler-\($0)") }
        let gate = SearchDelayGate()
        let search = LibrarySearchModel(locale: locale, delay: gate.delay)
        search.updateSnapshot(LibraryFixture.snapshot([older, second, first] + filler))
        var arrivals = gate.arrivals.makeAsyncIterator()

        let oldRequest = Task { await search.search("older") }
        #expect(await arrivals.next() == 0)
        let newRequest = Task { await search.search("newer") }
        #expect(await arrivals.next() == 1)

        gate.release(1)
        await newRequest.value
        #expect(search.results == [first, second])

        gate.release(0)
        await oldRequest.value
        #expect(search.results == [first, second])
        #expect(gate.cancelled == [0])
    }

    @MainActor
    @Test func oldGenerationCannotPublishResultsAfterReplacementOrRevocation() async {
        let old = LibraryFixture.entry("old", title: "Same query")
        let new = LibraryFixture.entry("new", title: "Same query")
        let gate = SearchDelayGate()
        let search = LibrarySearchModel(locale: locale, delay: gate.delay)
        var arrivals = gate.arrivals.makeAsyncIterator()
        search.updateSnapshot(LibraryFixture.snapshot([old]))

        let oldRequest = Task { await search.search("same") }
        #expect(await arrivals.next() == 0)
        search.updateSnapshot(LibraryFixture.snapshot([new]))
        let newRequest = Task { await search.search("same") }
        #expect(await arrivals.next() == 1)

        gate.release(1)
        await newRequest.value
        #expect(search.results == [new])
        gate.release(0)
        await oldRequest.value
        #expect(search.results == [new])

        let revokedRequest = Task { await search.search("query") }
        #expect(await arrivals.next() == 2)
        search.updateSnapshot(nil)
        gate.release(2)
        await revokedRequest.value
        #expect(search.results.isEmpty)
    }

    @MainActor
    @Test func globalSearchDebouncesAndPublishesSongsAndCollectionsTogether() async {
        let song = LibraryFixture.entry("song", title: "Night Drive", artist: "Míra")
        let album = CollectionSummary(id: CollectionID(kind: .album, rawID: "album"), name: "Northbound", subtitle: "Mira")
        let gate = SearchDelayGate()
        let search = LibrarySearchModel(scope: .global, locale: locale, delay: gate.delay)
        search.updateSnapshot(LibraryFixture.snapshot([song]), collections: [album])
        var arrivals = gate.arrivals.makeAsyncIterator()

        let request = Task { await search.search("mira") }
        #expect(await arrivals.next() == 0)
        #expect(search.result == nil)
        gate.release(0)
        await request.value
        #expect(search.result == LibraryQuery.Results(songs: [song], collections: [album]))

        let cleared = Task { await search.search(" \n") }
        #expect(await arrivals.next() == 1)
        gate.release(1)
        await cleared.value
        #expect(search.result == nil)
    }
}

@MainActor
private final class SearchDelayGate {
    private let stream = AsyncStream.makeStream(of: Int.self)
    private var continuations: [Int: CheckedContinuation<Void, Never>] = [:]
    private var nextID = 0
    private(set) var cancelled: [Int] = []

    var arrivals: AsyncStream<Int> { stream.stream }

    func delay() async {
        let id = nextID
        nextID += 1
        await withCheckedContinuation { continuation in
            continuations[id] = continuation
            stream.continuation.yield(id)
        }
        if Task.isCancelled { cancelled.append(id) }
    }

    func release(_ id: Int) {
        continuations.removeValue(forKey: id)?.resume()
    }
}
