enum LibraryAuthorizationStatus: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

@MainActor
protocol LibraryAuthorizing {
    var status: LibraryAuthorizationStatus { get }
    func request() async -> LibraryAuthorizationStatus
}
