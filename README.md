# MusicPlayer

MusicPlayer is a native SwiftUI app for iPhone. It shuffles the playable songs in your library with artist spacing and uses MusicKit’s `SystemMusicPlayer` for playback.

## Build and run

The deployment target is iOS 26.0. The project was set up with Xcode 27.2 and uses Swift 6 language mode.

1. Open `MusicPlayer.xcodeproj` in Xcode.
2. Select the shared `MusicPlayer` scheme and an iPhone simulator running iOS 26 or later.
3. Press Command-R to build and run, or Command-U to run the Swift Testing and XCTest UI suites.

From the repository root, build and test on an installed iPhone 17 Pro simulator running iOS 26.4. Substitute the name and OS of an installed iPhone simulator if needed.

```sh
xcodebuild -project MusicPlayer.xcodeproj -scheme MusicPlayer \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.4' build

xcodebuild -project MusicPlayer.xcodeproj -scheme MusicPlayer \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.4' test
```

## Project layout

- `MusicPlayer/App/` contains the SwiftUI entry point and the main-actor `LibraryCoordinator`.
- `MusicPlayer/Domain/` contains library, authorization, and playback contracts that do not depend on MusicKit.
- `MusicPlayer/Features/Library/` contains the listener screen, Now Playing controls, and their presentation state.
- `MusicPlayer/Features/Queue/` contains the submitted order and the current song’s position in it.
- `MusicPlayer/Integration/` contains `LiveSongStore`, the shared MusicKit song store.
- `MusicPlayer/Library/` contains the live MusicKit authorization adapter and paginated library loader.
- `MusicPlayer/Playback/` contains the ordered queue adapter and system playback observation.
- `MusicPlayer/Shuffle/` contains the artist-spacing shuffle. The app supplies system randomness, and tests inject a seeded generator.
- `MusicPlayerTests/` contains the app-hosted Swift Testing suite. `MusicPlayerTests/Fixtures/` contains fixture builders and the seeded `SplitMix64` generator.
- [AGENTS.md](AGENTS.md) describes the red–green–refactor workflow.

`MusicPlayer/` and `MusicPlayerTests/` are Xcode synchronized folders. Add Swift files to the corresponding directory; Xcode assigns them to that target without a project-file edit.

### Library-to-playback handoff

The coordinator accepts an entry-ordering function and hands the resulting entries and snapshot generation to `MusicPlaying.submitQueue`. Each entry's `occurrenceID` is unique within the snapshot; two entries can share a `songID`. Playback reports only the current song ID and display metadata available from the player.

Share one `LiveSongStore` between the live library and playback adapters. After a complete successful load, publish the songs and return the resulting generation in `LibrarySnapshot`. On loss of authorization, invalidate the library and its store synchronously. In the playback adapter, resolve the snapshot generation and ordered song IDs, then assign the queue on the main actor before any suspension. A resolution error must leave the player's queue unchanged.

Ordinary launches use the live MusicKit adapters. Launch and foreground re-entry check authorization, but only **Connect Music** prompts for it. Now Playing shows the state reported by the system player independently of the library list.

### Simulator demo

Add `-demoLibrary` under the Debug scheme’s **Run → Arguments**, or launch the installed Debug app on the simulator:

```sh
xcrun simctl launch 'iPhone 17 Pro' com.example.MusicPlayer -demoLibrary
```

The demo uses an in-memory library and simulates playback without music access. Tap **Smart Shuffle**, or browse to **Playlists → Evening Drive** to try a repeated song and an unavailable row. Add a modifier alongside `-demoLibrary` to exercise a specific case:

- `-demoPlaying`: starts with an existing simulated session.
- `-demoLarge`: loads 10,000 playable library rows.
- `-demoDenied` / `-demoEmpty`: shows denied access or an authorised empty library.
- `-demoFailOnce`: makes the first assigned queue fail to start so **Retry Playback** can start it.
- `-demoReverseOrder`: uses a fixed reverse order, as the UI tests do.

Release builds exclude the demo.

## Testing MusicKit on iPhone

The project loads `Project.xcconfig` in Debug and Release. The simulator works without a signing team and defaults to `com.example.MusicPlayer` for the app and `com.example.MusicPlayerTests` for its hosted tests.

For device testing, create a git-ignored `Local.xcconfig` in the repository root:

```xcconfig
MUSICPLAYER_DEVELOPMENT_TEAM = YOUR_TEAM_ID
MUSICPLAYER_BUNDLE_IDENTIFIER = com.yourcompany.MusicPlayer
```

Use your registered App ID and enable MusicKit for it in the Apple Developer portal. The test bundle ID uses the app ID with `Tests` appended. Inspect the effective settings for both targets with:

```sh
xcodebuild -project MusicPlayer.xcodeproj -target MusicPlayer \
  -target MusicPlayerTests -configuration Debug -sdk iphoneos -showBuildSettings
```

Verify live music authorization and system playback on a physical iPhone with demo mode off. If startup fails after the shuffle queue was assigned, **Retry Playback** attempts to start that same queue. [Apple’s MusicKit setup instructions](https://developer.apple.com/help/account/services/musickit/)

### Capture the submitted shuffle order

For device acceptance, add `-traceShuffleQueue` to the Debug scheme’s **Run → Arguments** and leave `-demoLibrary` off. The app saves the latest assigned queue, from either ordinary play or Smart Shuffle, to `Library/Caches/MusicPlayerShuffleTrace.json` in its local sandbox. The file contains the submission time, count, and ordered song IDs and titles. It is written when the playback attempt returns, even if playback fails; a rejected queue or a **Retry Playback** that only starts the assigned queue leaves the previous file intact.

Copy the trace to a fresh local directory after each submission you want to keep:

```sh
trace_dir=$(mktemp -d) || exit 1
xcrun devicectl device copy from --device "$IPHONE" \
  --domain-type appDataContainer --domain-identifier "$APP_BUNDLE_ID" \
  --source Library/Caches/MusicPlayerShuffleTrace.json \
  --destination "$trace_dir/MusicPlayerShuffleTrace.json"
```

Set `IPHONE` to the test device’s name or identifier and `APP_BUNDLE_ID` to the signed app’s bundle identifier. The trace contains library metadata; keep exported copies outside the repository. Release builds exclude the trace.

### Diagnose a device run

Add `-debugPlaybackDiagnostics` to the Debug scheme’s **Run → Arguments** with `-demoLibrary` off. Each launch starts a new `Library/Caches/MusicPlayerDiagnostics.jsonl` in the app’s sandbox, with one JSON event per line. Copy it with the command above, changing the file name. It works alongside `-traceShuffleQueue`.

| Event | What it shows |
| --- | --- |
| `authorization` | Music access status, whenever it changes |
| `libraryLoaded` / `libraryFailed` | Discovered, playable and excluded songs, and loading time |
| `submission` | Queue size and time spent on shuffle, resolution, assignment and the play call, or the stage that failed |
| `started` | Time from tap, and from assignment, until the first submitted song is seen playing |
| `observed` | Whether each new song matches the next submitted position. Repeated songs are not matched by guesswork. |
| `transportFailed` | A failed play, next or previous command |

Failures list error domains and codes. Song names and IDs are left out. If the log can’t be written, playback continues. Release builds exclude the diagnostics.

## Measure shuffle quality and performance

[Shuffle quality](SHUFFLE_QUALITY_REPORT.md) and [performance](PERFORMANCE_REPORT.md) record the latest results and the commands to reproduce them.

See [Stage 6 verification](STAGE_6_VERIFICATION.md) for the clean-build results and outstanding iPhone acceptance checks.
