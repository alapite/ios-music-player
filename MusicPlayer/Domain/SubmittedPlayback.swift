struct SubmittedPlayback: Equatable, Sendable {
    enum Mode: Equatable, Sendable {
        case play
        case smartShuffle
    }

    let sourceTitle: String
    let mode: Mode
    let entries: [LibraryEntry]
    let startFailed: Bool
}
