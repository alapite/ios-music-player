import Testing
@testable import MusicPlayer

@MainActor
struct CollectionModelTests {
    @Test func editInvalidatesOnlyChangedDetail() async throws {
        let first = CollectionID(kind: .playlist, rawID: "first")
        let second = CollectionID(kind: .playlist, rawID: "second")
        let generation = LibraryGeneration()
        let model = CollectionModel(loader: CollectionStub(), authorization: CollectionAuthorization())
        model.updateGeneration(generation)

        await model.loadDetail(first)
        await model.loadDetail(second)
        let old = try #require(model.detail(first))
        let unaffected = try #require(model.detail(second))
        model.invalidateDetail(first)

        #expect(!model.isCurrent(old))
        #expect(model.isCurrent(unaffected))
        await model.loadDetail(first)
        let refreshed = try #require(model.detail(first))
        #expect(refreshed.revision != old.revision)

        model.updateGeneration(LibraryGeneration())
        #expect(!model.isCurrent(refreshed))
        #expect(!model.isCurrent(unaffected))
        await model.loadDetail(first)
        #expect(model.detail(first)?.generation != generation)
    }

    @Test func lateDetailCannotReturnAfterRevocation() async {
        let id = CollectionID(kind: .album, rawID: "one")
        let access = CollectionAuthorization()
        let loader = CollectionStub()
        let model = CollectionModel(loader: loader, authorization: access)
        model.updateGeneration(LibraryGeneration())
        loader.beforeDetail = {
            access.status = .denied
        }

        await model.loadDetail(id)

        #expect(model.detail(id) == nil)
        #expect(model.generation == nil)
        #expect(loader.invalidations > 0)
    }

    @Test func invalidatingAnInFlightDetailCancelsItsLoader() async {
        let id = CollectionID(kind: .playlist, rawID: "one")
        let loader = CollectionStub()
        let model = CollectionModel(loader: loader, authorization: CollectionAuthorization())
        model.updateGeneration(LibraryGeneration())
        loader.beforeDetail = {
            model.invalidateDetail(id)
            #expect(Task.isCancelled)
        }

        await model.loadDetail(id)

        #expect(model.detail(id) == nil)
        #expect(!Task.isCancelled)
        loader.beforeDetail = nil
        await model.loadDetail(id)
        #expect(model.detail(id) != nil)
    }

    #if DEBUG
    @Test func staleDetailCannotSubmitAfterReload() async throws {
        let model = MusicPlayerServices.make(arguments: ["-demoLibrary"]).makeModel()
        let id = CollectionID(kind: .playlist, rawID: "evening-drive")
        await model.refreshAuthorization()
        let collections = try #require(model.collections)
        await collections.loadDetail(id)
        let stale = try #require(collections.detail(id))
        collections.invalidateDetail(id)
        await collections.loadDetail(id)

        await model.submit(.play, from: stale)
        #expect(model.submittedPlayback == nil)

        let current = try #require(collections.detail(id))
        await model.submit(.play, from: current)
        #expect(model.submittedPlayback?.entries.map(\.songID) == ["night-drive", "coast-road", "night-drive", "playlist-only"])
    }
    #endif
}

@MainActor
private final class CollectionAuthorization: LibraryAuthorizing {
    var status: LibraryAuthorizationStatus = .authorized
    func request() async -> LibraryAuthorizationStatus { status }
}

@MainActor
private final class CollectionStub: CollectionLoading {
    var beforeDetail: (() -> Void)?
    private(set) var invalidations = 0

    func summaries(kind: CollectionKind, generation: LibraryGeneration) async throws -> [CollectionSummary] { [] }

    func detail(id: CollectionID, generation: LibraryGeneration) async throws -> CollectionDetail {
        beforeDetail?()
        return .init(summary: .init(id: id, name: id.rawID, subtitle: nil), rows: [])
    }

    func invalidateCollections() { invalidations += 1 }
}
