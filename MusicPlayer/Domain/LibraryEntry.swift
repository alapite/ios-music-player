struct LibraryEntry: Equatable, Identifiable, Sendable {
    /// Identifies this entry within the snapshot, even when another entry references the same song.
    let occurrenceID: String
    let songID: String
    let title: String
    let artist: String?

    var id: String { occurrenceID }
}
