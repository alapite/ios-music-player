import Foundation

struct LibraryGeneration: Hashable, Sendable {
    private let token = UUID()
}

struct LibrarySnapshot: Equatable, Sendable {
    let generation: LibraryGeneration
    let entries: [LibraryEntry]
}
