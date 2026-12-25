import Foundation
import Testing
@testable import MusicPlayer

@MainActor
struct LibraryScreenModelTests {
    @Test func accessLossClearsBrowsingState() async {
        let fixture = Fixture(status: .authorized, entries: [LibraryFixture.entry("first")])
        await fixture.model.refreshAuthorization()
        fixture.model.songQuery = "Day"
        fixture.model.globalQuery = "Night"
        fixture.model.songAnchor = 180
        fixture.services.status = .denied

        await fixture.model.refreshAuthorization()

        #expect(fixture.model.songQuery.isEmpty)
        #expect(fixture.model.globalQuery.isEmpty)
        #expect(fixture.model.songAnchor == nil)
    }

    @Test func undeterminedLaunchOffersConnectWithoutPromptingOrPlaying() async {
        let fixture = Fixture(status: .notDetermined)
        #expect(fixture.model.phase == .loading)

        await fixture.model.refreshAuthorization()

        #expect(fixture.model.phase == .connect)
        #expect(fixture.services.requests == 0)
        #expect(fixture.services.loads == 0)
        #expect(fixture.services.commands.isEmpty)
    }

    @Test func shufflePreservesLibraryAndPublishesSeparateOrder() async {
        let first = LibraryFixture.entry("first")
        let second = LibraryFixture.entry("second")
        let fixture = Fixture(status: .notDetermined, entries: [first, second])
        await fixture.model.refreshAuthorization()

        await fixture.model.connect()
        #expect(fixture.model.phase == .ready)
        #expect(fixture.model.entries == [first, second])
        #expect(fixture.services.requests == 1)

        let observation = Task { await fixture.model.observePlayback() }
        await fixture.model.performPlayback(.shuffle)
        fixture.services.finishPlaybackUpdates()
        await observation.value

        #expect(fixture.services.commands == [.submit([second, first], fixture.services.snapshot.generation)])
        #expect(fixture.model.entries == [first, second])
        #expect(fixture.model.submittedPlayback == SubmittedPlayback(
            sourceTitle: "Library", mode: .smartShuffle, entries: [second, first], startFailed: false
        ))
        #expect(fixture.model.playback?.songID == second.songID)
        #expect(fixture.model.playback?.status == .playing)
    }

    @Test func repeatedConnectDoesNotRequestAccessAgainWhilePromptIsOpen() async {
        let fixture = Fixture(status: .notDetermined)
        await fixture.model.refreshAuthorization()
        fixture.services.beforeRequestCompletes = {
            #expect(fixture.model.phase == .connecting)
            await fixture.model.connect()
            await fixture.model.refreshAuthorization()
        }

        await fixture.model.connect()

        #expect(fixture.services.requests == 1)
        #expect(fixture.services.loads == 1)
    }

    @Test func authorizedLaunchLoadsWithoutTouchingAnExistingSession() async {
        let fixture = Fixture(status: .authorized, entries: [LibraryFixture.entry("library-song")])
        fixture.services.emit(PlaybackState(status: .playing, songID: "outside-library", title: "Existing Track", artist: nil))
        fixture.services.finishPlaybackUpdates()

        await fixture.model.refreshAuthorization()
        await fixture.model.observePlayback()

        #expect(fixture.model.phase == .ready)
        #expect(fixture.model.playback?.songID == "outside-library")
        #expect(fixture.services.requests == 0)
        #expect(fixture.services.commands.isEmpty)
    }

    @Test func returningFromSettingsLoadsAFormerlyDeniedLibrary() async {
        let fixture = Fixture(status: .denied, entries: [LibraryFixture.entry("first")])
        await fixture.model.refreshAuthorization()
        #expect(fixture.model.phase == .denied)
        #expect(fixture.services.loads == 0)

        fixture.services.status = .authorized
        await fixture.model.refreshAuthorization()

        #expect(fixture.model.phase == .ready)
        #expect(fixture.services.loads == 1)
        #expect(fixture.services.requests == 0)
    }

    @Test func restrictionIsSeparateFromDenialAndCannotPrompt() async {
        let fixture = Fixture(status: .restricted)
        await fixture.model.refreshAuthorization()
        await fixture.model.connect()

        #expect(fixture.model.phase == .restricted)
        #expect(fixture.services.requests == 0)
        #expect(!fixture.model.canShuffle)
    }

    @Test func emptyLibraryExplainsWhyThereIsNothingToShuffle() async {
        let fixture = Fixture(status: .authorized)
        await fixture.model.refreshAuthorization()
        await fixture.model.performPlayback(.shuffle)

        #expect(fixture.model.phase == .empty)
        #expect(!fixture.model.canShuffle)
        #expect(fixture.services.commands.isEmpty)
    }

    @Test func shuffleIsBlockedWhileLoadingAndWhileSubmitting() async {
        let entry = LibraryFixture.entry("first")
        let fixture = Fixture(status: .authorized, entries: [entry])
        fixture.services.beforeLoadCompletes = {
            #expect(fixture.model.phase == .loading)
            #expect(!fixture.model.canShuffle)
            await fixture.model.performPlayback(.shuffle)
        }
        await fixture.model.refreshAuthorization()
        #expect(fixture.services.commands.isEmpty)

        fixture.services.beforeSubmissionCompletes = {
            #expect(fixture.model.isPlaybackBusy)
            #expect(!fixture.model.canShuffle)
            await fixture.model.performPlayback(.shuffle)
        }
        await fixture.model.performPlayback(.shuffle)

        #expect(fixture.services.commands == [.submit([entry], fixture.services.snapshot.generation)])
        #expect(fixture.model.canShuffle)
    }

    @Test func aLibraryLoadFailureIsVisibleAndCanBeRetried() async {
        let fixture = Fixture(status: .authorized, entries: [LibraryFixture.entry("first")])
        fixture.services.loadError = .unavailable
        await fixture.model.refreshAuthorization()

        #expect(fixture.model.phase == .failed(FeatureServices.Failure.unavailable.localizedDescription))
        #expect(!fixture.model.canShuffle)

        fixture.services.loadError = nil
        await fixture.model.refreshAuthorization()

        #expect(fixture.model.phase == .ready)
        #expect(fixture.services.loads == 2)
    }

    @Test func accessLossDuringLoadingShowsDeniedInsteadOfALoadError() async {
        let fixture = Fixture(status: .authorized, entries: [LibraryFixture.entry("first")])
        fixture.services.beforeLoadCompletes = {
            fixture.services.status = .denied
            fixture.services.loadError = .unavailable
        }

        await fixture.model.refreshAuthorization()

        #expect(fixture.model.phase == .denied)
        #expect(fixture.model.entries.isEmpty)
        #expect(!fixture.model.canShuffle)
    }

    @Test func refreshKeepsAuthorisedRowsVisible() async {
        let entry = LibraryFixture.entry("first")
        let fixture = Fixture(status: .authorized, entries: [entry])
        await fixture.model.refreshAuthorization()
        fixture.services.beforeLoadCompletes = {
            #expect(fixture.model.phase == .ready)
            #expect(fixture.model.entries == [entry])
            #expect(fixture.model.isRefreshingLibrary)
            #expect(!fixture.model.canShuffle)
            await fixture.model.performPlayback(.shuffle)
        }
        fixture.services.loadError = .unavailable

        await fixture.model.refreshAuthorization()

        #expect(fixture.model.phase == .ready)
        #expect(fixture.model.entries == [entry])
        #expect(!fixture.model.isRefreshingLibrary)
        #expect(fixture.model.refreshFailure == FeatureServices.Failure.unavailable.localizedDescription)
        #expect(fixture.services.commands.isEmpty)
        await fixture.model.performPlayback(.shuffle)
        #expect(fixture.services.commands == [.submit([entry], fixture.services.snapshot.generation)])

        fixture.services.loadError = nil
        await fixture.model.refreshAuthorization()
        #expect(fixture.model.refreshFailure == nil)
    }

    @Test func denialClearsRefreshFailureSubmissionAndPendingRetry() async {
        let fixture = Fixture(status: .authorized, entries: [LibraryFixture.entry("first")])
        await fixture.model.refreshAuthorization()
        fixture.services.submissionError = PreparedQueuePlaybackError(cause: FeatureServices.Failure.unavailable)
        await fixture.model.performPlayback(.shuffle)
        fixture.services.loadError = .unavailable
        await fixture.model.refreshAuthorization()
        #expect(fixture.model.canRetryPlayback)
        #expect(fixture.model.refreshFailure != nil)

        fixture.services.status = .denied
        await fixture.model.refreshAuthorization()
        await fixture.model.retryPlayback()

        #expect(fixture.model.phase == .denied)
        #expect(fixture.model.entries.isEmpty)
        #expect(fixture.model.submittedPlayback == nil)
        #expect(fixture.model.refreshFailure == nil)
        #expect(!fixture.model.canRetryPlayback)
        #expect(fixture.services.commands.count == 1)
    }

    @Test func lateRefreshCannotRestoreRevokedData() async {
        let entry = LibraryFixture.entry("first")
        let fixture = Fixture(status: .authorized, entries: [entry])
        await fixture.model.refreshAuthorization()
        fixture.services.emit(PlaybackState(status: .playing, songID: "external", title: "External", artist: nil))
        fixture.services.finishPlaybackUpdates()
        await fixture.model.observePlayback()
        fixture.services.submissionError = PreparedQueuePlaybackError(cause: FeatureServices.Failure.unavailable)
        await fixture.model.performPlayback(.shuffle)

        fixture.services.beforeLoadCompletes = {
            fixture.services.status = .denied
            withUnsafeCurrentTask { $0?.cancel() }
        }
        await Task { await fixture.model.refreshAuthorization() }.value

        #expect(fixture.model.phase == .denied)
        #expect(fixture.model.entries.isEmpty)
        #expect(fixture.model.submittedPlayback == nil)
        #expect(fixture.model.playbackFailure == nil)
        #expect(fixture.model.playback?.songID == "external")
        #expect(fixture.services.requests == 0)
    }

    @Test func aCancelledRefreshDoesNotPublishAnIncidentalError() async {
        let fixture = Fixture(status: .authorized, entries: [LibraryFixture.entry("first")])
        await fixture.model.refreshAuthorization()
        fixture.services.beforeLoadCompletes = {
            withUnsafeCurrentTask { $0?.cancel() }
            fixture.services.loadError = .unavailable
        }

        await Task { await fixture.model.refreshAuthorization() }.value

        #expect(fixture.model.phase == .ready)
        #expect(fixture.model.refreshFailure == nil)
    }

    @Test func preparedQueueErrorCanRetryPlayWithoutReshuffling() async {
        let entry = LibraryFixture.entry("first")
        let second = LibraryFixture.entry("second")
        let fixture = Fixture(status: .authorized, entries: [entry, second])
        fixture.services.submissionError = PreparedQueuePlaybackError(cause: FeatureServices.Failure.unavailable)
        await fixture.model.refreshAuthorization()

        await fixture.model.performPlayback(.shuffle)
        #expect(fixture.model.playbackFailure?.retryStartsPlayback == true)
        #expect(fixture.model.entries == [entry, second])
        #expect(fixture.model.submittedPlayback?.entries == [second, entry])
        #expect(fixture.model.submittedPlayback?.startFailed == true)

        await fixture.model.retryPlayback()

        #expect(fixture.services.commands == [.submit([second, entry], fixture.services.snapshot.generation), .play])
        #expect(fixture.model.submittedPlayback?.startFailed == false)
        #expect(fixture.model.playbackFailure == nil)
    }

    @Test func retryPreservesScope() async throws {
        let entry = LibraryFixture.entry("first")
        let second = LibraryFixture.entry("second")
        let third = LibraryFixture.entry("third")
        var orderCalls = 0
        let fixture = Fixture(status: .authorized, entries: [entry, second, third]) { rows in
            orderCalls += 1
            return orderCalls == 1 ? rows.reversed() : rows
        }
        fixture.services.submissionError = FeatureServices.Failure.unavailable
        await fixture.model.refreshAuthorization()
        let generation = try #require(fixture.model.libraryGeneration)
        await fixture.model.submit(.smartShuffle, rows: [second, third], sourceTitle: "Evening", generation: generation)

        #expect(fixture.model.canRetryPlayback)
        fixture.services.submissionError = nil
        await fixture.model.retryPlayback()

        let submission = FeatureServices.Command.submit([third, second], generation)
        #expect(fixture.services.commands == [submission, submission])
        #expect(orderCalls == 1)
        #expect(fixture.model.submittedPlayback?.sourceTitle == "Evening")
        #expect(fixture.model.playbackFailure == nil)
    }

    @Test func preparedRetryIsClearedByAnObservedDifferentSong() async {
        let fixture = Fixture(status: .authorized, entries: [LibraryFixture.entry("first")])
        await fixture.model.refreshAuthorization()
        fixture.services.submissionError = PreparedQueuePlaybackError(cause: FeatureServices.Failure.unavailable)
        await fixture.model.performPlayback(.shuffle)
        #expect(fixture.model.canRetryPlayback)

        fixture.services.emit(PlaybackState(status: .playing, songID: "external", title: "External", artist: nil))
        fixture.services.finishPlaybackUpdates()
        await fixture.model.observePlayback()
        await fixture.model.retryPlayback()

        #expect(fixture.model.playbackFailure == nil)
        #expect(fixture.model.submittedPlayback?.startFailed == true)
        #expect(fixture.services.commands.count == 1)
    }

    @Test func refreshWithNewGenerationClearsRetryEvenWhenRowsAreUnchanged() async {
        let entry = LibraryFixture.entry("first")
        let fixture = Fixture(status: .authorized, entries: [entry])
        await fixture.model.refreshAuthorization()
        fixture.services.submissionError = FeatureServices.Failure.unavailable
        await fixture.model.performPlayback(.shuffle)
        #expect(fixture.model.canRetryPlayback)

        fixture.services.snapshot = LibraryFixture.snapshot([entry])
        await fixture.model.refreshAuthorization()
        await fixture.model.retryPlayback()

        #expect(fixture.model.playbackFailure == nil)
        #expect(fixture.services.commands.count == 1)
    }

    @Test func previousReachesThePlayerOnceAndReportsFailure() async {
        let fixture = Fixture(status: .authorized, entries: [LibraryFixture.entry("first")])
        await fixture.model.refreshAuthorization()

        await fixture.model.performPlayback(.previous)
        #expect(fixture.services.commands == [.previous])
        #expect(fixture.model.playbackFailure == nil)

        fixture.services.transportError = .unavailable
        await fixture.model.performPlayback(.previous)
        #expect(fixture.model.playbackFailure?.retryStartsPlayback == false)
        #expect(fixture.model.canRetryPlayback)
    }

    @Test func currentPositionFollowsTheObservedSong() async {
        let entries = ["first", "second", "third"].map { LibraryFixture.entry($0) }
        let fixture = Fixture(status: .authorized, entries: entries)
        await fixture.model.refreshAuthorization()
        #expect(fixture.model.submittedPosition == .unknown)
        await fixture.model.performPlayback(.shuffle)

        fixture.services.emit(PlaybackState(status: .playing, songID: "second", title: "Second", artist: nil))
        fixture.services.finishPlaybackUpdates()
        await fixture.model.observePlayback()

        #expect(fixture.model.submittedPosition == .current(index: 1))
    }

    @Test func aNewTransportCommandClearsSubmissionRetry() async {
        let fixture = Fixture(status: .authorized, entries: [LibraryFixture.entry("first")])
        await fixture.model.refreshAuthorization()
        fixture.services.submissionError = FeatureServices.Failure.unavailable
        await fixture.model.performPlayback(.shuffle)
        #expect(fixture.model.canRetryPlayback)

        await fixture.model.performPlayback(.pause)
        await fixture.model.retryPlayback()

        #expect(fixture.model.playbackFailure == nil)
        #expect(fixture.services.commands.count == 2)
        #expect(fixture.services.commands.last == .pause)
    }
}

