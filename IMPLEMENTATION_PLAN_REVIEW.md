# Review of the MusicPlayer implementation plan

This reviews `IMPLEMENTATION_PLAN.md` against the repository scaffold, `AGENTS.md`, and the local toolchain (Xcode 27.2, iOS 26.4 simulator).

## Summary

The plan is solid. The scope is right for a first release, the TDD contract follows `AGENTS.md`, and it covers the hard cases: leaving the current session alone on launch, resolving songs before changing the queue, ignoring stale results, and preventing two taps from interleaving. The scaffold, Xcode version, iOS 26.4 simulator, and the destination in the plan all match the repository.

Six changes are worth making before agents start, listed most important first, followed by smaller items.

## Issues to fix

### 1. The shuffle rule meets its test but makes a poor shuffle (Assignment 2)

"Always pick the largest remaining group other than the previous one" never plays one artist twice in a row when that can be avoided. But it puts the biggest artists at the front and alternates them as tightly as possible.

Take a library with one artist at 200 songs and 300 artists with one song each. That artist plays every other track for the first ~400 tracks, then never again. Since the shuffle is the point of the app, change the rule:

- Pick a group other than the previous one, weighted by how many songs it has left.
- Force the largest group when its remaining count is greater than all the other remaining songs combined. This keeps the same minimum number of back-to-back matches.

The existing fixtures still hold: A,A,B,B gets zero matches and A,A,A,B gets one. Add a fixture that checks a large artist is spread across the whole order, not packed at the start.

### 2. Every branch will conflict in `project.pbxproj`

Five parallel branches each add files to an explicit file list, so every merge conflicts and the integrator has to fix target membership by hand.

The project's `objectVersion = 77` supports synchronized folders. If Assignment 1 converts `MusicPlayer/` and `MusicPlayerTests/` to synchronized folders, owners never touch the project file. That removes a whole paragraph of the execution contract and its main risk.

### 3. The handoff from library to playback isn't defined (Assignments 1, 3, 4)

Assignment 3 keeps MusicKit `Song` values so songs can be found again for the queue, and Assignment 4 needs them. Something has to carry a `MusicKit.Song` from `Library/` to `Playback/` without putting MusicKit in `Domain/`, which the plan's rule "keep MusicKit types inside the live adapters" requires.

That interface sits between two parallel owners, so Assignment 1 needs to decide it: what type it is, which directory owns it, and how it becomes invalid after a refresh.

### 4. Playback can't report which occurrence is playing (Assignments 1, 4)

`SystemMusicPlayer` gives you the current entry and its song, but the entry IDs belong to the player, not to the app. If the same song appears twice in the queue, the app can't tell which copy is playing.

Also, a whole-library source returns each song once, so duplicates can't happen in this release.

Recommendation: keep occurrence IDs for shuffling and submitting the queue, have the player interface report the current song ID, and drop duplicate tracking during playback from Assignments 1 and 4.

### 5. The live app can't show the ready or playing screens in the simulator (Assignment 5)

The simulator has no Music app or music library. Assignment 5's "wire live adapters… capture a simulator screenshot" will only ever show the empty, denied, or error screens.

Add a Debug-only launch argument that runs the app on the test fakes, so screenshots and manual UI checks can reach the ready and playing states.

### 6. A large library is a real risk and the plan never tests it (Assignments 3, 4, 6)

Loading every page and handing the system player one queue of thousands of songs could be slow or limited in ways the docs don't cover.

Add a device check with the largest library you realistically expect, timing from the tap to the first song playing. Decide in advance what to do if it's too slow, such as capping the queue or sending it in chunks.

## Smaller items

- **Acceptance command.** It uses a fixed path, `/tmp/MusicPlayer-acceptance.xcresult`, but the plan also says to use a fresh path each run. `xcodebuild` refuses a result path that already exists, so the second run fails. Use a timestamped path or `mktemp -d`.
- **Relaunch.** The plan doesn't say what happens when access is already granted. Presumably the library loads automatically, without another Connect Music tap; say so in Assignments 1 and 5.
- **Seeded randomness.** Swift's standard library has no seeded random number generator, so Assignment 1 should publish one (for example, SplitMix64) with the test helpers. Tests should check properties rather than exact orders, because the internals of `shuffled(using:)` and `random(in:using:)` aren't guaranteed to stay the same across Swift versions.
- **Signing.** Setting the bundle ID and team for device testing will change `project.pbxproj`. Put them in a git-ignored `Local.xcconfig` so they stay out of commits, in the same spirit as "keep credentials outside the repository."
- **Checking order on a device.** With a real library there's no "known fixture" to compare against. A Debug-only log of the submitted order (song ID and title) makes that comparison practical.
- **Native shuffle.** Turning off native shuffle changes the listener's Music app setting, and it stays off. That's probably fine, but make it a deliberate choice.
- **README.** The README's project layout section should be updated as each directory is added.
