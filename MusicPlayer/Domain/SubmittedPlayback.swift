struct SubmittedPlayback: Equatable, Sendable {
    enum Mode: Equatable, Sendable {
        case play
        case smartShuffle
    }

    /// Where an observed song falls in this order, as far as its song ID can establish.
    enum Position: Equatable, Sendable {
        case unknown
        case notInOrder
        /// The song was submitted more than once, so the playing occurrence can't be identified.
        case repeated
        case current(index: Int)
    }

    let sourceTitle: String
    let mode: Mode
    let entries: [LibraryEntry]
    let startFailed: Bool

    func position(of songID: String?) -> Position {
        guard let songID else { return .unknown }
        guard let index = entries.firstIndex(where: { $0.songID == songID }) else { return .notInOrder }
        let isRepeated = entries[(index + 1)...].contains { $0.songID == songID }
        return isRepeated ? .repeated : .current(index: index)
    }
}
