#if DEBUG
import Foundation

@MainActor
final class DemoMusicServices: LibraryAuthorizing, LibraryLoading, MusicPlaying {
    private enum DemoError: LocalizedError {
        case staleQueue

        var errorDescription: String? { "Reload the demo library and try again." }
    }

    private static let entries: [LibraryEntry] = [
        ("Paper Cities", "Mira Vale"),
        ("Evening Static", "The Low Signals"),
        ("Blue Hours", "Ada Sol"),
        ("Drive Home Slowly", "Northbound"),
        ("Gold in the Gutter", "June Tides"),
        ("Under Glass", "Mira Vale"),
        ("Stay for the Rain", "Nico Reed"),
        ("Past the Last Light", "The Low Signals"),
        ("Wildflowers at Night", "Ada Sol"),
        ("Ordinary Weather", "June Tides"),
        ("Maps for Strangers", "Northbound"),
        ("Almost Morning", "Nico Reed"),
    ].enumerated().map { index, track in
        let id = "demo-\(index)"
        return LibraryEntry(occurrenceID: id, songID: id, title: track.0, artist: track.1)
    }

    private var snapshot: LibrarySnapshot?
    private var queue: [LibraryEntry] = []
    private var currentIndex = 0
    private var playbackStatus: PlaybackState.Status = .stopped
    private var subscribers: [UUID: AsyncStream<PlaybackState>.Continuation] = [:]

    init(startPlaying: Bool) {
        if startPlaying {
            queue = Self.entries
            playbackStatus = .playing
        }
    }

    var status: LibraryAuthorizationStatus { .authorized }

    func request() async -> LibraryAuthorizationStatus { status }

    func load() async throws -> LibrarySnapshot {
        let snapshot = LibrarySnapshot(generation: LibraryGeneration(), entries: Self.entries)
        self.snapshot = snapshot
        return snapshot
    }

    func invalidate() { snapshot = nil }

    func submitQueue(_ entries: [LibraryEntry], generation: LibraryGeneration) async throws {
        guard snapshot?.generation == generation, !entries.isEmpty else { throw DemoError.staleQueue }
        queue = entries
        currentIndex = 0
        setStatus(.playing)
    }

    func playbackStates() -> AsyncStream<PlaybackState> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: PlaybackState.self, bufferingPolicy: .bufferingNewest(1))
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.subscribers[id] = nil }
        }
        subscribers[id] = continuation
        continuation.yield(playbackState)
        return stream
    }

    func play() async throws {
        guard !queue.isEmpty else { return }
        setStatus(.playing)
    }

    func pause() {
        guard !queue.isEmpty else { return }
        setStatus(.paused)
    }

    func skipToNextEntry() async throws {
        guard !queue.isEmpty else { return }
        currentIndex = (currentIndex + 1) % queue.count
        setStatus(playbackStatus)
    }

    private var playbackState: PlaybackState {
        let current = queue.indices.contains(currentIndex) ? queue[currentIndex] : nil
        return PlaybackState(status: playbackStatus, songID: current?.songID, title: current?.title, artist: current?.artist)
    }

    private func setStatus(_ status: PlaybackState.Status) {
        playbackStatus = status
        let state = playbackState
        for continuation in subscribers.values {
            continuation.yield(state)
        }
    }
}
#endif
