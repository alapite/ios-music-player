# Stage 6 verification

**Status:** Simulator validation passed. Release acceptance is blocked on physical-device testing.

## Stage A results

December 25, 2026 · Xcode 27.3 (`27C47`) · iPhone 17 Pro Simulator, iOS 26.4 (`23E244`).

| Check | Baseline: clean checkout of `f22333d` | After stage A: working tree, before it was committed |
| --- | --- | --- |
| Simulator Debug build | Passed · `A1-Build.log` | Passed · `Final-Build.log` |
| Swift Testing suite | 100 passed, 0 failed, 0 skipped · `A1-Test.xcresult` | 122 passed, 0 failed, 0 skipped · `Final-Unit.xcresult` |
| XCTest UI suite | 9 passed, 0 failed, 0 skipped · `A1-Test.xcresult` | 18 passed, 0 failed, 0 skipped · `Final-UI-0`, `-1` and `-2.xcresult` |
| Simulator Release build | Passed · `A1-ReleaseSim.log` | Passed · `Final-ReleaseSim.log` |
| Unsigned iPhone Release build | Passed, minimum iOS 26.0 · `A1-ReleaseDevice.log` | Passed · `Final-ReleaseDevice.log` |
| Demo, tracing and diagnostics strings in Release executables | None | None |

The purpose-string test, `appProvidesAMusicLibraryUsageDescription`, ran in both. The final suites ran at the same time on four iOS 26.4 simulators: iPhone 17 Pro, 17 Pro Max, 17 and Air. Bundles and logs are in the git-ignored `.build/stage-a-results/`. `A4-Red.log`, `A4-RedUI.xcresult` and `A5-Red.log` record the failing tests written before the implementation.

See also the [shuffle quality](SHUFFLE_QUALITY_REPORT.md) and [performance](PERFORMANCE_REPORT.md) reports, and the [ready](docs/screenshots/ready.png), [playing](docs/screenshots/playing.png), [queue](docs/screenshots/queue.png) and [dark, largest text](docs/screenshots/dark-largest-text.png) screenshots.

**Still to check on an iPhone:** everything under [Physical iPhone](#physical-iphone), VoiceOver by hand, and whether artwork from the real library appears. Artwork loads from the URLs MusicKit supplies, and the demo library has none.

## Earlier clean checkout results

December 7, 2026 · Xcode 27.2 (`27B52`) · iPhone 17 Pro Simulator, iOS 26.4 (`23E244`). The clean checkout was at `c71ce75`, which includes assignments 1–5 and the Debug queue trace.

| Check | Result | Evidence |
| --- | --- | --- |
| Simulator Debug build | Passed | `Build.xcresult` |
| Full Swift Testing suite | 69 passed, 0 failed, 0 skipped | `Stage6.xcresult` |
| Simulator Release build | Passed; executable excludes queue tracing and demo flags | `ReleaseSimulator.log` |
| Unsigned iPhone Release build | Passed; minimum iOS version is 26.0 | `ReleaseDevice.log` |
| Signed iPhone Debug build | Blocked; Xcode requires a development team | `SigningAttempt.log` |

The full result bundle contains `appProvidesAMusicLibraryUsageDescription`, the nine suites (`AppConfigurationTests`, `ArtistSpacingShuffleTests`, `LibraryCoordinatorTests`, `LibraryScreenModelTests`, `LiveLibraryLoaderTests`, `LiveMusicAuthorizationTests`, `LiveSongStoreTests`, `LiveSystemMusicPlayerTests`, and `MusicPlayerServicesTests`), and the standalone SplitMix64 test.

`TraceRed.xcresult` records the failing file-creation, trace-preservation, and opt-in tests before implementation. `TraceGreen.xcresult` records them passing, including the check that a trace write failure does not block playback. The synthetic 10,000-entry library load and full ordered submission to a recording player both passed. Those tests establish what the app hands off, not what the native queue actually plays or how long it takes on a device.

The bundles and logs are local in the run directory `MusicPlayer-stage6-results.WjKwVW`.

## Physical iPhone

Xcode detected a paired iPhone 17 running iOS 27.2.1 (`24B156`) with Developer Mode disabled. The Mac had no valid code-signing identity, and `Local.xcconfig` was absent. The signed build stopped before installation. Enable Developer Mode on the iPhone and configure a development signing identity, team, provisioning, and a registered MusicKit-enabled App ID using the [local signing settings](README.md#testing-musickit-on-iphone).

| Acceptance check | Status |
| --- | --- |
| Connect Music prompts only on tap, loads the live library, and reflects revoked and restored access after returning from Settings | Not run |
| Opening MusicPlayer while Music is already playing preserves the session | Not run |
| With native shuffle initially on and repeat off, the first ten tracks (or the entire shorter queue) follow the submitted Debug trace | Not run |
| Lock-screen pause and skip update Now Playing on return; repeat after backgrounding | Not run |
| Compare the system player’s song ID with the library ID for the same track | Not run |
| Record actual library size, initial load time, five tap-to-playing times, submitted queue count, and playback errors | Not run; no physical library size or timing measured |

Use a signed Debug build with demo mode off and [queue tracing enabled](README.md#capture-the-submitted-shuffle-order). Export the trace before submitting another queue. For timing, measure library load separately from the tap to the first track from the new queue showing **Playing**. Use the largest available library, aim for 10,000 tracks, and record any shortfall. If the median tap-to-playing time exceeds five seconds, measure shuffle, song resolution, queue assignment, and playback startup separately before changing the whole-library behavior.
