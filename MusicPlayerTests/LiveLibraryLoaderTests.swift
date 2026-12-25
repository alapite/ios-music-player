import Foundation
import MusicKit
import Testing
@testable import MusicPlayer

@MainActor
struct LiveLibraryLoaderTests {
    @Test func missingMetadataDoesNotDropPlayableSong() async throws {
        let bare = try MusicKitFixture.song("bare", playable: true)
        let detailed = try MusicKitFixture.song("detailed", playable: true, metadata: [
            "albumName": "Northbound",
            "discNumber": 2,
            "trackNumber": 3,
            "durationInMillis": 123_000,
            "artwork": ["url": "https://example.com/{w}x{h}.jpg", "width": 1200, "height": 1200],
            "url": "https://music.apple.com/us/song/example/123",
        ])
        let fixture = Fixture(pages: [[bare, detailed]])

        let snapshot = try await fixture.loader.load()

        #expect(snapshot.entries.map(\.songID) == ["bare", "detailed"])
        let first = try #require(snapshot.entries.first)
        #expect(first.id == first.occurrenceID)
        #expect(first.albumTitle == nil)
        #expect(first.discNumber == nil)
        #expect(first.trackNumber == nil)
        #expect(first.duration == nil)
        #expect(first.addedDate == nil)
        #expect(first.thumbnailURL == nil)
        #expect(first.artworkURL == nil)
        #expect(first.shareURL == nil)
        let second = try #require(snapshot.entries.last)
        #expect(second.albumTitle == "Northbound")
        #expect(second.discNumber == 2)
        #expect(second.trackNumber == 3)
        #expect(second.duration == 123)
        #expect(second.addedDate == detailed.libraryAddedDate)
        #expect(second.thumbnailURL?.absoluteString == "https://example.com/160x160.jpg")
        #expect(second.artworkURL?.absoluteString == "https://example.com/900x900.jpg")
        #expect(second.shareURL?.absoluteString == "https://music.apple.com/us/song/example/123")
    }

