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

- `MusicPlayer/App/` contains the SwiftUI entry point.
- `MusicPlayerTests/` contains the app-hosted Swift Testing suite.
- [AGENTS.md](AGENTS.md) describes the red–green–refactor workflow.

## Testing MusicKit on iPhone

The app target includes an Apple Music usage description. For device testing, replace the placeholder bundle identifier `com.example.MusicPlayer` with your registered identifier, choose your signing team in Xcode, and enable MusicKit for the App ID in the Apple Developer portal. Verify music authorization and system playback on a physical iPhone. [Apple’s MusicKit setup instructions](https://developer.apple.com/help/account/services/musickit/)
