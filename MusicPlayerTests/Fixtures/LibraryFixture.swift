import Foundation
@testable import MusicPlayer

enum LibraryFixture {
    static func entry(
        _ occurrenceID: String,
        songID: String? = nil,
        title: String? = nil,
        artist: String? = nil,
        albumTitle: String? = nil,
        discNumber: Int? = nil,
        trackNumber: Int? = nil,
        addedDate: Date? = nil
    ) -> LibraryEntry {
        LibraryEntry(
            occurrenceID: occurrenceID,
            songID: songID ?? occurrenceID,
            title: title ?? occurrenceID,
            artist: artist,
            albumTitle: albumTitle,
            discNumber: discNumber,
            trackNumber: trackNumber,
            addedDate: addedDate
        )
    }

    static func snapshot(_ entries: [LibraryEntry] = []) -> LibrarySnapshot {
        LibrarySnapshot(generation: LibraryGeneration(), entries: entries)
    }
}
