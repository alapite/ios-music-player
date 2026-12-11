import Foundation
import Observation

@MainActor
@Observable
final class LibrarySearchModel {
    private(set) var result: LibraryQuery.Results?
    var results: [LibraryEntry] { result?.songs ?? [] }

    private let scope: LibraryQuery.Scope
    private let locale: Locale
    private let delay: @MainActor () async throws -> Void
    private var snapshot: LibrarySnapshot?
    private var collections: [CollectionSummary] = []
    private var requestedText: String?
    private var publishedQuery: (text: String, sort: LibraryQuery.SongSort)?
    @ObservationIgnored private var indexTask: Task<LibraryQuery, Never>?
    @ObservationIgnored private var searchTask: Task<LibraryQuery.Results?, Error>?
    private var requestID: UUID?

    init(
        scope: LibraryQuery.Scope = .songs,
        locale: Locale = .current,
        delay: @escaping @MainActor () async throws -> Void = { try await Task.sleep(for: .milliseconds(150)) }
    ) {
        self.scope = scope
        self.locale = locale
        self.delay = delay
    }

    func result(matching text: String, sort: LibraryQuery.SongSort = .title) -> LibraryQuery.Results? {
        guard publishedQuery?.text == text, publishedQuery?.sort == sort else { return nil }
        return result
    }

    func updateSnapshot(_ snapshot: LibrarySnapshot?, collections: [CollectionSummary] = []) {
        let summaries = snapshot == nil ? [] : collections
        guard self.snapshot?.generation != snapshot?.generation || self.collections != summaries else { return }
        searchTask?.cancel()
        indexTask?.cancel()
        searchTask = nil
        indexTask = nil
        requestID = nil
        requestedText = nil
        publishedQuery = nil
        result = nil
        self.snapshot = snapshot
        self.collections = summaries
    }

    func search(_ text: String, sort: LibraryQuery.SongSort = .title) async {
        guard let snapshot, !Task.isCancelled else { return }
        if publishedQuery?.text == text, publishedQuery?.sort == sort { return }
        searchTask?.cancel()
        let debounce = requestedText != text
        requestedText = text
        result = nil
        publishedQuery = nil
        let id = UUID()
        requestID = id
        let task = Task { [weak self, delay, scope] in
            if debounce { try await delay() }
            try Task.checkCancellation()
            guard let self, self.snapshot?.generation == snapshot.generation else { throw CancellationError() }
            let index = await self.index(for: snapshot).value
            return try await index.filteredResults(matching: text, sort: sort, scope: scope)
        }
        searchTask = task
        defer {
            if requestID == id {
                requestID = nil
                searchTask = nil
            }
        }

        let outcome = await withTaskCancellationHandler {
            await task.result
        } onCancel: {
            task.cancel()
        }
        guard !Task.isCancelled, requestID == id, self.snapshot?.generation == snapshot.generation,
              case .success(let matches) = outcome else { return }
        result = matches
        publishedQuery = (text, sort)
    }

    private func index(for snapshot: LibrarySnapshot) -> Task<LibraryQuery, Never> {
        if let indexTask { return indexTask }
        let task = Task.detached(priority: .userInitiated) { [collections, locale] in
            LibraryQuery(entries: snapshot.entries, collections: collections, locale: locale)
        }
        indexTask = task
        return task
    }
}
