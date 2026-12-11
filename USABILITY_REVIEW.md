# MusicPlayer usability review

**11 December 2026 · iPhone · Source revision `9eb7e5e`**

## Executive summary

MusicPlayer makes it easy to shuffle an entire library while spacing out songs by the same artist. **It does not yet offer the playlist, album or song management that listeners familiar with Apple Music would expect.** The clearest example is the Songs list: a listener can see a track they want to hear, but tapping it does nothing.

Keep whole-library shuffle one tap away. Make the next release useful for a second common task: **find a particular song, play it, then continue browsing without losing your place.** After that, bring the same choice of normal playback and artist-spaced shuffle to playlists and albums.

This review compares the SwiftUI interface and playback code with familiar Apple Music tasks. It is a source review, not a hands-on usability study. The proposed screens use **Smart Shuffle** as a working name for the existing artist-spacing algorithm. The examples are illustrative; they do not represent shipped screens or measured performance.

## What listeners can do today

| Listener's task in Apple Music | MusicPlayer today | Practical consequence |
|---|---|---|
| Shuffle the library | Supported for playable songs, with artist spacing | The app's main feature is directly accessible. |
| Find and play a song | Scroll through titles and artists; no search, sort controls or tap-to-play | Finding the right row still does not start the song. |
| Browse an album or artist | No album or artist pages | Listeners cannot play an album in track order or explore an artist's collection. |
| Play or shuffle a playlist | No playlist browser | A saved workout or driving mix cannot be used as the shuffle source. |
| Organise music | No playlist creation, membership editing, favourites or library removal controls | Listeners must leave the app to manage their collection. |
| Control playback | Play, pause, next track and retry on failure | Going back, seeking, repeating and selecting an output route have no dedicated in-app controls. |
| Inspect or change what plays next | Songs shows the last submitted shuffle order when available | There is no separate live queue, Play Next action or way to reorder upcoming songs. |

## Where the experience breaks down

### A song looks selectable but has no action

