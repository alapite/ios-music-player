import Foundation
import Observation

@MainActor
@Observable
final class LibraryCoordinator {
    private(set) var authorizationStatus: LibraryAuthorizationStatus = .notDetermined
    private(set) var snapshot: LibrarySnapshot?
    private(set) var isSubmittingQueue = false

    var isLoadingLibrary: Bool { loadID != nil }

    private let player: any MusicPlaying
    private let authorization: any LibraryAuthorizing
    private let library: any LibraryLoading
    private let orderEntries: ([LibraryEntry]) -> [LibraryEntry]
    private var loadID: UUID?

    init(
        authorization: any LibraryAuthorizing,
        library: any LibraryLoading,
        player: any MusicPlaying,
        orderEntries: @escaping ([LibraryEntry]) -> [LibraryEntry]
    ) {
        self.authorization = authorization
        self.library = library
        self.player = player
        self.orderEntries = orderEntries
    }

    func launch() async throws {
        guard checkAuthorization() else { return }
        try Task.checkCancellation()
        let request = UUID()
        loadID = request
        defer {
            if loadID == request {
                loadID = nil
            }
        }

        let loaded: LibrarySnapshot
        do {
            loaded = try await library.load()
        } catch {
            guard loadID == request, checkAuthorization() else { return }
            throw error
        }
        guard loadID == request, checkAuthorization() else { return }
        try Task.checkCancellation()
        snapshot = loaded
    }

    func shuffleLibrary() async throws {
        guard checkAuthorization(), !isLoadingLibrary, !isSubmittingQueue,
              let snapshot, !snapshot.entries.isEmpty else { return }

        isSubmittingQueue = true
        defer { isSubmittingQueue = false }
        try await player.submitQueue(orderEntries(snapshot.entries), generation: snapshot.generation)
    }

    private func checkAuthorization() -> Bool {
        authorizationStatus = authorization.status
        guard authorizationStatus == .authorized else {
            library.invalidate()
            loadID = nil
            snapshot = nil
            return false
        }
        return true
    }
}
