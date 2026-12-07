# MusicPlayer implementation plan

## First playable release

On an iPhone, a listener can grant music-library access, see their songs, tap Shuffle Library, and hear the resulting order through the Music app. They can pause, resume, and skip tracks from either app. Opening MusicPlayer while something is playing must preserve the current session.

**Working product assumptions.** Use the listener’s whole local music library as the first source. Use artist spacing as the first custom shuffle rule. These are proposed defaults because the source and shuffle policy are still open. If either changes, revise the corresponding assignment and fixtures. Playlists, catalog search, shuffle settings, and listening history can follow the first playable release.

## Execution contract

Start from the existing shared Xcode scheme, Swift 6 app target, iOS 26 deployment target, and hosted Swift Testing target. Read AGENTS.md and README.md. For each behavior, write a focused Swift test, run it and record the intended failure, implement the minimum change, then rerun and refactor. Use deterministic fakes for randomness, authorization, library pages, and playback. Run the full suite before handing off.

Use one branch per assignment. Assignment 1 owns shared contracts. Each subsequent owner edits their named directory and corresponding tests in MusicPlayerTests/. Branch assignments 2–5 from the verified Assignment 1 commit. The integrator owns project settings and updates the README layout as directories land. Each handoff includes commit ID, changed behavior, red and green test names, result bundle location, and outstanding device checks.

## 1. Establish the vertical slice and shared interfaces

**Owner:** integration agent. **Dependencies:** existing scaffold. Own MusicPlayer/App/ and MusicPlayer/Domain/.

Convert MusicPlayer/ and MusicPlayerTests/ to Xcode synchronized folders, each belonging only to its corresponding target. Remove superseded explicit build entries. From a clean build, verify the existing test and a newly added test are discovered without further project edits. Add a project-level xcconfig that optionally includes a git-ignored Local.xcconfig. Reference its team and app identifier settings from the targets, retaining simulator defaults. Document the local overrides and verify their effective values with xcodebuild -showBuildSettings.

Define a library entry with an occurrence ID, source song ID, title, and optional artist. Preserve occurrence IDs through shuffle and queue submission, including when two entries reference the same song. Define narrow interfaces for authorization status/request, loading playable entries, and a player that accepts ordered entries, reports available current-song ID, display metadata, and playback status, and supports play/pause/skip. Keep MusicKit types inside the live adapters. Use main-actor isolation for the coordinator and live adapter handoff. Publish a Domain LibrarySnapshot with a generation token and entries. Assignment 1 owns MusicPlayer/Integration/LiveSongStore.swift, a main-actor store shared by both live adapters. Its publish operation atomically replaces the active generation and song-ID-to-MusicKit.Song mapping. Its resolve operation accepts a generation and ordered song IDs and returns every Song in that order, including duplicates, or fails as a unit. Resolve and assign the queue without suspension between generation validation and submission. A successful refresh replaces the generation. Access loss clears it immediately. Test stale generation rejection and invalidation.

Drive the first coordinator test with fakes. A launch reads status without prompting or changing the player. Already-authorized launch loads the library automatically. An explicit shuffle with an authorized, nonempty library passes the computed order to the player once. Expose the coordinator through the app entry point. Publish the compiled contracts and fixture builders and a test-only seeded Swift generator (e.g., SplitMix64) for downstream owners.

## 2. Implement deterministic artist spacing

**Owner:** shuffle agent. **Depends on:** 1. Own MusicPlayer/Shuffle/.

Implement a pure Swift function accepting entries and an injected random number generator. Group known artists by trimmed, case-insensitive display name. Treat each missing or blank artist as its own group. At each draw, if one group holds more songs than all others combined, draw from it whenever it differs from the previous group. Otherwise sample eligible groups weighted by their remaining song counts, excluding the previous group whenever alternatives exist. Repeat the previous group only when it is the sole option. Shuffle songs within each group. Use stable input-derived group ordering so a seed reproduces results across process launches on the same toolchain. Supply system randomness at the app boundary.

Start with empty and singleton tests. Add balanced artists (A,A,B,B), a dominant artist (A,A,A,B), unknown names, normalized names, and repeated song IDs. Assert occurrence preservation, repeatable output with identical inputs and seed, zero adjacent matches for the balanced fixture, and one unavoidable match for the dominant fixture. For small count combinations, assert the minimum adjacent matches equals max(0, 2 × largest count − total count − 1). For 200 songs by A and 300 singleton artists, run 32 fixed seeds and require A to appear in the final fifth in at least 28 runs. This regression catches the original front-loading rule. Test properties and reproducibility without pinning an exact standard-library permutation.

## 3. Implement permission and library loading

**Owner:** library agent. **Depends on:** 1. Own MusicPlayer/Library/.

