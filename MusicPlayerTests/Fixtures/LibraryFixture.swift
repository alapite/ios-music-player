@testable import MusicPlayer

enum LibraryFixture {
    static func entry(
        _ occurrenceID: String,
        songID: String? = nil,
        title: String? = nil,
        artist: String? = nil
    ) -> LibraryEntry {
        LibraryEntry(
            occurrenceID: occurrenceID,
            songID: songID ?? occurrenceID,
            title: title ?? occurrenceID,
            artist: artist
        )
    }

    static func snapshot(_ entries: [LibraryEntry] = []) -> LibrarySnapshot {
        LibrarySnapshot(generation: LibraryGeneration(), entries: entries)
    }
}
