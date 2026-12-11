import Foundation
import Observation

@MainActor
@Observable
final class LibraryScreenModel {
    enum Phase: Equatable {
        case loading
        case connect
        case connecting
        case denied
        case restricted
        case empty
        case ready
        case failed(String)
    }

    enum PlaybackAction: Equatable {
        case shuffle
        case play
        case pause
        case skip
    }

    struct PlaybackFailure: Equatable {
        let message: String
        let retryAction: PlaybackAction
    }

    private let authorization: any LibraryAuthorizing
    private let coordinator: LibraryCoordinator
    private let player: any MusicPlaying
    private var hasCheckedAccess = false
    private var isConnecting = false
    private var refreshID: UUID?
    private var loadError: String?
    private var activePlaybackAction: PlaybackAction?
    private(set) var playback: PlaybackState?
    private(set) var playbackFailure: PlaybackFailure?

    var phase: Phase {
        if isConnecting { return .connecting }
        if !hasCheckedAccess { return .loading }
        switch coordinator.authorizationStatus {
        case .notDetermined: return .connect
        case .denied: return .denied
        case .restricted: return .restricted
        case .authorized:
            if coordinator.snapshot == nil {
                if refreshID != nil { return .loading }
                if let loadError { return .failed(loadError) }
                return .loading
            }
            return entries.isEmpty ? .empty : .ready
        }
    }

    var entries: [LibraryEntry] { coordinator.snapshot?.entries ?? [] }
    var submittedPlayback: SubmittedPlayback? { coordinator.submittedPlayback }
    var isRefreshingLibrary: Bool { coordinator.snapshot != nil && refreshID != nil }
    var refreshFailure: String? { coordinator.snapshot != nil && refreshID == nil ? loadError : nil }
    var isPlaybackBusy: Bool { activePlaybackAction != nil }
    var isShuffling: Bool { activePlaybackAction == .shuffle }
    var canShuffle: Bool { phase == .ready && !isRefreshingLibrary && !isPlaybackBusy }

    var canRetryPlayback: Bool {
        guard let playbackFailure, !isPlaybackBusy else { return false }
        return playbackFailure.retryAction != .shuffle || canShuffle
    }

    init(
        authorization: any LibraryAuthorizing,
        library: any LibraryLoading,
        player: any MusicPlaying,
        orderEntries: @escaping ([LibraryEntry]) -> [LibraryEntry]
    ) {
        self.authorization = authorization
        self.player = player
        coordinator = LibraryCoordinator(
            authorization: authorization,
            library: library,
            player: player,
            orderEntries: orderEntries
        )
    }

    func refreshAuthorization() async {
        guard !isConnecting else { return }
        await loadLibrary()
    }

    func connect() async {
        guard phase == .connect, !Task.isCancelled else { return }
        isConnecting = true
        defer { isConnecting = false }
        if authorization.status == .notDetermined {
            _ = await authorization.request()
        }
        await loadLibrary()
    }

    func observePlayback() async {
        for await state in player.playbackStates() {
            playback = state
        }
    }

    func performPlayback(_ action: PlaybackAction) async {
        guard !isPlaybackBusy, action != .shuffle || canShuffle else { return }
        activePlaybackAction = action
        playbackFailure = nil
        defer { activePlaybackAction = nil }

        do {
            switch action {
            case .shuffle: try await coordinator.shuffleLibrary()
            case .play: try await player.play()
            case .pause: player.pause()
            case .skip: try await player.skipToNextEntry()
            }
        } catch is CancellationError {
            return
        } catch {
            let retryAction: PlaybackAction = error is LiveSystemMusicPlayer.PreparedQueuePlaybackError ? .play : action
            playbackFailure = PlaybackFailure(message: error.localizedDescription, retryAction: retryAction)
        }
    }

    func retryPlayback() async {
        guard let playbackFailure else { return }
        await performPlayback(playbackFailure.retryAction)
    }

    private func loadLibrary() async {
        hasCheckedAccess = true
        guard coordinator.checkAuthorization() else {
            clearProtectedPresentation()
            return
        }
        guard !Task.isCancelled else { return }
        let request = UUID()
        refreshID = request
        defer {
            if refreshID == request { refreshID = nil }
        }

        let result: Result<Void, Error>
        do {
            try await coordinator.launch()
            result = .success(())
        } catch {
            result = .failure(error)
        }
        guard coordinator.checkAuthorization() else {
            clearProtectedPresentation()
            return
        }
        guard refreshID == request, !Task.isCancelled else { return }
        switch result {
        case .success: loadError = nil
        case .failure(is CancellationError): break
        case .failure(let error): loadError = error.localizedDescription
        }
    }

    private func clearProtectedPresentation() {
        refreshID = nil
        loadError = nil
        playbackFailure = nil
    }
}