@MainActor
private struct Fixture {
    let model: LibraryScreenModel
    let services: FeatureServices

    init(
        status: LibraryAuthorizationStatus,
        entries: [LibraryEntry] = [],
        order: @escaping ([LibraryEntry]) -> [LibraryEntry] = { $0.reversed() }
    ) {
        services = FeatureServices(status: status, snapshot: LibraryFixture.snapshot(entries))
        model = LibraryScreenModel(authorization: services, library: services, player: services, orderEntries: order)
    }
}

@MainActor
private final class FeatureServices: LibraryAuthorizing, LibraryLoading, MusicPlaying {
    enum Command: Equatable {
        case submit([LibraryEntry], LibraryGeneration)
        case play
        case pause
        case skip
        case previous
    }

    enum Failure: Error {
        case unavailable
    }

    var status: LibraryAuthorizationStatus
    var snapshot: LibrarySnapshot
    var loadError: Failure?
    var submissionError: (any Error)?
    var transportError: Failure?
    var beforeRequestCompletes: (() async -> Void)?
    var beforeLoadCompletes: (() async -> Void)?
    var beforeSubmissionCompletes: (() async -> Void)?
    private(set) var requests = 0
    private(set) var loads = 0
    private(set) var commands: [Command] = []
    private let updates = AsyncStream.makeStream(of: PlaybackState.self)

