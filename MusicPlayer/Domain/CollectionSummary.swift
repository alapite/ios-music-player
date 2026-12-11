enum CollectionKind: Hashable, Sendable {
    case album
    case artist
    case playlist
}

struct CollectionID: Hashable, Sendable {
    let kind: CollectionKind
    let rawID: String
}

struct CollectionSummary: Equatable, Identifiable, Sendable {
    let id: CollectionID
    let name: String
    let subtitle: String?
}
