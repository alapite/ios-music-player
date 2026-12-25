import Combine
import MusicKit

@MainActor
final class SystemMusicPlayerDriver: SystemPlaybackDriving {
    private var player: SystemMusicPlayer { .shared }
    private let changes = PassthroughSubject<Void, Never>()
    private weak var observedQueue: MusicKit.MusicPlayer.Queue?
    private var stateObservation: AnyCancellable?
    private var queueObservation: AnyCancellable?

    init() {
        stateObservation = observe(player.state.objectWillChange)
        bindCurrentQueue()
    }

    var playbackStatus: MusicKit.MusicPlayer.PlaybackStatus { player.state.playbackStatus }
    var currentEntry: MusicKit.MusicPlayer.Queue.Entry? { player.queue.currentEntry }

    func disableShuffle() {
        player.state.shuffleMode = .off
    }

    func replaceQueue(with songs: [Song]) {
        player.queue = MusicKit.MusicPlayer.Queue(for: songs)
        refreshObservation()
    }

    func play() async throws {
        try await SystemMusicPlayer.shared.play()
    }

    func pause() {
        player.pause()
    }

    func skipToNextEntry() async throws {
        try await SystemMusicPlayer.shared.skipToNextEntry()
    }

    func skipToPreviousEntry() async throws {
        try await SystemMusicPlayer.shared.skipToPreviousEntry()
    }

    func observeChanges(_ onChange: @escaping @MainActor () -> Void) -> AnyCancellable {
        changes.sink { _ in onChange() }
    }

    func refreshObservation() {
        bindCurrentQueue()
        changes.send()
    }

    private func bindCurrentQueue() {
        let queue = player.queue
        guard queue !== observedQueue else { return }
        observedQueue = queue
        queueObservation = observe(queue.objectWillChange)
    }

    private func observe(_ publisher: AnyPublisher<Void, Never>) -> AnyCancellable {
        publisher.sink { @Sendable [weak self] _ in
            // MusicKit publishes before the change; reread the player on the next main-actor turn.
            Task { @MainActor in self?.refreshObservation() }
        }
    }
}
