@MainActor
protocol LibraryLoading {
    func load() async throws -> LibrarySnapshot

    /// Discards the active generation and prevents an in-flight load from publishing it again.
    func invalidate()
}
