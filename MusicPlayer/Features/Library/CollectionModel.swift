import Foundation
import Observation

@MainActor
@Observable
final class CollectionModel {
    enum State<Value: Equatable>: Equatable {
        case loading
        case loaded(Value)
        case failed(String)
    }

    struct DetailHandle: Equatable, Sendable {
        let detail: CollectionDetail
        let generation: LibraryGeneration
        let revision: UUID
    }

    private(set) var generation: LibraryGeneration?
    private(set) var summaries: [CollectionKind: State<[CollectionSummary]>] = [:]
    private(set) var details: [CollectionID: State<DetailHandle>] = [:]
    var allSummaries: [CollectionSummary] {
        CollectionKind.allCases.flatMap { kind -> [CollectionSummary] in
            if case .loaded(let values) = summaries[kind] { return values }
            return []
        }
    }

    private let loader: any CollectionLoading
    private let authorization: any LibraryAuthorizing
    @ObservationIgnored var onAccessLoss: (() -> Void)?
    @ObservationIgnored private var initialLoad: Task<Void, Never>?
    @ObservationIgnored private var summaryRequests: [CollectionKind: UUID] = [:]
    @ObservationIgnored private var detailRequests: [CollectionID: UUID] = [:]
    @ObservationIgnored private var detailTasks: [CollectionID: Task<Void, Never>] = [:]
    @ObservationIgnored private var knownLinks: [String: CollectionLinks] = [:]

    init(loader: any CollectionLoading, authorization: any LibraryAuthorizing) {
        self.loader = loader
        self.authorization = authorization
    }

    func updateGeneration(_ generation: LibraryGeneration?) {
        guard self.generation != generation else { return }
        initialLoad?.cancel()
        initialLoad = nil
        for task in detailTasks.values { task.cancel() }
        detailTasks.removeAll()
        loader.invalidateCollections()
        self.generation = generation
        summaries = [:]
        details = [:]
        summaryRequests = [:]
        detailRequests = [:]
        knownLinks = [:]
        guard generation != nil else { return }
        initialLoad = Task { [weak self] in
            await withTaskGroup(of: Void.self) { group in
                for kind in CollectionKind.allCases {
                    group.addTask { [weak self] in await self?.loadSummaries(kind) }
                }
            }
        }
    }

    func loadSummaries(_ kind: CollectionKind) async {
        guard let generation, checkAccess(), !Task.isCancelled,
              summaryRequests[kind] == nil else { return }
        let token = UUID()
        summaryRequests[kind] = token
        summaries[kind] = .loading
        defer {
            if summaryRequests[kind] == token { summaryRequests[kind] = nil }
        }
        let result = await capture { try await loader.summaries(kind: kind, generation: generation) }
        guard checkAccess(), self.generation == generation, summaryRequests[kind] == token else { return }
        summaries[kind] = state(for: result)
    }

    func detail(_ id: CollectionID) -> DetailHandle? {
        if case .loaded(let handle) = details[id] { return handle }
        return nil
    }

    func loadDetail(_ id: CollectionID) async {
        guard let generation, checkAccess(), !Task.isCancelled, detail(id) == nil else { return }
        if let task = detailTasks[id] {
            await task.value
            return
        }
        let token = UUID()
        detailRequests[id] = token
        details[id] = .loading
        let task = Task { [weak self] in
            guard let self else { return }
            await finishDetail(id, generation: generation, token: token)
        }
        detailTasks[id] = task
        await task.value
    }

    private func finishDetail(_ id: CollectionID, generation: LibraryGeneration, token: UUID) async {
        defer {
            if detailRequests[id] == token {
                detailRequests[id] = nil
                detailTasks[id] = nil
            }
        }
        let result = await capture { try await loader.detail(id: id, generation: generation) }
        guard checkAccess(), self.generation == generation, detailRequests[id] == token else { return }
        details[id] = state(for: result.map {
            DetailHandle(detail: $0, generation: generation, revision: token)
        })
    }

    func invalidateDetail(_ id: CollectionID) {
        detailTasks.removeValue(forKey: id)?.cancel()
        detailRequests[id] = nil
        details[id] = nil
    }

    func isCurrent(_ handle: DetailHandle) -> Bool {
        generation == handle.generation && detail(handle.detail.summary.id)?.revision == handle.revision
    }

    func links(for entry: LibraryEntry) async -> CollectionLinks {
        guard let generation, checkAccess() else { return .init() }
        if let cached = knownLinks[entry.songID] { return cached }
        let result = try? await loader.links(songID: entry.songID, generation: generation)
        guard checkAccess(), self.generation == generation, !Task.isCancelled, let result else { return .init() }
        knownLinks[entry.songID] = result
        return result
    }

    private func checkAccess() -> Bool {
        guard authorization.status == .authorized else {
            updateGeneration(nil)
            onAccessLoss?()
            return false
        }
        return true
    }

    private func state<Value>(for result: Result<Value, Error>) -> State<Value>? {
        guard !Task.isCancelled else { return nil }
        switch result {
        case .success(let value): return .loaded(value)
        case .failure(is CancellationError): return nil
        case .failure(let error): return .failed(error.localizedDescription)
        }
    }

    private func capture<Value>(_ operation: () async throws -> Value) async -> Result<Value, Error> {
        do { return .success(try await operation()) }
        catch { return .failure(error) }
    }
}
