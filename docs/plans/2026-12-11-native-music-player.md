# Native Music Player with Smart Shuffle Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Let an iPhone listener find and play a specific recording, browse and organise library music, or start artist-spaced Smart Shuffle from the library or a collection in one tap.

**Architecture:** Keep one main-actor composition root and the existing generation-checked MusicKit store. Add value-based browsing and playback requests, independent collection detail loading, and a playlist writer behind injectable interfaces. Keep ordering pure; only `SystemMusicPlayer` controls playback.

**Tech Stack:** Swift 6, SwiftUI, Observation, MusicKit, AVKit, Swift Testing, XCTest UI automation; Xcode 27.2, iOS 26.0 minimum. No third-party dependencies.

---

## Execution contract

Start at repository root, baseline `e251a5d`. Read [AGENTS.md](../../AGENTS.md), [README](../../README.md), [the review and wireframes](../../USABILITY_REVIEW.md) and [previous verification](../../STAGE_6_VERIFICATION.md). The previous implementation plan records the original shuffler; this document governs the next increment. Leave existing history and unrelated changes intact. Work sequentially in the authorised checkout. No product decisions or intermediate approvals are needed. Use @swiftui-pro for UI review and @verification-before-completion before reporting results.

Run these lines in Bash. Recreate the variables/functions in each new shell. Use the matching available iPhone simulator UDID; if 26.4 is absent, pick the newest available iPhone runtime ≥26.0, record the substitution and use it consistently.

```bash
git status --short --branch
xcodebuild -version
xcrun simctl list devices available
SIM=8393A81F-69D4-439E-AF8E-ED7665022800
DD="${TMPDIR:-/tmp}/MusicPlayer-SmartShuffle-$SIM"
X=(-project MusicPlayer.xcodeproj -scheme MusicPlayer -derivedDataPath "$DD")
sim() { xcodebuild "${X[@]}" -destination "platform=iOS Simulator,id=$SIM" "$@"; }
suite() { sim test "-only-testing:MusicPlayerTests/$1"; }
sim test
```

Expect `TEST SUCCEEDED` on the baseline. Record pre-existing failures separately. For **each numbered behaviour** below:

1. Write the named Swift test first in the specified suite. Use the suite name as the file stem in `MusicPlayerTests/`. Run `suite SuiteName` with that actual name. Confirm the intended failing expectation or missing new symbol, not an unrelated build error. For UI tests use the command in task 6.
2. Implement just that behaviour. Re-run the same command, confirm the test actually ran and passed, then refactor and repeat. No network, MusicKit permissions, real playback or sleeps in tests. Use injected async gates for races, seeded `SplitMix64` for shuffle and fixed dates/locales.
3. At each task boundary run `sim test`, review the diff and `git diff --check`. Fix regressions before proceeding. If commits are authorised, stage only that task's paths and commit using its heading as the subject; otherwise leave the reviewed changes in place. Do not push.
4. If device credentials, hardware or external services are absent, finish all code, fixtures, simulator checks and documentation. Record precisely which checks remain blocked. Never treat a demo or unsigned build as live acceptance.

Unless prefixed otherwise, source paths below are relative to `MusicPlayer/`. The app and hosted test folders are Xcode-synchronised. Preserve the existing Debug-only demo and trace flags and keep live MusicKit objects out of view models. A new UI test target is the only planned project structure change.

## Product decisions and boundaries

| Question | Decision for this release |
|---|---|
| What does Play mean? | Play all eligible rows in displayed order. Tapping a row starts the **suffix** from that exact occurrence, without wrapping. Previous cannot reach earlier excluded rows. Search starts from the Songs results only. |
| What does Smart Shuffle mean? | Apply the existing algorithm once to all eligible rows in the current scope, not just loaded cells. Home always uses the whole playable library. Never mutate a collection or activate system shuffle. Preserve repeat mode. |
| What is Queue? | Live Now Playing plus read-only **Last shuffle** or **Last play order**, including past items. No inferred live cursor. Support Play Next and Play Last as system insertions. |
| What can be edited? | Create playlists, append to known writable playlists, rename and safely reorder/remove entries in playlists this installation created. Never infer ownership from a name or curator. |
| What is outside scope? | Catalogue discovery, account setup, downloads, library deletion, Apple favourites, history, custom spacing sliders, live queue removal/reorder and reshuffling upcoming tracks. No fake toggles, private API, second player or silent queue rebuild. Use a genuine item URL for Apple Music handoff when available. |

