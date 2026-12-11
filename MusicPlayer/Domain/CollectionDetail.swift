struct CollectionDetail: Equatable, Sendable {
    struct Row: Equatable, Identifiable, Sendable {
        let id: String
        let title: String
        let artist: String?
        let entry: LibraryEntry?
        var discNumber: Int? = nil
        var trackNumber: Int? = nil
    }

    let summary: CollectionSummary
    let rows: [Row]

    var playableEntries: [LibraryEntry] { rows.compactMap(\.entry) }

    static func occurrenceID(in id: CollectionID, position: Int) -> String {
        "\(id.kind):\(id.rawID):\(position)"
    }
}

struct CollectionLinks: Equatable, Sendable {
    var album: CollectionID? = nil
    var artist: CollectionID? = nil
}
