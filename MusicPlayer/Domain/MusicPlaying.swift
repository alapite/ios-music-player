import Foundation

struct PreparedQueuePlaybackError: LocalizedError {
    let cause: any Error

    var errorDescription: String? { cause.localizedDescription }
}

@MainActor
protocol MusicPlaying {
    /// Replaces the queue in the supplied order, preserving repeated song IDs, and starts playback.
    /// The live adapter must resolve the generation and assign the queue without suspending between them.
    /// If start fails after assignment, throws `PreparedQueuePlaybackError`.
    func submitQueue(_ entries: [LibraryEntry], generation: LibraryGeneration) async throws

    /// Yields the current state on subscription, then reports changes, including external ones.
    func playbackStates() -> AsyncStream<PlaybackState>

    func play() async throws
    func pause()
    func skipToNextEntry() async throws
    func skipToPreviousEntry() async throws
}
