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
        case previous
    }

    struct PlaybackFailure: Equatable {
        let message: String
        let retryStartsPlayback: Bool
    }

    private let authorization: any LibraryAuthorizing
    private let coordinator: LibraryCoordinator
    private let player: any MusicPlaying
    let songSearch = LibrarySearchModel()
    let globalSearch = LibrarySearchModel(scope: .global)
    let collections: CollectionModel?
    var songQuery = "" {
        didSet {
            if songQuery != oldValue { songAnchor = nil }
        }
    }
    var globalQuery = ""
    var songAnchor: Double?
    var songSort: LibraryQuery.SongSort = .title {
        didSet {
            if songSort != oldValue { songAnchor = nil }
        }
    }
    private var hasCheckedAccess = false
    private var isConnecting = false
    private var refreshID: UUID?
    private var loadError: String?
    private var activePlaybackAction: PlaybackAction?
    private(set) var playback: PlaybackState?
    private var transportFailure: (message: String, action: PlaybackAction)?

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
    var libraryGeneration: LibraryGeneration? { coordinator.snapshot?.generation }
    var canBrowse: Bool { libraryGeneration != nil }
    var canSubmitSelection: Bool { canBrowse && !isRefreshingLibrary && !isPlaybackBusy }
    var submittedPlayback: SubmittedPlayback? { coordinator.submittedPlayback }
    var submittedPosition: SubmittedPlayback.Position { submittedPlayback?.position(of: playback?.songID) ?? .unknown }
    var isRefreshingLibrary: Bool { coordinator.snapshot != nil && refreshID != nil }
    var refreshFailure: String? { coordinator.snapshot != nil && refreshID == nil ? loadError : nil }
    var isPlaybackBusy: Bool { activePlaybackAction != nil }
    var isShuffling: Bool { activePlaybackAction == .shuffle }
    var canShuffle: Bool { phase == .ready && !isRefreshingLibrary && !isPlaybackBusy }

    var playbackFailure: PlaybackFailure? {
        if let failure = coordinator.submissionFailure {
            return PlaybackFailure(message: failure.message, retryStartsPlayback: failure.startOnly)
        }
        return transportFailure.map { PlaybackFailure(message: $0.message, retryStartsPlayback: $0.action == .play) }
    }

    var canRetryPlayback: Bool {
        !isPlaybackBusy && (transportFailure != nil || (!isRefreshingLibrary && coordinator.submissionFailure != nil))
    }

    init(
        authorization: any LibraryAuthorizing,
        library: any LibraryLoading,
        player: any MusicPlaying,
        collections: (any CollectionLoading)? = nil,
        orderEntries: @escaping ([LibraryEntry]) -> [LibraryEntry]
    ) {
        self.authorization = authorization
        self.player = player
        self.collections = collections.map { CollectionModel(loader: $0, authorization: authorization) }
        coordinator = LibraryCoordinator(
            authorization: authorization,
            library: library,
            player: player,
            orderEntries: orderEntries
        )
        self.collections?.onAccessLoss = { [weak self] in _ = self?.checkLibraryAccess() }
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
            coordinator.observeCurrentSong(state.songID)
        }
    }

    func searchLibrary(_ text: String) async {
        guard checkLibraryAccess() else { return }
        await globalSearch.search(text)
    }

    func uniquelyPlayingSong(in rows: [LibraryEntry]) -> String? {
        guard let songID = playback?.songID,
              rows.lazy.filter({ $0.songID == songID }).prefix(2).count == 1 else { return nil }
        return songID
    }

    func performPlayback(_ action: PlaybackAction) async {
        guard !isPlaybackBusy else { return }
        let hasAccess = checkLibraryAccess()
        if action == .shuffle {
            guard hasAccess, canShuffle else { return }
        }
        coordinator.clearSubmissionRetry()
        await perform(action, isTransport: action != .shuffle) {
            switch action {
            case .shuffle: try await coordinator.shuffleLibrary()
            case .play: try await player.play()
            case .pause: player.pause()
            case .skip: try await player.skipToNextEntry()
            case .previous: try await player.skipToPreviousEntry()
            }
        }
    }

    func submit(
        _ selection: PlaybackSelection,
        rows: [LibraryEntry],
        sourceTitle: String,
        generation: LibraryGeneration,
        isCurrent: @escaping () -> Bool = { true }
    ) async {
        guard checkLibraryAccess(), !isRefreshingLibrary else { return }
        await perform(selection == .smartShuffle ? .shuffle : .play) {
            try await coordinator.submit(
                selection, rows: rows, sourceTitle: sourceTitle, generation: generation, isCurrent: isCurrent
            )
        }
    }

    func submit(_ selection: PlaybackSelection, from handle: CollectionModel.DetailHandle) async {
        guard let collections, collections.isCurrent(handle) else { return }
        await submit(selection, rows: handle.detail.playableEntries, sourceTitle: handle.detail.summary.name,
                     generation: handle.generation, isCurrent: { [weak collections] in
                         collections?.isCurrent(handle) == true
                     })
    }

    private func perform(
        _ action: PlaybackAction,
        isTransport: Bool = false,
        command: () async throws -> Void
    ) async {
        guard !isPlaybackBusy else { return }
        activePlaybackAction = action
        transportFailure = nil
        let wasAuthorized = coordinator.authorizationStatus == .authorized
        defer {
            if wasAuthorized { _ = checkLibraryAccess() }
            activePlaybackAction = nil
        }

        do {
            try await command()
        } catch {
            if isTransport, !Task.isCancelled, !(error is CancellationError) {
                transportFailure = (error.localizedDescription, action)
            }
        }
    }

    func retryPlayback() async {
        guard canRetryPlayback else { return }
        if let transportFailure {
            await performPlayback(transportFailure.action)
        } else if checkLibraryAccess() {
            await perform(.play) { try await coordinator.retrySubmission() }
        }
    }

    private func loadLibrary() async {
        guard checkLibraryAccess(), !Task.isCancelled else { return }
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
        guard checkLibraryAccess() else { return }
        guard refreshID == request, !Task.isCancelled else { return }
        switch result {
        case .success: loadError = nil
        case .failure(is CancellationError): break
        case .failure(let error): loadError = error.localizedDescription
        }
    }

    private func checkLibraryAccess() -> Bool {
        hasCheckedAccess = true
        let authorized = coordinator.checkAuthorization()
        songSearch.updateSnapshot(coordinator.snapshot)
        collections?.updateGeneration(coordinator.snapshot?.generation)
        globalSearch.updateSnapshot(coordinator.snapshot, collections: collections?.allSummaries ?? [])
        guard !authorized else { return true }
        refreshID = nil
        loadError = nil
        transportFailure = nil
        songQuery = ""
        globalQuery = ""
        songAnchor = nil
        return false
    }
}
