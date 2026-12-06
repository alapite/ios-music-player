import Foundation
import Testing

struct AppConfigurationTests {
    @Test func appProvidesAMusicLibraryUsageDescription() throws {
        let description = try #require(
            Bundle.main.object(forInfoDictionaryKey: "NSAppleMusicUsageDescription") as? String
        )
        #expect(!description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
