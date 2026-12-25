import Testing
@testable import MusicPlayer

struct SubmittedPlaybackTests {
    private let submission = SubmittedPlayback(
        sourceTitle: "Evening", mode: .smartShuffle,
        entries: [
            LibraryFixture.entry("copy-1", songID: "repeated"),
            LibraryFixture.entry("only"),
            LibraryFixture.entry("copy-2", songID: "repeated"),
        ],
        startFailed: false
    )

    @Test func aSongSubmittedOnceHasAKnownPosition() {
        #expect(submission.position(of: "only") == .current(index: 1))
    }

    @Test func aRepeatedSongIsNeverMatchedToOneOccurrence() {
        #expect(submission.position(of: "repeated") == .repeated)
    }

    @Test func aSongFromAnotherSessionIsOutsideTheOrder() {
        #expect(submission.position(of: "external") == .notInOrder)
    }

    @Test func missingPlaybackInformationLeavesThePositionUnknown() {
        #expect(submission.position(of: nil) == .unknown)
    }
}
