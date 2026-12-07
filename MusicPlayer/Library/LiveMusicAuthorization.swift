import MusicKit

@MainActor
struct LiveMusicAuthorization: LibraryAuthorizing {
    private let readStatus: @MainActor () -> MusicAuthorization.Status
    private let requestStatus: @MainActor () async -> MusicAuthorization.Status

    init(
        readStatus: @escaping @MainActor () -> MusicAuthorization.Status = { MusicAuthorization.currentStatus },
        requestStatus: @escaping @MainActor () async -> MusicAuthorization.Status = { await MusicAuthorization.request() }
    ) {
        self.readStatus = readStatus
        self.requestStatus = requestStatus
    }

    var status: LibraryAuthorizationStatus { Self.map(readStatus()) }

    func request() async -> LibraryAuthorizationStatus {
        Self.map(await requestStatus())
    }

    private static func map(_ status: MusicAuthorization.Status) -> LibraryAuthorizationStatus {
        switch status {
        case .notDetermined: .notDetermined
        case .authorized: .authorized
        case .denied: .denied
        case .restricted: .restricted
        @unknown default: .restricted
        }
    }
}
