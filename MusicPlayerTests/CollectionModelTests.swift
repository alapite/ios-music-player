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
