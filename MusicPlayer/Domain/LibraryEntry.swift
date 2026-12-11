import Foundation

struct LibraryEntry: Equatable, Identifiable, Sendable {
    /// Identifies this entry within the snapshot, even when another entry references the same song.
    let occurrenceID: String
    let songID: String
    let title: String
    let artist: String?
    let albumTitle: String?
    let discNumber: Int?
    let trackNumber: Int?
    let duration: TimeInterval?
    let addedDate: Date?
    let thumbnailURL: URL?
    let artworkURL: URL?
    let shareURL: URL?

    var id: String { occurrenceID }

    init(
        occurrenceID: String,
        songID: String,
        title: String,
        artist: String?,
        albumTitle: String? = nil,
        discNumber: Int? = nil,
        trackNumber: Int? = nil,
        duration: TimeInterval? = nil,
        addedDate: Date? = nil,
        thumbnailURL: URL? = nil,
        artworkURL: URL? = nil,
        shareURL: URL? = nil
    ) {
        self.occurrenceID = occurrenceID
        self.songID = songID
        self.title = title
        self.artist = artist
        self.albumTitle = albumTitle
        self.discNumber = discNumber
        self.trackNumber = trackNumber
        self.duration = duration
        self.addedDate = addedDate
        self.thumbnailURL = thumbnailURL
        self.artworkURL = artworkURL
        self.shareURL = shareURL
    }
}
