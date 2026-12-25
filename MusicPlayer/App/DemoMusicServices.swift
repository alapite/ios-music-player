#if DEBUG
import Foundation

@MainActor
final class DemoMusicServices: LibraryAuthorizing, LibraryLoading, CollectionLoading, MusicPlaying {
    private enum DemoError: LocalizedError {
        case staleQueue
        case prepared
        case missingCollection

        var errorDescription: String? {
            switch self {
            case .staleQueue: "Reload the demo library and try again."
            case .prepared: "The queue is ready. Try starting playback again."
            case .missingCollection: "This demo collection is unavailable."
            }
        }
    }

    private let data: DemoLibraryData
    private var failNextStart: Bool
    let status: LibraryAuthorizationStatus
    private var snapshot: LibrarySnapshot?
    private var queue: [LibraryEntry] = []
    private var currentIndex = 0
    private var playbackStatus: PlaybackState.Status = .stopped
    private var subscribers: [UUID: AsyncStream<PlaybackState>.Continuation] = [:]

    init(arguments: [String]) {
        data = DemoLibraryData(large: arguments.contains("-demoLarge"), empty: arguments.contains("-demoEmpty"))
        status = arguments.contains("-demoDenied") ? .denied : .authorized
        failNextStart = arguments.contains("-demoFailOnce")
        if arguments.contains("-demoPlaying"), !data.entries.isEmpty {
            queue = data.entries
            playbackStatus = .playing
        }
    }

    func request() async -> LibraryAuthorizationStatus { status }

    func load() async throws -> LibrarySnapshot {
        guard status == .authorized else { throw DemoError.staleQueue }
        let snapshot = LibrarySnapshot(generation: LibraryGeneration(), entries: data.entries)
        self.snapshot = snapshot
        return snapshot
    }

    func invalidate() { snapshot = nil }

    func invalidateCollections() {}

    func summaries(kind: CollectionKind, generation: LibraryGeneration) async throws -> [CollectionSummary] {
        try requireGeneration(generation)
        return data.summaries(kind)
    }

    func detail(id: CollectionID, generation: LibraryGeneration) async throws -> CollectionDetail {
        try requireGeneration(generation)
        guard let detail = data.detail(id) else { throw DemoError.missingCollection }
        return detail
    }

    func links(songID: String, generation: LibraryGeneration) async throws -> CollectionLinks {
        try requireGeneration(generation)
        return data.links(songID)
    }

    func submitQueue(_ entries: [LibraryEntry], generation: LibraryGeneration) async throws {
        try requireGeneration(generation)
        guard !entries.isEmpty else { throw DemoError.staleQueue }
        queue = entries
        currentIndex = 0
        if failNextStart {
            failNextStart = false
            setStatus(.paused)
            throw PreparedQueuePlaybackError(cause: DemoError.prepared)
        }
        setStatus(.playing)
    }

    private func requireGeneration(_ generation: LibraryGeneration) throws {
        guard status == .authorized, snapshot?.generation == generation else { throw DemoError.staleQueue }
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
        if queue.indices.contains(currentIndex + 1) {
            currentIndex += 1
            setStatus(playbackStatus)
        } else {
            setStatus(.stopped)
        }
    }

    func skipToPreviousEntry() async throws {
        guard !queue.isEmpty else { return }
        currentIndex = max(0, currentIndex - 1)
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