**Basis:** The iPhoneOS 27.2 MusicKit interface exposes `SystemMusicPlayer.queue` as `MusicPlayer.Queue`, with `currentEntry` and insertion, not the enumerable `ApplicationMusicPlayer.Queue.entries`. [Queue API](https://developer.apple.com/documentation/musickit/musicplayer/queue) · [MusicLibrary](https://developer.apple.com/documentation/musickit/musiclibrary) restricts playlist rebuilding to app-created playlists. Compile against the deployment target. Treat server refusal as a normal recoverable result. Do not invent a writable flag. Prioritise safe edits over broader but unverifiable access.

## Phase A — Reliable playback and browsing state

### Task 1: Separate the library from submitted playback

Modify `App/LibraryCoordinator.swift`, `Features/Library/LibraryScreenModel.swift`; create `Domain/SubmittedPlayback.swift`. Tests: `LibraryCoordinatorTests`, `LibraryScreenModelTests`.

1. `shufflePreservesLibraryAndPublishesSeparateOrder`: change the existing reversed-order assertion in `connectLoadsSongsAndShufflePublishesPlayingState` to check both properties. Keep the injected reversed order test. Expose `entries = coordinator.snapshot?.entries ?? []`. Store immutable submission `{sourceTitle, mode, entries, startFailed}`; migrate existing `submittedOrder` consumers and assertions. Preserve the last record on rejection, replace it after assignment even on prepared playback failure, clear on access loss and changed library contents.
2. `refreshKeepsAuthorisedRowsVisible`: with an existing snapshot, refreshing retains rows and navigation, shows a small progress indicator and disables new submissions. A failed refresh keeps the old generation and shows nonblocking Retry. First-load failure retains the full error state. Check access synchronously before reusing rows; denial immediately purges all library-derived state including pending retry, navigation and sheets.
3. `lateRefreshCannotRestoreRevokedData`: check request identity and access after every await. Cancellation is silent. Preserve Connect Music as the only permission prompt. Keep the last known system playback independent of library access.

### Task 2: Define scoped playback and retry semantics

Create `Domain/PlaybackSelection.swift`; modify `App/LibraryCoordinator.swift`, `Features/Library/LibraryScreenModel.swift`, `Playback/LiveSystemMusicPlayer.swift`. Tests: `PlaybackSelectionTests`, `LibraryCoordinatorTests`, `LibraryScreenModelTests`, `LiveSystemMusicPlayerTests`.

1. `secondCopyStartsAtItsOwnPosition`: implement this pure contract. Pass only playable rows, in visible order. Carry source title and `LibraryGeneration` alongside the selection at the call site.

```swift
enum PlaybackSelection: Equatable, Sendable {
    case play, smartShuffle, from(String)

    func resolve(_ rows: [LibraryEntry],
                 order: ([LibraryEntry]) -> [LibraryEntry]) -> [LibraryEntry] {
        switch self {
        case .play: return rows
        case .smartShuffle: return rows.isEmpty ? [] : order(rows)
        case .from(let id):
            guard let i = rows.firstIndex(where: { $0.id == id }) else { return [] }
            return Array(rows[i...])
        }
    }
}
```

```swift
@Test func secondCopyStartsAtItsOwnPosition() {
    let a = LibraryFixture.entry("a", songID: "same")
    let b = LibraryFixture.entry("b", songID: "same")
    let c = LibraryFixture.entry("c")
    #expect(PlaybackSelection.from("b").resolve([a, b, c], order: { $0 }) == [b, c])
}
```

2. `onlyShuffleInvokesOrdering`: cover empty, singleton, missing selection, duplicate IDs, every occurrence exactly once, deterministic ordering and no mutation. Route `shuffleLibrary()` and all new actions through one submission method. Reject stale generation, stale detail revision, empty selection, busy and unauthorised requests before touching the player.
3. `retryPreservesScope`: keep the exact resolved request for pre-assignment failure, never substitute library shuffle. After `PreparedQueuePlaybackError`, retry `play()` only; clear retry on a new command, stale generation or observed different current item. Update old retry expectations deliberately. Preserve synchronous resolve → disable system shuffle → replace queue before first suspension, and the opt-in submission trace. Document that trace now covers ordinary submissions too.

### Task 3: Add metadata and deterministic search

Modify `Domain/LibraryEntry.swift`, `Library/LiveLibraryLoader.swift`, `MusicPlayerTests/Fixtures/LibraryFixture.swift`; create `Domain/LibraryQuery.swift`, `Domain/CollectionSummary.swift`. Tests: `LiveLibraryLoaderTests`, `LibraryQueryTests`.

1. `missingMetadataDoesNotDropPlayableSong`: add defaulted initializer parameters for optional album title, disc, track, duration, added date, thumbnail and large artwork URLs, share URL. Map `Song` values at the boundary; request artwork URLs at 160 and 900 pixels, not image data. Keep `id == occurrenceID`. Use typed `(kind, rawID)` identities for albums, artists and playlists; never group by title.
2. `searchMatchesAcrossFields`: trim, split on whitespace, fold case and diacritics with an injected locale; every token must occur in title/artist/album combined. Empty local query returns all; empty global Search shows guidance. Match collection summaries by name and subtitle. Sort Songs by title by default, also artist, album or recently added descending; missing values last, title then original offset break ties. Album track ordering uses disc, track, original offset. Never sort a saved playlist's contents.
3. `olderQueryCannotOverwriteNewerResults`: cache folded strings per snapshot, debounce text changes 150 ms using an injectable delay, cancel superseded work, compute large filters off the main actor on Sendable values and publish only matching query and generation. Exercise 10,000 synthetic rows and verify exact results, not a fragile timing threshold.

## Phase B — Real collections and a navigable app

### Task 4: Load collection summaries and full track lists

Create `Domain/CollectionLoading.swift`, `Domain/CollectionDetail.swift`, `Library/LiveCollectionLoader.swift`, `Features/Library/CollectionModel.swift`; modify `Integration/LiveSongStore.swift`, `App/MusicPlayerServices.swift`, `Features/Library/LibraryScreenModel.swift`. Tests: `LiveSongStoreTests`, `LiveCollectionLoaderTests`, `CollectionModelTests`.

1. `summaryKindsFailIndependently`: define main-actor `summaries(kind:generation:) async throws -> [CollectionSummary]` and `detail(id:generation:) async throws -> CollectionDetail`. Inject page fetchers like `LiveLibraryLoader`. Fetch `MusicLibraryRequest<Album>`, `<Artist>` and `<Playlist>` independently in pages of 100, advance by raw count until empty. Cache by generation, deduplicate summaries by typed ID, keep underlying objects in adapter only. Load after song authorisation, including a successful empty song snapshot. A failed kind has its own Retry; never block whole-library shuffle.
2. `playlistKeepsDuplicatesAndUnavailablePositions`: load library relationships on demand (`.with([.entries], preferredSource: .library)` for playlists, `.tracks` for albums, library songs for artists via library relationship or library song request filtered by artist ID). Follow every `hasNextBatch`/`nextBatch()` until complete. If artist relationship filtering is unavailable, fetch library song artist relationships lazily and match exact artist IDs, never titles. No catalogue expansion. Preserve playlist entry order, album disc order and artist title order. Use a detail row with stable scoped ID, label and optional playable entry. Show unsupported videos, missing items and unavailable songs as disabled rows. A failed batch is not an empty collection.
3. `playlistOnlySongsResolveWithoutInvalidatingLibrary`: add `merge(_:generation:) throws` on `LiveSongStore`. Verify current generation before merging playable songs absent from the library map, preserve existing mappings and generation, never call `publish` for detail. Scope occurrence IDs by kind, collection ID and raw position. A new library generation invalidates all detail handles; refetch open details by typed ID. Guard async results with request token, authorisation and generation; discard stale pages. Never deduplicate playlist rows.
4. `editInvalidatesOnlyChangedDetail`: track a per-collection revision; invalidate on writes and reload. Block play from stale detail. Clear caches and raw objects on revocation. Inject one shared store into all live adapters. Provide exact album/artist navigation via resolved relationship IDs on demand; omit ambiguous links.

### Task 5: Build a reproducible demo library

Modify `App/DemoMusicServices.swift`, `App/MusicPlayerServices.swift`; create `App/DemoLibraryData.swift` under `#if DEBUG`. Tests: `MusicPlayerServicesTests`, `DemoMusicServicesTests`.

1. `demoHasAllBrowsingCases`: include Night Drive by Mira on Northbound, a second recording on another album, Coast Road by Ellis, a two-disc album supplied out of order, a playlist-only song, Evening Drive `[Night Drive, Coast Road, Night Drive, unavailable, playlist-only]`, a read-only playlist and an empty playlist. Use distinct fixed IDs and accessible artwork fallbacks. Demo uses in-memory services only. Keep `-demoPlaying` and `-demoLibrary`; add `-demoLarge` (10,000 rows), `-demoDenied`, `-demoEmpty`, `-demoFailOnce` (prepared playback error) as modifiers of `-demoLibrary`.
2. `demoDoesNotTouchLiveServices`: instantiate demo before any live adapter. Simulate state changes through the production protocols, including duplicates, skips, retry, seek, repeat, insertion and edits as those land. Inject deterministic reversal for UI tests via `-demoReverseOrder` only; normal demo and live use the existing algorithm. No demo flags in Release.

### Task 6: Add automated iPhone interaction coverage

Modify `MusicPlayer.xcodeproj/project.pbxproj` and `MusicPlayer.xcodeproj/xcshareddata/xcschemes/MusicPlayer.xcscheme`; create `MusicPlayerUITests/MusicPlayerUITests.swift` outside the app folder.

1. `testDemoLaunchesWithoutPrompt`: add an iOS UI-testing bundle target `MusicPlayerUITests`, generated Info.plist, Swift 6, deployment 26.0, unique bundle ID, `TEST_TARGET_NAME = MusicPlayer`, app dependency and shared scheme test entry. Use XCTest `XCUIApplication` with `["-demoLibrary", "-demoReverseOrder"]` and `waitForExistence(timeout: 5)`. First assert `library.shuffle` is present, run red, then add that identifier to `Features/Library/LibrarySleeve.swift`. Confirm the app launches without a permission alert. Use this command for each UI red/green cycle:

```bash
sim test -only-testing:MusicPlayerUITests/MusicPlayerUITests
```

2. Add UI tests in subsequent tasks before their views. Use identifiers on actionable elements, never accessibility labels as test-only storage. Attach `XCUIScreen.main.screenshot()` using `XCTAttachment` with `.keepAlways` on principal screens. Test live integrations only on a physical device.

### Task 7: Build Library, Queue and Search navigation

Modify `App/MusicPlayerApp.swift`, `Features/Library/{LibraryScreen,LibrarySleeve,LibraryStatusView,LibraryScreenModel}.swift`; create `Features/PlayerRoot.swift`, `Features/Library/{SongsScreen,SearchScreen}.swift`, `Features/Queue/QueueScreen.swift`. Tests: `LibraryScreenModelTests`, `MusicPlayerUITests`.

1. `testShuffleKeepsSearchAndScroll`: move scene-phase refresh and playback observation to one stable root. Use `TabView` with Library, Queue and Search (search role), independent `NavigationStack` paths and one shared mini-player via `tabViewBottomAccessory`. Keep model owned by app `@State`. Home shows Smart Shuffle, playable count, Playlists, Albums, Artists, Songs and up to ten most recently added albums with known dates. Keep destinations available with an empty authorised library; disable empty playback. Preserve permission, Settings and retry states.
2. `testSearchPlaysOnlyVisibleSongs`: searchable Songs list, sort menu and global grouped results; bind query, sort and scroll anchor independently of submission state. Wrap the existing song label in a button using task 2's `.from(entry.id)` and the filtered array. Add `songs.sort` and `song.<occurrenceID>`; task 8 adds `song.more.<occurrenceID>` as a sibling. Restore list position on tab return; on access loss clear protected paths and query. Empty results use `ContentUnavailableView.search`.
3. `testLastShuffleIsNotLabelledUpNext`: Queue always shows current system item separately, then source, mode, count and numbered immutable rows (`queue.submission`), or “No order submitted yet”. Add “This is the order sent to Music. Changes made later aren’t shown.” Distinguish assigned-but-not-started. Never highlight a guessed duplicate or mutate historical rows after insertions.

### Task 8: Build collection pages and actionable song rows

Modify `Features/Library/LibrarySongRow.swift`; create `Features/Library/{ArtworkTile,CollectionBrowser,CollectionDetailScreen,SongActions}.swift`. Tests: `CollectionModelTests`, `MusicPlayerUITests`.

1. `testAlbumPlaysInDiscOrder`: wire typed destinations for home links, recently added tiles and search results in each stack. Show searchable adaptive album grid (minimum tile width 145 pt, list at accessibility sizes), title/artist/release sort, alphabetical artist and playlist lists. Detail includes artwork, name, metadata, playable count, known durations, separate Play and Smart Shuffle buttons (`collection.play`, `collection.shuffle`), disc sections and track numbers. Disable unavailable actions with explanation. Show loading, failed/retry and genuinely empty states independently.
2. `testSecondCopyPlaysSuffix` and `testScopedShufflePreservesPlaylist`: use independent borderless buttons for row and ellipsis. Render thumbnail, title, artist, album where useful and duration. Supply one menu builder for More and long press: Go to Album/Artist, ShareLink and Open in Apple Music when real links exist; add insert/edit actions in tasks 10–11. Use lazy `AsyncImage` with a fixed footprint, fallback note and no network in demo. Mark current only when there is a unique matching song in the source, never infer position in the historical order.
3. `testUnavailableRowCannotSubmit`: show unavailable count, disable the row, retain original order when filtering playable entries. Check an empty collection and repeated artist names. VoiceOver must announce title, artist, status and “More actions for [title]” separately.

## Phase C — Player and management

### Task 9: Expand Now Playing and transport

Modify `Domain/{PlaybackState,MusicPlaying}.swift`, `Playback/{SystemPlaybackDriving,SystemMusicPlayerDriver,LiveSystemMusicPlayer}.swift`, `Features/Library/{NowPlayingBar,LibraryScreenModel}.swift`, `App/DemoMusicServices.swift` and all test conformers. Create `Features/Playback/{NowPlayingScreen,RoutePicker,ProgressModel}.swift`. Tests: `LiveSystemMusicPlayerTests`, `ProgressModelTests`, `MusicPlayerUITests`.

1. `previousAndRepeatReachDriverOnce`: expose previous, repeat off → all → one → off, elapsed read and seek. Map system state both directions, unknown/nil repeat disables cycling. Observe external changes on the existing stream. Add duration, artwork and current queue-entry identity when available. Keep one command in flight; surface failures with operation-specific copy.
2. `seekClampsAndRejectsTrackChange`: sample `playbackTime` twice per second only while expanded, active and playing. Read once on pause/entry change. Keep progress outside the library model. Freeze during scrub, commit once on release within `[0,duration]` only if entry identity still matches. Disable seeking for unknown identity, invalid duration or nonfinite input. Cancel on dismissal.
3. `testExpandSeekPauseAndDismiss`: metadata button `player.expand` opens a sheet with artwork, title, artist, slider, previous/play-pause/next, repeat, `AVRoutePickerView` via `UIViewRepresentable` and Queue shortcut. Shortcut dismisses then selects Queue. Keep compact controls separate. Simulate transport in demo, omit real routing there. Cover `-demoFailOnce`: Retry Playback must not reorder or resubmit.

### Task 10: Insert songs into the system queue

Modify task 9 protocols, adapters, fakes, demo, `Features/Library/SongActions.swift` and `Features/Queue/QueueScreen.swift`. Tests: `LiveSystemMusicPlayerTests`, `LibraryScreenModelTests`, `MusicPlayerUITests`.

1. `insertionDoesNotReplaceOrStartQueue`: resolve one song against its generation and require an active current entry. Map Play Next to `player.queue.insert(song, position: .afterCurrentEntry)` and Play Last to `.tail`. Never call replace, play, disableShuffle or change repeat. Reject stale, revoked or busy requests. On ambiguous failure do not automatically retry a non-idempotent insert.
2. `testInsertLeavesHistoryIntact`: offer both in the menu and leading swipe actions with full swipe disabled. Show confirmation after success and a distinct error on failure. Simulate next/tail in demo; verify via Next. Keep the historical order unchanged and explain why.

### Task 11: Create and safely edit playlists

Create `Domain/PlaylistWriting.swift`, `Library/LivePlaylistWriter.swift`, `Features/Library/{PlaylistEditorModel,PlaylistEditor,PlaylistPicker}.swift`; modify `App/{MusicPlayerServices,DemoMusicServices}.swift`, `Features/Library/{CollectionBrowser,CollectionDetailScreen,SongActions}.swift`. Tests: `PlaylistEditorModelTests`, `LivePlaylistWriterTests`, `MusicPlayerUITests`.

1. `creationRecordsOnlyReturnedIDs`: inject create/add/edit closures around `MusicLibrary.shared` and an isolated UserDefaults suite in tests. Trim names, reject blanks, permit duplicate names. Create empty or with selected song in one call. Record only returned playlist IDs locally as eligibility hints; intersect with fresh library results. Clear on revoked access. No names, song history or credentials on disk. Treat unknown ownership as read-only; use the actual MusicKit result as final authority.
2. `testAddToPlaylist`: New Playlist in browser and picker; Add to Playlist from More; Add Music from eligible detail opens searchable single-song picker. Append via `add(_:to:)`. Confirm intentional repeated additions. Serialise writes, disable double taps, dismiss only on success and announce the destination. Refresh summaries and affected detail, retaining query. On uncertain result reload before allowing another attempt; never replay writes automatically. On explicit permission refusal suppress edits for that playlist until capability refresh.
3. `conflictingEditCannotEraseTracks`: allow rename via metadata edit. For reorder/removal require a complete all-song detail, matching ownership hint and every row resolvable. Capture baseline name, modification date and ordered entry IDs plus song IDs. Edit a local draft by occurrence, support Cancel, drag and accessible Move Up/Down. Confirm “Remove from Playlist” only. Re-fetch immediately before Save; on mismatch refuse save and offer reload. Rebuild via `edit(_:items:)` with the exact ordered songs including duplicates. No automatic merge; MusicKit does not provide an atomic conflict guarantee. Never rebuild mixed or incomplete playlists.
4. `testReadOnlyPlaylistHasNoEdit` and `testRemoveOnlySecondOccurrence`: use separate writable all-song demo fixture. Verify library, current playback and submitted order remain intact. Test denied write, lost access during save, stale data, empty draft, and cancellation. Make demo changes persist only during the session.

## Phase D — Acceptance and handoff

### Task 12: Verify accessibility, reliability and release readiness

Modify `MusicPlayerUITests/MusicPlayerUITests.swift`, affected views and `README.md`; create `SMART_SHUFFLE_VERIFICATION.md` in repository root.

1. `testAccessibleLargeLibrary`: run demo with `-demoLarge`, largest accessibility text (`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`), and XCTest `performAccessibilityAudit()` on Library, detail and player. Fix clipping, inaccessible controls and contrast. Provide 44 pt targets, scalable type, no colour-only state, equivalent controls for every swipe, no essential motion. Test denied, empty and retry states. Capture light/dark screenshots in result attachments. Confirm background refresh does not replace visible lists.
2. Run clean full Debug tests and unsigned Release compilation:

```bash
sim clean test
xcodebuild "${X[@]}" -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
git diff --check
git status --short
```

Require `TEST SUCCEEDED`, `BUILD SUCCEEDED`, zero unexpected skips and no whitespace errors. Record toolchain, simulator, test counts, `.xcresult` location and remaining failures. Update README with exact commands, flags, navigation, suffix behaviour, scope limits, playlist eligibility and trace semantics. Do not commit DerivedData, traces, signing files or personal library data.

3. Check `xcrun devicectl list devices` and `security find-identity -v -p codesigning`. Use only a preconfigured MusicKit-enabled development team, authorised test phone and disposable test library. Follow README signing setup. With `PHONE` set to that device's identifier:

```bash
xcodebuild "${X[@]}" -configuration Debug -destination "platform=iOS,id=$PHONE" build
APP="$DD/Build/Products/Debug-iphoneos/MusicPlayer.app"
BUNDLE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
xcrun devicectl device install app --device "$PHONE" "$APP"
xcrun devicectl device process launch --device "$PHONE" "$BUNDLE" -traceShuffleQueue
```

4. Record pass/fail/blocked and evidence per row. Use device automation where configured. Do not grant permissions, alter account settings or modify personal media to manufacture a pass.

| Physical check | Required observation |
|---|---|
| Existing playback; foreground; permission loss | Launch does not replace playback. External changes appear. Revocation clears protected data. |
| Multi-disc Play and duplicate playlist Smart Shuffle | Compare the README trace to source occurrences and actual playback. Every playable occurrence appears once; normal disc order is preserved; saved playlist unchanged. |
| Previous, seek, repeat, AirPlay, Control Centre | Controls and displayed state agree with Music, including interruption and route changes. |
| Play Next / Last | Verify actual succession on a short queue and historical snapshot labelling. |
| Disposable app-created playlist | Create, append, rename, move and remove a duplicate. Confirm results in Music and no edits on unknown playlists. |
| VoiceOver and large text | Browse, start shuffle, open More, play a song and dismiss player without gesture-only actions. |

5. Review the diff against every task and the review's five priorities. Mark optional preferences deferred, not delivered. Report implementation, automated verification and physical acceptance separately. No additional product input is required to complete the implementation; absent signing, consent, hardware or test media blocks only the corresponding live checks and release sign-off.