    init(status: LibraryAuthorizationStatus, snapshot: LibrarySnapshot) {
        self.status = status
        self.snapshot = snapshot
    }

    func request() async -> LibraryAuthorizationStatus {
        requests += 1
        let beforeRequestCompletes = beforeRequestCompletes
        self.beforeRequestCompletes = nil
        await beforeRequestCompletes?()
        status = .authorized
        return status
    }

    func load() async throws -> LibrarySnapshot {
        loads += 1
        let beforeLoadCompletes = beforeLoadCompletes
        self.beforeLoadCompletes = nil
        await beforeLoadCompletes?()
        if let loadError { throw loadError }
        return snapshot
    }

    func invalidate() {}

    func submitQueue(_ entries: [LibraryEntry], generation: LibraryGeneration) async throws {
        commands.append(.submit(entries, generation))
        let beforeSubmissionCompletes = beforeSubmissionCompletes
        self.beforeSubmissionCompletes = nil
        await beforeSubmissionCompletes?()
        if let submissionError { throw submissionError }
        let first = entries.first
        emit(PlaybackState(status: .playing, songID: first?.songID, title: first?.title, artist: first?.artist))
    }

    func playbackStates() -> AsyncStream<PlaybackState> { updates.stream }
    func play() async throws { commands.append(.play) }
    func pause() { commands.append(.pause) }
    func skipToNextEntry() async throws { commands.append(.skip) }
    func skipToPreviousEntry() async throws {
        commands.append(.previous)
        if let transportError { throw transportError }
    }
    func emit(_ state: PlaybackState) { updates.continuation.yield(state) }
    func finishPlaybackUpdates() { updates.continuation.finish() }
}
