import Testing
@testable import MusicPlayer

struct PlaybackSelectionTests {
    @Test func secondCopyStartsAtItsOwnPosition() {
        let a = LibraryFixture.entry("a", songID: "same")
        let b = LibraryFixture.entry("b", songID: "same")
        let c = LibraryFixture.entry("c")

        #expect(PlaybackSelection.from("b").resolve([a, b, c], order: { $0 }) == [b, c])
    }

    @Test func onlyShuffleInvokesOrdering() {
        let rows = [
            LibraryFixture.entry("a", songID: "shared", artist: "Mira"),
            LibraryFixture.entry("b", songID: "shared", artist: "Mira"),
            LibraryFixture.entry("c", artist: "Ellis"),
        ]
        let original = rows
        var inputs: [[LibraryEntry]] = []
        func order(_ entries: [LibraryEntry]) -> [LibraryEntry] {
            inputs.append(entries)
            var random = SplitMix64(seed: 42)
            return ArtistSpacingShuffle.order(entries, using: &random)
        }

        #expect(PlaybackSelection.play.resolve(rows, order: order) == rows)
        #expect(PlaybackSelection.from("missing").resolve(rows, order: order).isEmpty)
        #expect(PlaybackSelection.smartShuffle.resolve([], order: order).isEmpty)
        #expect(inputs.isEmpty)
        #expect(PlaybackSelection.smartShuffle.resolve([rows[0]], order: order) == [rows[0]])
        let shuffled = PlaybackSelection.smartShuffle.resolve(rows, order: order)
        #expect(shuffled == PlaybackSelection.smartShuffle.resolve(rows, order: order))
        #expect(shuffled.map(\.id).sorted() == rows.map(\.id).sorted())
        #expect(rows == original)
        #expect(inputs == [[rows[0]], rows, rows])
    }
}