    @Test func loadsTwoPagesAndKeepsSameTitleSongsWithDistinctIDs() async throws {
        let first = try MusicKitFixture.song("first", title: "Shared Title", artist: "Example Artist", playable: true)
        let second = try MusicKitFixture.song("second", title: "Shared Title", artist: "", playable: true)
        let unavailable = try MusicKitFixture.song("unavailable")
        let fixture = Fixture(pages: [[first], [unavailable, second]])

        let snapshot = try await fixture.loader.load()

        #expect(fixture.source.offsets == [0, 1, 3])
        #expect(fixture.source.limits == [2, 2, 2])
        #expect(snapshot.entries.map(\.songID) == ["first", "second"])
        #expect(snapshot.entries.map(\.title) == ["Shared Title", "Shared Title"])
        #expect(snapshot.entries.map(\.artist) == ["Example Artist", nil])
        #expect(Set(snapshot.entries.map(\.occurrenceID)).count == 2)
        #expect(try fixture.store.resolve(generation: snapshot.generation, songIDs: ["second", "first"]) == [second, first])
        #expect(throws: LiveSongStore.ResolutionError.missingSong("unavailable")) {
            try fixture.store.resolve(generation: snapshot.generation, songIDs: ["unavailable"])
        }
    }

    @Test func emptyLibraryReplacesThePreviousGeneration() async throws {
        let fixture = Fixture(pages: [])
        let previous = fixture.store.publish([try MusicKitFixture.song("old", playable: true)])

        let snapshot = try await fixture.loader.load()

        #expect(snapshot.entries.isEmpty)
        #expect(fixture.source.offsets == [0])
        #expect(try fixture.store.resolve(generation: snapshot.generation, songIDs: []).isEmpty)
        expectStale(previous, in: fixture.store)
    }

    @Test func unplayableLibraryPublishesNoSongsAndContinuesPaging() async throws {
        let unavailable = try MusicKitFixture.song("unavailable")
        let fixture = Fixture(pages: [[unavailable], [unavailable]])

        let snapshot = try await fixture.loader.load()

        #expect(snapshot.entries.isEmpty)
        #expect(fixture.source.offsets == [0, 1, 2])
        #expect(throws: LiveSongStore.ResolutionError.missingSong("unavailable")) {
            try fixture.store.resolve(generation: snapshot.generation, songIDs: ["unavailable"])
        }
    }

    @Test func repeatedSongIDsGetDistinctOccurrences() async throws {
        let song = try MusicKitFixture.song("shared", playable: true)
        let fixture = Fixture(pages: [[song], [song]])

        let snapshot = try await fixture.loader.load()

        #expect(snapshot.entries.map(\.songID) == ["shared", "shared"])
        #expect(Set(snapshot.entries.map(\.occurrenceID)).count == 2)
        #expect(try fixture.store.resolve(generation: snapshot.generation, songIDs: ["shared", "shared"]) == [song, song])
    }

    @Test func secondPageFailureKeepsThePreviousGenerationAndRetryRestartsAtZero() async throws {
        let old = try MusicKitFixture.song("old", playable: true)
        let first = try MusicKitFixture.song("first", playable: true)
        let second = try MusicKitFixture.song("second", playable: true)
        let fixture = Fixture(pages: [[first], [second]])
        let previous = fixture.store.publish([old])
        fixture.source.failureOffset = 1
        fixture.source.beforeReturning[1] = {
            let retained = try? fixture.store.resolve(generation: previous, songIDs: ["old"])
            #expect(retained == [old])
        }

        await #expect(throws: PageSource.Failure.unavailable) {
            try await fixture.loader.load()
        }
        #expect(try fixture.store.resolve(generation: previous, songIDs: ["old"]) == [old])

        fixture.source.failureOffset = nil
        let snapshot = try await fixture.loader.load()

        #expect(fixture.source.offsets == [0, 1, 0, 1, 2])
        #expect(snapshot.entries.map(\.songID) == ["first", "second"])
        #expect(try fixture.store.resolve(generation: snapshot.generation, songIDs: ["first", "second"]) == [first, second])
        expectStale(previous, in: fixture.store)
    }

    @Test func incompleteInitialLoadCannotStartAShuffle() async throws {
        let first = try MusicKitFixture.song("first", playable: true)
        let fixture = Fixture(pages: [[first]])
        let player = QueueSubmissionSpy()
        let coordinator = LibraryCoordinator(
            authorization: fixture.authorization,
            library: fixture.loader,
            player: player,
            orderEntries: { $0 }
        )
        fixture.source.failureOffset = 1
        fixture.source.beforeReturning[1] = {
            try await coordinator.shuffleLibrary()
        }

        await #expect(throws: PageSource.Failure.unavailable) {
            try await coordinator.launch()
        }
        try await coordinator.shuffleLibrary()

        #expect(fixture.source.offsets == [0, 1])
        #expect(coordinator.snapshot == nil)
        #expect(player.submissions.isEmpty)
    }

    @Test func unauthorizedLoadClearsTheStoreWithoutFetching() async throws {
        let fixture = Fixture(pages: [])
        let previous = fixture.store.publish([try MusicKitFixture.song("old", playable: true)])
        fixture.authorization.status = .notDetermined

        await #expect(throws: LiveLibraryLoader.LoadError.notAuthorized(.notDetermined)) {
            try await fixture.loader.load()
        }

        #expect(fixture.source.offsets.isEmpty)
        expectStale(previous, in: fixture.store)
    }

    @Test func accessLossDuringSecondPageInvalidatesTheGeneration() async throws {
        let first = try MusicKitFixture.song("first", playable: true)
        let fixture = Fixture(pages: [[first], [first]])
        let previous = fixture.store.publish([first])
        fixture.source.beforeReturning[1] = {
            fixture.authorization.status = .denied
        }

        await #expect(throws: LiveLibraryLoader.LoadError.notAuthorized(.denied)) {
            try await fixture.loader.load()
        }

        #expect(fixture.source.offsets == [0, 1])
        expectStale(previous, in: fixture.store)
    }

    @Test func explicitInvalidationClearsTheGenerationAndDiscardsAnInFlightPage() async throws {
        let first = try MusicKitFixture.song("first", playable: true)
        let fixture = Fixture(pages: [[first], [first]])
        let previous = fixture.store.publish([first])
        fixture.source.beforeReturning[1] = {
            fixture.loader.invalidate()
            expectStale(previous, in: fixture.store)
        }

        await #expect(throws: CancellationError.self) {
            try await fixture.loader.load()
        }

        #expect(fixture.source.offsets == [0, 1])
    }

    @Test func newerRefreshWinsEvenWhenTheOlderPageReturnsLast() async throws {
        let old = try MusicKitFixture.song("old", playable: true)
        let new = try MusicKitFixture.song("new", playable: true)
        let fixture = Fixture(pages: [[old], [old]])
        var newestSnapshot: LibrarySnapshot?
        fixture.source.beforeReturning[1] = {
            fixture.source.replacePages([[new]])
            newestSnapshot = try await fixture.loader.load()
        }

        await #expect(throws: CancellationError.self) {
            try await fixture.loader.load()
        }

        let newest = try #require(newestSnapshot)
        #expect(newest.entries.map(\.songID) == ["new"])
        #expect(try fixture.store.resolve(generation: newest.generation, songIDs: ["new"]) == [new])
        #expect(throws: LiveSongStore.ResolutionError.missingSong("old")) {
            try fixture.store.resolve(generation: newest.generation, songIDs: ["old"])
        }
    }

    @Test func canceledRefreshLeavesThePreviousGenerationIntact() async throws {
        let old = try MusicKitFixture.song("old", playable: true)
        let first = try MusicKitFixture.song("first", playable: true)
        let fixture = Fixture(pages: [[first], [first]])
        let previous = fixture.store.publish([old])
        fixture.source.beforeReturning[1] = {
            withUnsafeCurrentTask { $0?.cancel() }
        }
        let load = Task { try await fixture.loader.load() }

        await #expect(throws: CancellationError.self) {
            try await load.value
        }

        #expect(fixture.source.offsets == [0, 1])
        #expect(try fixture.store.resolve(generation: previous, songIDs: ["old"]) == [old])
    }

    @Test func publishesEveryEntryFromThePaginatedTenThousandSongFixture() async throws {
        let library = PaginatedLibraryFixture()
        let fixture = Fixture(pages: try library.songPages(), pageSize: PaginatedLibraryFixture.pageSize)
        let expectedIDs = library.entryPages.flatMap { $0.map(\.songID) }

        let snapshot = try await fixture.loader.load()

        #expect(snapshot.entries.count == 10_000)
        #expect(snapshot.entries.map(\.songID) == expectedIDs)
        #expect(fixture.source.offsets == Array(stride(from: 0, through: 10_000, by: 100)))
        let reorderedIDs = Array(expectedIDs.reversed())
        let resolved = try fixture.store.resolve(generation: snapshot.generation, songIDs: reorderedIDs)
        #expect(resolved.map(\.id.rawValue) == reorderedIDs)
    }
}

