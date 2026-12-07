import Testing
@testable import MusicPlayer

struct ArtistSpacingShuffleTests {
    @Test func emptyLibraryReturnsNoEntries() {
        var generator = SplitMix64(seed: 0)

        #expect(ArtistSpacingShuffle.order([], using: &generator).isEmpty)
    }

    @Test func singleEntryIsReturnedUnchanged() {
        var generator = SplitMix64(seed: 0)
        let entry = LibraryFixture.entry("only-song", title: "Only Song", artist: "Artist")

        #expect(ArtistSpacingShuffle.order([entry], using: &generator) == [entry])
    }

    @Test func balancedArtistsNeverPlayBackToBack() {
        let entries = library(artistCounts: [2, 2])

        #expect(adjacentArtistMatches(in: shuffled(entries)) == 0)
    }

    @Test func dominantArtistHasOnlyOneUnavoidableRepeat() {
        let entries = library(artistCounts: [3, 1])

        #expect(adjacentArtistMatches(in: shuffled(entries)) == 1)
    }

    @Test func caseAndWhitespaceVariantsBelongToTheSameArtist() {
        let entries = [
            LibraryFixture.entry("first", artist: "Straße"),
            LibraryFixture.entry("second", artist: "  STRASSE\n"),
            LibraryFixture.entry("third", artist: "B"),
            LibraryFixture.entry("fourth", artist: "\tb "),
        ]
        let firstArtistIDs: Set = ["first", "second"]

        for seed in UInt64(0)..<16 {
            let comesFromFirstArtist = shuffled(entries, seed: seed).map { firstArtistIDs.contains($0.id) }
            #expect(zip(comesFromFirstArtist, comesFromFirstArtist.dropFirst()).allSatisfy { $0 != $1 })
        }
    }

    @Test func eachMissingOrBlankArtistBehavesLikeItsOwnGroup() {
        let artists = [nil, " \n\t", nil, "", "Known", "Known"]
        let entries = artists.enumerated().map { index, artist in
            LibraryFixture.entry("entry-\(index)", artist: artist)
        }
        let distinctArtistNames = ["One", "Two", "Three", "Four", "Known", "Known"]
        let equivalentEntries = zip(entries, distinctArtistNames).map { entry, artist in
            LibraryFixture.entry(entry.id, artist: artist)
        }

        for seed in UInt64(0)..<16 {
            let result = shuffled(entries, seed: seed)
            let equivalentResult = shuffled(equivalentEntries, seed: seed)
            #expect(result.map(\.id) == equivalentResult.map(\.id))
            #expect(adjacentArtistMatches(in: equivalentResult) == 0)
        }
    }

    @Test func preservesEveryOccurrenceEvenWhenSourceSongIDsRepeat() {
        let entries = [
            LibraryFixture.entry("first-copy", songID: "same-song", title: "Same Song", artist: "A"),
            LibraryFixture.entry("other", songID: "other-song", title: "Other Song", artist: "B"),
            LibraryFixture.entry("second-copy", songID: "same-song", title: "Same Song", artist: "A"),
        ]

        let result = shuffled(entries)

        #expect(result.sorted { $0.id < $1.id } == entries.sorted { $0.id < $1.id })
    }

    @Test func identicalEntriesAndSeedReproduceTheOrder() {
        let entries = library(artistCounts: [3, 5, 2, 1])
        let expected = shuffled(entries, seed: 23)

        for _ in 0..<16 {
            #expect(shuffled(entries, seed: 23) == expected)
        }
    }

    @Test func differentSeedsCanChangeTheOrderWithinOneArtist() {
        let entries = library(artistCounts: [4])
        let orders = Set((UInt64(0)..<16).map { shuffled(entries, seed: $0).map(\.id) })

        #expect(orders.count > 1)
    }

    @Test func smallLibrariesReachTheMinimumAdjacentArtistMatches() {
        for firstCount in 0...5 {
            for secondCount in 0...5 {
                for thirdCount in 0...5 {
                    let counts = [firstCount, secondCount, thirdCount]
                    let entries = library(artistCounts: counts)
                    let minimumMatches = max(0, 2 * (counts.max() ?? 0) - entries.count - 1)

                    for seed in UInt64(0)..<4 {
                        let matches = adjacentArtistMatches(in: shuffled(entries, seed: seed))
                        #expect(matches == minimumMatches, "Counts \(counts), seed \(seed)")
                    }
                }
            }
        }
    }

    @Test func firstDrawWeightsEligibleArtistsByTheirRemainingSongs() {
        let entries = library(artistCounts: [3, 2, 1])
        let drawsFromLargestArtist = (UInt64(0)..<512).count { seed in
            shuffled(entries, seed: seed).first?.artist == "Artist 0"
        }

        // With half the songs, the largest group is eligible but does not get forced.
        #expect((220...292).contains(drawsFromLargestArtist))
    }

    @Test func largeArtistStillAppearsInTheFinalFifth() {
        let entries = library(artistCounts: [200] + Array(repeating: 1, count: 300))
        let runsWithArtistNearTheEnd = (UInt64(0)..<32).count { seed in
            shuffled(entries, seed: seed).suffix(entries.count / 5).contains { $0.artist == "Artist 0" }
        }

        #expect(runsWithArtistNearTheEnd >= 28)
    }

    private func shuffled(_ entries: [LibraryEntry], seed: UInt64 = 0) -> [LibraryEntry] {
        var generator = SplitMix64(seed: seed)
        return ArtistSpacingShuffle.order(entries, using: &generator)
    }

    private func library(artistCounts: [Int]) -> [LibraryEntry] {
        artistCounts.enumerated().flatMap { artistIndex, count in
            (0..<count).map { songIndex in
                LibraryFixture.entry("\(artistIndex)-\(songIndex)", artist: "Artist \(artistIndex)")
            }
        }
    }

    private func adjacentArtistMatches(in entries: [LibraryEntry]) -> Int {
        zip(entries, entries.dropFirst()).count { first, second in
            first.artist == second.artist
        }
    }
}
