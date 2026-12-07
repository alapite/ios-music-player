/// Temporary composition until the live library and playback adapters are wired in.
@MainActor
struct ScaffoldMusicServices: LibraryAuthorizing, LibraryLoading, MusicPlaying {
    private enum Unavailable: Error {
        case liveAdaptersRequired
    }

    var status: LibraryAuthorizationStatus { .notDetermined }

    func request() async -> LibraryAuthorizationStatus { status }
    func load() async throws -> LibrarySnapshot { throw Unavailable.liveAdaptersRequired }
    func invalidate() {}

    func submitQueue(_ entries: [LibraryEntry], generation: LibraryGeneration) async throws {
        throw Unavailable.liveAdaptersRequired
    }

    func playbackStates() -> AsyncStream<PlaybackState> {
        AsyncStream { continuation in
            continuation.yield(PlaybackState(status: .unknown, songID: nil, title: nil, artist: nil))
            continuation.finish()
        }
    }

    func play() async throws { throw Unavailable.liveAdaptersRequired }
    func pause() {}
    func skipToNextEntry() async throws { throw Unavailable.liveAdaptersRequired }
}
