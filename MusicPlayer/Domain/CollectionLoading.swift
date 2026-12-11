@MainActor
protocol CollectionLoading {
    func summaries(kind: CollectionKind, generation: LibraryGeneration) async throws -> [CollectionSummary]
    func detail(id: CollectionID, generation: LibraryGeneration) async throws -> CollectionDetail
    func links(songID: String, generation: LibraryGeneration) async throws -> CollectionLinks
    func invalidateCollections()
}

extension CollectionLoading {
    func links(songID: String, generation: LibraryGeneration) async throws -> CollectionLinks { .init() }
}
