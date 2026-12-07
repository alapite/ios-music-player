# MusicPlayer

MusicPlayer is a native SwiftUI app for iPhone. The app will determine the custom shuffle order and use MusicKit’s `SystemMusicPlayer` for playback.

## Build and run

The deployment target is iOS 26.0. The project was set up with Xcode 27.2 and uses Swift 6 language mode.

1. Open `MusicPlayer.xcodeproj` in Xcode.
2. Select the shared `MusicPlayer` scheme and an iPhone simulator running iOS 26 or later.
3. Press Command-R to build and run, or Command-U to run the Swift Testing suite.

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
- `MusicPlayer/Library/` contains the live MusicKit authorization adapter and paginated library loader.
- `MusicPlayer/Integration/` contains `LiveSongStore`, the shared MusicKit song store.
- `MusicPlayer/Shuffle/` contains the artist-spacing shuffle. The app supplies system randomness, and tests inject a seeded generator.
- `MusicPlayerTests/` contains the app-hosted Swift Testing suite. `MusicPlayerTests/Fixtures/` contains fixture builders and the seeded `SplitMix64` generator.
- `MusicPlayer/Playback/` contains the ordered queue adapter and system playback observation.
- [AGENTS.md](AGENTS.md) describes the red–green–refactor workflow.

`MusicPlayer/` and `MusicPlayerTests/` are Xcode synchronized folders. Add Swift files to the corresponding directory; Xcode assigns them to that target without a project-file edit.

### Library-to-playback handoff

The coordinator accepts an entry-ordering function and hands the resulting entries and snapshot generation to `MusicPlaying.submitQueue`. Each entry's `occurrenceID` is unique within the snapshot; two entries can share a `songID`. Playback reports only the current song ID and display metadata available from the player.

Share one `LiveSongStore` between the live library and playback adapters. After a complete successful load, publish the songs and return the resulting generation in `LibrarySnapshot`. On loss of authorization, invalidate the library and its store synchronously. In the playback adapter, resolve the snapshot generation and ordered song IDs, then assign the queue on the main actor before any suspension. A resolution error must leave the player's queue unchanged.

For live wiring, pass `LiveMusicAuthorization` to both the coordinator and `LiveLibraryLoader`, and call `request()` from the explicit Connect Music action. The app entry point uses placeholder services until the listener flow is wired.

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

Verify live music authorization and system playback on a physical iPhone once the adapters are integrated. [Apple’s MusicKit setup instructions](https://developer.apple.com/help/account/services/musickit/)

In the live app, construct `LiveSystemMusicPlayer(store:)` with the library loader's store. If a submission reports `PreparedQueuePlaybackError`, call `play()` to retry the assigned queue without replacing it or setting native shuffle again. Subscribe to `playbackStates()` for the currently observed song and playback status.
