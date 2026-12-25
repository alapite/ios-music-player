import Foundation

struct PlaybackState: Equatable, Sendable {
    enum Status: Equatable, Sendable {
        case stopped
        case playing
        case paused
        case interrupted
        case seekingForward
        case seekingBackward
        case unknown
    }

    let status: Status
    /// The observed source song, which may be outside the submitted library snapshot.
    let songID: String?
    let title: String?
    let artist: String?
    var artworkURL: URL? = nil
}
