import Testing
@testable import MusicPlayer

@MainActor
struct LibraryCoordinatorTests {
    @Test func launchReadsAuthorizationWithoutRequestingAccessOrTouchingPlayback() async throws {
        let fixture = Fixture(status: .notDetermined)

        try await fixture.coordinator.launch()

        #expect(fixture.authorization.statusReads == 1)
        #expect(fixture.authorization.requests == 0)
        #expect(fixture.library.loadCount == 0)
        #expect(fixture.player.commands.isEmpty)
    }

    @Test func authorizedLaunchLoadsTheLibraryWithoutSubmittingAQueue() async throws {
        let snapshot = LibraryFixture.snapshot([LibraryFixture.entry("first")])
        let fixture = Fixture(status: .authorized, snapshot: snapshot)

        try await fixture.coordinator.launch()

        #expect(fixture.library.loadCount == 1)
        #expect(fixture.coordinator.snapshot == snapshot)
        #expect(fixture.authorization.requests == 0)
        #expect(fixture.player.commands.isEmpty)
    }

    @Test func explicitShuffleSubmitsTheComputedOccurrencesOnce() async throws {
        let first = LibraryFixture.entry("first", songID: "shared")
        let second = LibraryFixture.entry("second")
        let third = LibraryFixture.entry("third", songID: "shared")
        let snapshot = LibraryFixture.snapshot([first, second, third])
        let fixture = Fixture(status: .authorized, snapshot: snapshot, order: { $0.reversed() })
        try await fixture.coordinator.launch()

        try await fixture.coordinator.shuffleLibrary()

        #expect(fixture.player.commands == [.submit([third, second, first], snapshot.generation)])
    }

    @Test func shuffleDoesNotSubmitAnEmptyLibrary() async throws {
        let fixture = Fixture(status: .authorized, order: { _ in
            Issue.record("An empty library should not invoke the shuffle algorithm.")
            return []
        })
        try await fixture.coordinator.launch()

        try await fixture.coordinator.shuffleLibrary()

        #expect(fixture.player.commands.isEmpty)
    }

    @Test func rejectionAndUnchangedRefreshKeepThePreviousSubmission() async throws {
        let entry = LibraryFixture.entry("first")
        let fixture = Fixture(status: .authorized, snapshot: LibraryFixture.snapshot([entry]))
        try await fixture.coordinator.launch()
        try await fixture.coordinator.shuffleLibrary()
        let submitted = try #require(fixture.coordinator.submittedPlayback)

        fixture.player.beforeCompletingSubmission = { throw LiveSystemMusicPlayer.Rejection.emptyQueue }
        await #expect(throws: LiveSystemMusicPlayer.Rejection.emptyQueue) {
            try await fixture.coordinator.shuffleLibrary()
        }
        fixture.library.snapshot = LibraryFixture.snapshot([entry])
        try await fixture.coordinator.launch()
        #expect(fixture.coordinator.submittedPlayback == submitted)