Wrap MusicAuthorization and MusicLibraryRequest<Song>. Request access from an explicit Connect Music action. Map undetermined, authorized, denied, and restricted states separately. Load all pages, retain the playable Song values for queue resolution, and expose only playable entries to the coordinator. Identify tracks by ID even when titles match. Stage pages privately and publish through the Assignment 1 store only after the full load succeeds. Return the matching generation in the snapshot. Discard stale results after cancellation, a newer refresh, or authorization loss.

Test each permission state, two pages, empty and unplayable libraries, duplicate titles, a failure on page two, and retry. Verify that a partial load cannot start a partial shuffle. Confirm the adapter compiles against the deployment target.

## 4. Integrate the system player

**Owner:** playback agent. **Depends on:** 1 for implementation, 3 for live song resolution. Own MusicPlayer/Playback/.

Use SystemMusicPlayer.shared. On Shuffle Library, resolve the complete ordered list, set native shuffle to off for this explicit action, assign the ordered queue, and start playback. Resolve before mutating player state. If play fails after assignment, report the failure and let the listener retry the prepared queue. Leave native shuffle off after submission so the custom order survives backgrounding. Respect later user changes in Music. Delegate transport controls directly. Observe current item and playback state, including external changes and foreground re-entry. Expose only state available from the system player. [SystemMusicPlayer](https://developer.apple.com/documentation/musickit/systemmusicplayer) · [Ordered queue initializer](https://developer.apple.com/documentation/musickit/musicplayer/queue/init%28for%3Astartingat%3A%29)

Use a recording fake to verify submitted order, duplicate song IDs at submission, shuffle-mode handling, missing-song failure before queue replacement, failed play and retry, and external pause/skip updates. Verify initial observation sends zero playback commands. Report the observed current song even if it comes from outside the submitted snapshot. Never infer which duplicate occurrence is playing. Serialize queue changes so rapid taps cannot interleave two requests.

## 5. Finish the listener flow

**Owner:** UI agent. **Depends on:** 1 for fake-backed work, 2–4 for live integration. Own MusicPlayer/Features/. Coordinate changes to the app entry point with the integration agent.

Build a SwiftUI library screen with Connect Music, loading, empty, access-denied, restricted, error/retry, and ready states. Show title and artist, Shuffle Library, current track, and applicable transport controls. Offer Settings for denied access. Load automatically on authorized launch. Refresh authorization on foreground entry. Disable shuffle during loading or queue submission. Keep VoiceOver labels and Dynamic Type support on the native controls.

Drive state transitions with Swift Testing. Exercise connect → library → shuffle → playing, repeated taps, denied → Settings → authorized, empty library, and recoverable playback failure. Coordinate live wiring with the integrator. Provide a DEBUG-only -demoLibrary launch argument that injects in-memory adapters from the app target and bypasses live authorization and playback. Capture ready and playing screenshots using that argument. Verify ordinary launch selects live adapters and a Release build excludes the demo path.

## 6. Integrate and verify

**Owner:** integration agent. **Depends on:** 2–5. Merge in dependency order. Run the documented Xcode build and full test suite from a clean checkout. Confirm the original purpose-string test and each new suite appear in the result bundle. Record the simulator runtime, test count, and failures. Use a fresh result path for each run.

```sh
result_dir=$(mktemp -d) || exit 1
xcodebuild -project MusicPlayer.xcodeproj -scheme MusicPlayer \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.4' \
  -resultBundlePath "$result_dir/MusicPlayer.xcresult" test
```

For device acceptance, use a registered bundle ID, signing team, MusicKit-enabled App ID, and an iPhone with playable library songs. Start a song in Music, open MusicPlayer, and verify uninterrupted playback. Start a custom shuffle with native shuffle initially on. Provide an opt-in DEBUG-only local trace of submitted song IDs and titles. With repeat off, compare the first ten observed songs (or the entire shorter queue) against the trace. Exercise this flow with demo mode disabled. Pause and skip from the lock screen, return to MusicPlayer, and check the displayed state. Repeat after backgrounding. Record iPhone model, OS, and observed results. [Apple’s MusicKit setup instructions](https://developer.apple.com/help/account/services/musickit/)

**Large-library acceptance.** Assignment 3 supplies a synthetic paginated 10,000-entry fixture; Assignment 4 verifies complete ordered submission at that size with a recording player. On device, record actual library size and measure initial load separately from Shuffle Library tap to observed playing state. Use the largest available library, aiming for 10,000 tracks. Record five runs, queue completeness at submission, and any playback errors. Use five seconds median tap-to-playing as a provisional investigation threshold. If exceeded, time shuffle, resolution, queue assignment, and playback startup separately. Optimize the measured bottleneck and repeat. Escalate a reproducible platform limit with measurements before changing whole-library semantics through truncation or chunking. Report any shortfall in device scale coverage.

The release passes when the automated suite is green and the device flow succeeds. If signing credentials or hardware are unavailable, finish the simulator work and report the exact outstanding device checks. Keep credentials outside the repository.
