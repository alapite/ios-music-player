enum PlaybackSelection: Equatable, Sendable {
    case play
    case smartShuffle
    case from(String)

    func resolve(
        _ rows: [LibraryEntry],
        order: ([LibraryEntry]) -> [LibraryEntry]
    ) -> [LibraryEntry] {
        switch self {
        case .play:
            return rows
        case .smartShuffle:
            return rows.isEmpty ? [] : order(rows)
        case .from(let id):
            guard let index = rows.firstIndex(where: { $0.id == id }) else { return [] }
            return Array(rows[index...])
        }
    }
}