@MainActor
private func expectStale(_ generation: LibraryGeneration, in store: LiveSongStore) {
    #expect(throws: LiveSongStore.ResolutionError.staleGeneration) {
        try store.resolve(generation: generation, songIDs: [])
    }
}

@MainActor
private struct Fixture {
    let authorization = AuthorizationStub()
    let store = LiveSongStore()
    let source: PageSource
    let loader: LiveLibraryLoader

    init(pages: [[Song]], pageSize: Int = 2) {
        source = PageSource(pages)
        loader = LiveLibraryLoader(authorization: authorization, store: store, pageSize: pageSize, fetchPage: source.fetch)
    }
}

@MainActor
private final class AuthorizationStub: LibraryAuthorizing {
    var status: LibraryAuthorizationStatus = .authorized

    func request() async -> LibraryAuthorizationStatus {
        Issue.record("Library loading must not request access.")
        return status
    }
}

@MainActor
private final class PageSource {
    enum Failure: Error {
        case unavailable
    }

    private var pagesByOffset: [Int: [Song]] = [:]
    private(set) var offsets: [Int] = []
    private(set) var limits: [Int] = []
    var failureOffset: Int?
    var beforeReturning: [Int: @MainActor () async throws -> Void] = [:]

    init(_ pages: [[Song]]) {
        replacePages(pages)
    }

    func replacePages(_ pages: [[Song]]) {
        var offset = 0
        pagesByOffset.removeAll()
        for songs in pages {
            pagesByOffset[offset] = songs
            offset += songs.count
        }
    }

    func fetch(offset: Int, limit: Int) async throws -> [Song] {
        offsets.append(offset)
        limits.append(limit)
        let page = pagesByOffset[offset] ?? []
        let shouldFail = offset == failureOffset
        try await beforeReturning.removeValue(forKey: offset)?()
        if shouldFail { throw Failure.unavailable }
        return page
    }
}

@MainActor
private final class QueueSubmissionSpy: MusicPlaying {
    private(set) var submissions: [[LibraryEntry]] = []

    func submitQueue(_ entries: [LibraryEntry], generation: LibraryGeneration) async throws {
        submissions.append(entries)
    }

    func playbackStates() -> AsyncStream<PlaybackState> { AsyncStream { $0.finish() } }
    func play() async throws {}
    func pause() {}
    func skipToNextEntry() async throws {}
    func skipToPreviousEntry() async throws {}
}