Every row uses the same music-note placeholder. Two recordings with the same title and artist can be indistinguishable. The [song row](MusicPlayer/Features/Library/LibrarySongRow.swift#L8-L29) displays text and an icon; the [library screen](MusicPlayer/Features/Library/LibraryScreen.swift#L22-L39) adds no selection action.

**Recommendation:** Show cover art, title, artist and album where space permits. Tapping the row should start that track and continue through the visible collection in order. Give the trailing **More (…)** button its own tap target so opening a menu never starts playback. Offer the same actions on long press; gestures should be shortcuts, not the only way to find a command.

### Shuffling changes the meaning of the Songs list

The [screen model](MusicPlayer/Features/Library/LibraryScreenModel.swift#L54) prioritises the submitted shuffle order over the library snapshot. This makes the generated order visible, but a listener returning to Songs after shuffling loses their previous browsing order. The [coordinator](MusicPlayer/App/LibraryCoordinator.swift#L58-L77) can also record the order when the player accepts a queue but playback fails to start.

**Recommendation:** Keep Library and Queue separate. Preserve the library's sort order, search and scroll position. Show the submitted order in Queue as **Last shuffle** until the app can verify what is actually playing next. If another app changes playback, avoid presenting old information as live. Identify repeated entries separately so two appearances of the same song do not both look current.

### Playlists and albums are missing from the data model

The [library loader](MusicPlayer/Library/LiveLibraryLoader.swift#L85-L108) requests songs and passes their identifiers, titles and artists to the interface. It [filters out songs without playback parameters](MusicPlayer/Library/LiveLibraryLoader.swift#L42-L63). A count of those entries describes playable songs, not necessarily everything a listener sees in Apple Music.

**Recommendation:** Load playlists and albums as collections with their own identities, artwork and ordering. Preserve repeated tracks in playlists and disc order on albums. Explain unavailable tracks when the data permits, so a listener can understand why a collection plays fewer songs than expected.

## Proposed experience

### Library and collection detail

Use three destinations: **Library**, **Queue** and **Search**. Keep a compact player available while browsing. Search should group results by type so a song and an album with the same name are easy to distinguish.

```text
Library                         …       ‹ Playlists                  …
                                        [Cover art]
[ Smart Shuffle · All Songs ]           Evening Drive
                                        86 songs · 5 hr 12 min
Playlists                       ›
Albums                          ›       [ Play ]  [ Smart Shuffle ]
Artists                         ›
Songs                           ›       + Add Music

Recently Added                  ›       [Art] Night Drive           …
[Cover]  [Cover]  [Cover]                     Mira · Northbound
                                        [Art] Coast Road            …
                                              Ellis · Horizons

[Art] Night Drive      Pause Next       [Art] Night Drive    Pause Next
Library       Queue        Search       Library      Queue       Search
```

- **Playlists:** Show artwork, name and track count. Let listeners find a playlist, play it in saved order or shuffle only its contents. Offer creation and editing where supported. Shuffling must never rewrite the saved playlist.
- **Albums:** Use an artwork grid with sorting by artist, title or release date. On the detail page, show the artist, year, duration and numbered tracks grouped by disc. Make **Play** the predictable choice for hearing an album from start to finish.
- **Songs:** Offer search and sorting by title, artist or album. Group menu actions by purpose: **Play Next** and **Play Last**; **Add to Playlist** and **Favourite**; **Go to Album**, **Go to Artist** and **Share**. Show only applicable actions.
- **Removal:** Name the object affected. **Remove from Queue**, **Remove from Playlist** and **Delete from Library** have different consequences. Never substitute one for another. Explain and confirm library-wide deletion if it becomes available.

### Now Playing and Queue

The existing [mini-player](MusicPlayer/Features/Library/NowPlayingBar.swift#L19-L94) already adapts to larger text, provides labelled playback buttons and offers retry after failure. Keep those strengths. Make the artwork and song information open an expanded player, leaving the transport buttons independently accessible.

```text
Now Playing                       Queue
                                  Now Playing
       [Album artwork]            Night Drive · Mira

Night Drive               …       Playing Next · Evening Drive
Mira · Northbound                 1   Coast Road · Ellis       ≡
                                  2   Harbour Lights · Kai    ≡
1:43 ━━━━━━━●──────── −2:18       3   Homebound · Mira        ≡

Previous    Pause      Next       [ Reshuffle Upcoming ]
Repeat      AirPlay    Queue
```

The queue sketch assumes live access has been verified. Where supported, let listeners move or remove upcoming entries, jump to a track and reshuffle the remainder without interrupting the current song. Keep manually queued choices intact. Distinguish artist-spaced shuffle from system shuffle so a second shuffle does not undo the intended order.

### Everyday polish

- **Keep the library stable.** Returning to the foreground [triggers a refresh](MusicPlayer/Features/Library/LibraryScreen.swift#L63-L67), and the [model enters a loading phase](MusicPlayer/Features/Library/LibraryScreenModel.swift#L41-L54). With access still authorised, keep existing content visible during refresh. Clear it immediately if access is revoked.
- **Make artwork useful.** Load covers as they come into view, reserve their space and use the music note only when artwork is unavailable. Mark the current song with both a visual indicator and a VoiceOver description.
- **Make actions discoverable.** Keep touch targets at least 44 × 44 points. Give menu buttons specific spoken labels, such as “More actions for Night Drive”. Support large text and Reduce Motion, and provide alternatives to swipe and drag.
- **Give specific feedback.** Confirm additions by naming the destination playlist. Distinguish an empty library, an empty playlist, no search results and failed loading. Offer a relevant next step for each.

## What needs verification with MusicKit

MusicPlayer uses `SystemMusicPlayer` for playback. That connection does not automatically provide Apple Music's interface or grant every editing capability. Before committing to a control, check the public APIs for the supported iOS versions and exercise the operation on a signed iPhone build.

| Area | What to establish before release |
|---|---|
| Collection browsing | Confirm artwork, ordering, duplicate tracks and unavailable items across representative libraries. |
| Playlist changes | Test creation, adding, removal and reordering separately for app-created, existing user-owned and read-only playlists. Verify the result in Apple Music. |
| Favourites, downloads and library changes | Check read and write access separately. Where a direct action is unavailable, offer **Open in Apple Music** only if a reliable destination exists. |
| Queue controls | Verify which entries the system exposes and which operations it accepts. Test changes from Apple Music and Control Centre, including repeated songs and interrupted playback. |

## Recommended delivery order

| Priority | Deliverable | Acceptance check |
|---|---|---|
| 1 | Searchable, playable Songs list; artwork; separate shuffle view | Find a track, play it, shuffle and return to the same filtered list without losing position. |
| 2 | Playlists, albums and artists | Play a multi-disc album in order. Shuffle a playlist containing a repeated track and confirm its saved order and both occurrences survive. |
| 3 | Expanded player and verified queue controls | Seek, go back and change playback externally. Confirm the display stays accurate or clearly labels the last submitted order. |
| 4 | Supported collection editing | Add a song to a writable playlist and verify it in Apple Music. Confirm a read-only playlist does not offer unsupported edits. |
| 5 | Optional shuffle preferences and refinement | Adjust artist spacing without adding steps to the default one-tap shuffle flow. |

Use deterministic Swift tests for ordering and duplicate preservation, the [simulator demo](README.md#simulator-demo) for interface checks, and a [physical iPhone](README.md#testing-musickit-on-iphone) for system playback and library changes. Check VoiceOver, large text and responsiveness with a large library at each stage.

**Recommended product direction:** Build a daily music player around artist-spaced shuffle. The first measure of progress is whether someone can choose a song as easily as they can shuffle everything.