        fixture.library.snapshot = LibraryFixture.snapshot([LibraryFixture.entry("replacement")])
        try await fixture.coordinator.launch()
        #expect(fixture.coordinator.submittedPlayback == nil)
    }

    @Test func shuffleAfterAccessLossInvalidatesTheLibraryWithoutTouchingPlayback() async throws {
        let snapshot = LibraryFixture.snapshot([LibraryFixture.entry("first")])
        let fixture = Fixture(status: .authorized, snapshot: snapshot)
        try await fixture.coordinator.launch()
        fixture.authorization.currentStatus = .denied

        try await fixture.coordinator.shuffleLibrary()

        #expect(fixture.coordinator.authorizationStatus == .denied)
        #expect(fixture.coordinator.snapshot == nil)
        #expect(fixture.library.invalidationCount == 1)
        #expect(fixture.player.commands.isEmpty)
    }

    @Test func loadCompletingAfterAccessLossDoesNotRestoreTheSnapshot() async throws {
        let snapshot = LibraryFixture.snapshot([LibraryFixture.entry("first")])
        let fixture = Fixture(status: .authorized, snapshot: snapshot)
        fixture.library.beforeReturningSnapshot = {
            fixture.authorization.currentStatus = .restricted
            try await fixture.coordinator.launch()
        }

        try await fixture.coordinator.launch()

        #expect(fixture.coordinator.authorizationStatus == .restricted)
        #expect(fixture.coordinator.snapshot == nil)
        #expect(fixture.library.invalidationCount == 1)
    }

    @Test func shuffleWhileSubmittingDoesNotSubmitASecondQueue() async throws {
        let entry = LibraryFixture.entry("first")
        let snapshot = LibraryFixture.snapshot([entry])
        let fixture = Fixture(status: .authorized, snapshot: snapshot)
        try await fixture.coordinator.launch()
        fixture.player.beforeCompletingSubmission = {
            try await fixture.coordinator.shuffleLibrary()
        }

        try await fixture.coordinator.shuffleLibrary()

        #expect(fixture.player.commands == [.submit([entry], snapshot.generation)])
    }

    @Test func scopedPlaybackRejectsStaleMissingAndUnauthorizedSelections() async throws {
        let first = LibraryFixture.entry("first")
        let second = LibraryFixture.entry("second")
        let snapshot = LibraryFixture.snapshot([first, second])
        let fixture = Fixture(status: .authorized, snapshot: snapshot, order: { _ in
            Issue.record("These requests should not invoke the shuffle algorithm.")
            return []
        })
        try await fixture.coordinator.launch()

        try await fixture.coordinator.submit(.smartShuffle, rows: [second], sourceTitle: "Evening",
                                             generation: LibraryGeneration())
        try await fixture.coordinator.submit(.smartShuffle, rows: [second], sourceTitle: "Evening",
                                             generation: snapshot.generation, isCurrent: { false })
        try await fixture.coordinator.submit(.from("missing"), rows: [second], sourceTitle: "Evening",
                                             generation: snapshot.generation)
        #expect(fixture.player.commands.isEmpty)

        try await fixture.coordinator.submit(.play, rows: [second, first], sourceTitle: "Evening",
                                             generation: snapshot.generation)
        #expect(fixture.coordinator.submittedPlayback == SubmittedPlayback(
            sourceTitle: "Evening", mode: .play, entries: [second, first], startFailed: false
        ))
        fixture.authorization.currentStatus = .denied
        try await fixture.coordinator.submit(.play, rows: [first], sourceTitle: "Evening",
                                             generation: snapshot.generation)
        #expect(fixture.player.commands == [.submit([second, first], snapshot.generation)])
        #expect(fixture.coordinator.submittedPlayback == nil)
    }
}

@MainActor
private struct Fixture {
    let authorization: AuthorizationFake
    let library: LibraryFake
    let player: PlayerSpy
    let coordinator: LibraryCoordinator

    init(
        status: LibraryAuthorizationStatus,
        snapshot: LibrarySnapshot = LibraryFixture.snapshot(),
        order: @escaping ([LibraryEntry]) -> [LibraryEntry] = { $0 }
    ) {
        authorization = AuthorizationFake(status: status)
        library = LibraryFake(snapshot: snapshot)
        player = PlayerSpy()
        coordinator = LibraryCoordinator(
            authorization: authorization,
            library: library,
            player: player,
            orderEntries: order
        )
    }
}

@MainActor
private final class AuthorizationFake: LibraryAuthorizing {
    var currentStatus: LibraryAuthorizationStatus
    private(set) var statusReads = 0
    private(set) var requests = 0

    init(status: LibraryAuthorizationStatus) {
        currentStatus = status
    }

    var status: LibraryAuthorizationStatus {
        statusReads += 1
        return currentStatus
    }

    func request() async -> LibraryAuthorizationStatus {
        requests += 1
        return currentStatus
    }
}

@MainActor
private final class LibraryFake: LibraryLoading {
    var snapshot: LibrarySnapshot
    var beforeReturningSnapshot: (() async throws -> Void)?
    private(set) var loadCount = 0
    private(set) var invalidationCount = 0

    init(snapshot: LibrarySnapshot) {
        self.snapshot = snapshot
    }

    func load() async throws -> LibrarySnapshot {
        loadCount += 1
        let beforeReturningSnapshot = beforeReturningSnapshot
        self.beforeReturningSnapshot = nil
        try await beforeReturningSnapshot?()
        return snapshot
    }

    func invalidate() {
        invalidationCount += 1
    }
}

@MainActor
private final class PlayerSpy: MusicPlaying {
    enum Command: Equatable {
        case submit([LibraryEntry], LibraryGeneration)
        case play
        case pause
        case skip
        case previous
    }

    private(set) var commands: [Command] = []
    var beforeCompletingSubmission: (() async throws -> Void)?

    func submitQueue(_ entries: [LibraryEntry], generation: LibraryGeneration) async throws {
        commands.append(.submit(entries, generation))
        let beforeCompletingSubmission = beforeCompletingSubmission
        self.beforeCompletingSubmission = nil
        try await beforeCompletingSubmission?()
    }

    func playbackStates() -> AsyncStream<PlaybackState> {
        AsyncStream { $0.finish() }
    }

    func play() async throws { commands.append(.play) }
    func pause() { commands.append(.pause) }
    func skipToNextEntry() async throws { commands.append(.skip) }
    func skipToPreviousEntry() async throws { commands.append(.previous) }
}
