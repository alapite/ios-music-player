import Testing
@testable import MusicPlayer

@MainActor
struct LiveSongStoreTests {
    @Test func mergeRejectsAStaleGenerationBeforeAddingSongs() throws {
        let store = LiveSongStore()
        let stale = store.publish([])
        let current = store.publish([])
        let song = try MusicKitFixture.song("exclusive", playable: true)

        #expect(throws: LiveSongStore.ResolutionError.staleGeneration) {
            try store.merge([song], generation: stale)
        }
        #expect(throws: LiveSongStore.ResolutionError.missingSong("exclusive")) {
            try store.resolve(generation: current, songIDs: ["exclusive"])
        }
    }
    @Test func resolvesEverySongInRequestOrderIncludingDuplicates() throws {
        let store = LiveSongStore()
        let first = try MusicKitFixture.song("first")
        let second = try MusicKitFixture.song("second")
        let generation = store.publish([first, second])

        let resolved = try store.resolve(generation: generation, songIDs: ["second", "first", "second"])

        #expect(resolved == [second, first, second])
    }

    @Test func missingSongFailsTheEntireResolution() throws {
        let store = LiveSongStore()
        let generation = store.publish([try MusicKitFixture.song("first")])

        #expect(throws: LiveSongStore.ResolutionError.missingSong("missing")) {
            try store.resolve(generation: generation, songIDs: ["first", "missing"])
        }
    }

    @Test func refreshReplacesTheMappingAndRejectsThePreviousGeneration() throws {
        let store = LiveSongStore()
        let original = try MusicKitFixture.song("shared", title: "Original")
        let previousOnly = try MusicKitFixture.song("previous-only")
        let updated = try MusicKitFixture.song("shared", title: "Updated")
        let previous = store.publish([original, previousOnly])
        let active = store.publish([updated])

        #expect(previous != active)
        #expect(throws: LiveSongStore.ResolutionError.staleGeneration) {
            try store.resolve(generation: previous, songIDs: ["shared"])
        }
        #expect(throws: LiveSongStore.ResolutionError.missingSong("previous-only")) {
            try store.resolve(generation: active, songIDs: ["previous-only"])
        }
        let resolved = try store.resolve(generation: active, songIDs: ["shared"])
        #expect(resolved.map(\.title) == ["Updated"])
    }

    @Test func invalidationRejectsEvenAnEmptyResolutionForTheClearedGeneration() throws {
        let store = LiveSongStore()
        let generation = store.publish([try MusicKitFixture.song("first")])

        store.invalidate()

        #expect(throws: LiveSongStore.ResolutionError.staleGeneration) {
            try store.resolve(generation: generation, songIDs: [])
        }
    }
}
