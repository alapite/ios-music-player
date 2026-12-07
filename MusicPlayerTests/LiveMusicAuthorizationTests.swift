import MusicKit
import Testing
@testable import MusicPlayer

@MainActor
struct LiveMusicAuthorizationTests {
    private let mappings: [(MusicAuthorization.Status, LibraryAuthorizationStatus)] = [
        (.notDetermined, .notDetermined),
        (.authorized, .authorized),
        (.denied, .denied),
        (.restricted, .restricted),
    ]

    @Test func statusMapsEachMusicKitStateWithoutPrompting() {
        for (systemStatus, domainStatus) in mappings {
            let authorization = LiveMusicAuthorization(
                readStatus: { systemStatus },
                requestStatus: {
                    Issue.record("Reading authorization must not request access.")
                    return .notDetermined
                }
            )

            #expect(authorization.status == domainStatus, "MusicKit status: \(systemStatus)")
        }
    }

    @Test func explicitRequestReturnsTheMappedPromptResult() async {
        for (systemStatus, domainStatus) in mappings {
            var requests = 0
            let authorization = LiveMusicAuthorization(
                readStatus: { .notDetermined },
                requestStatus: {
                    requests += 1
                    return systemStatus
                }
            )

            #expect(await authorization.request() == domainStatus, "MusicKit status: \(systemStatus)")
            #expect(requests == 1)
        }
    }
}
