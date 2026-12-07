# Review of Assignments 1–4

This reviews the four assignment branches against stages 1–4 of `IMPLEMENTATION_PLAN.md` and the earlier `IMPLEMENTATION_PLAN_REVIEW.md`.

| Branch | Commit | Plan stage |
|---|---|---|
| `assignment-1/vertical-slice` | `b5b0c90` | 1. Vertical slice and shared interfaces |
| `assignment-2/artist-spacing` | `55b9f86` | 2. Deterministic artist spacing |
| `assignment-3/music-library` | `e458092` | 3. Permission and library loading |
| `assignment-4/system-player` | `52b0fb0` | 4. System player integration |

## Summary

Assignments 1–4 are done well. Each one covers what the plan asks of it, the four branches merge without conflicts, and the whole suite passes. What hasn't been checked yet is the live MusicKit code on a real iPhone, and the plan document itself is now out of date.

## Test results

Each branch was built and tested on the iPhone 17 Pro simulator (iOS 26.4) with Xcode 27.2. A merge of all four branches was also built and tested in a scratch copy; no branch was changed.

| Branch | Tests | Result | Compiler warnings |
|---|---|---|---|
| 1 – vertical slice | 13 | Pass | 0 |
| 2 – artist spacing | 25 | Pass | 0 |
| 3 – music library | 27 | Pass | 0 |
| 4 – system player | 24 | Pass | 0 |
| **All four merged** | **50** | **Pass** | **0** |

Branches 2–4 each build on Assignment 1 and merge cleanly. Branches 3 and 4 both add the same shared test fixtures, but the copies are identical, so they don't conflict.

## Assignment by assignment

### 1. Vertical slice and shared interfaces: strong

It does what the plan asks:

- A launch checks access without prompting and never touches playback.
- An explicit shuffle submits the queue once.
- Rapid taps can't send two queues.
- A library load that finishes after access is lost is thrown away.

It also took up four points from the plan review:

- The project now uses synchronized folders, which is why no later branch touched the project file.
- A shared `LiveSongStore` hands songs from library loading to playback.
- Playback reports the current song ID, not an occurrence ID.
- Signing settings go in a git-ignored `Local.xcconfig`.

Gaps that Assignment 5 will run into:

- The coordinator has no Connect Music action; nothing calls the authorization request yet.
- A blocked shuffle silently does nothing, so the screen can't say why.
- The app entry point ignores launch errors (`try?`).
- The screen would have to reach into `coordinator.player` directly for playback state and controls.

### 2. Artist spacing: excellent

It implements the weighted rule from the plan review rather than the plan's "always pick the largest group." It also runs efficiently on large libraries.

The tests are the best in the project:

- An exhaustive check that every library with up to three artists of up to five songs gets the fewest possible back-to-back repeats.
- A check of how often each artist is drawn first.
- A check that a 200-song artist still turns up in the last fifth of the order.

All of them use fixed seeds, and none depend on two random runs differing.

One small gap: spaces inside a name aren't collapsed, so "The  Beatles" and "The Beatles" count as different artists.

### 3. Permission and library loading: complete against the plan

It covers:

- All four access states.
- Two-page loads, empty libraries, and libraries with no playable songs.
- Songs with the same title.
- A failure on page two that keeps the previous library, and a retry that starts from the beginning.
- Ignoring stale results after cancellation, a newer refresh, or loss of access.
- An explicit test that a partly loaded library can't start a shuffle.

Two things to note:

- It pages by offset, 100 songs at a time, one request after another, and always makes one extra empty request at the end. A 10,000-song library takes 101 requests. If the library changes during loading, offsets can skip or repeat songs.
- The test songs are built as catalog songs with IDs like `"first"`, but a real library returns library songs with IDs like `i.…`. MusicKit prints a warning about this on every test.

### 4. System player: complete against the plan

Every check the plan lists has a test:

- The exact order, including repeated songs.
- Native shuffle is turned off first.
- A missing or stale song fails before the queue changes.
- A failed play can be retried on the queue already assigned.
- Overlapping submissions are refused, and a cancelled submission touches nothing.
- Pause and skip made outside the app are picked up.
- Watching the player at first sends no commands, and coming back to the foreground rereads its state.

The weak spot is that all of this runs against a fake player. The thin layer that calls the real `SystemMusicPlayer` (`SystemMusicPlayerDriver`) isn't tested at all. Only an iPhone can show whether its change notifications fire when the Music app skips, and whether turning shuffle off before assigning the queue keeps the order.

## Issues across the branches

### 1. The plan no longer matches the code

The agents followed the plan review rather than the plan on the shuffle rule, synchronized folders, the shared song store, the song-ID-only playback state, and the 10,000-song tests. The plan still describes the "largest group" rule and asks owners to edit the project file.

Update the plan before Assignment 5 starts, so its agent doesn't work from the old version.

### 2. Song IDs from playback may never match library song IDs

Library loading records IDs in the library form (`i.…`). The ID the system player reports for the playing song may be the catalog ID instead. If Assignment 5 highlights the current song by comparing IDs, it may never find a match.

Check this on a device first. If they differ, match on title and artist, or say plainly that playback state can't be tied back to the library.

### 3. Nothing live has run on an iPhone yet

This includes access, real paging speed, a large queue in the system player, the shuffle-off order, outside changes, and leaving the current session alone on launch.

The plan expects that to wait for stage 6, but issue 2 and the driver's behaviour are worth checking early, because Assignment 5's design depends on them.

### 4. The test-first process can't be confirmed from the repository

Each branch is a single commit with no message body, and there are no handoff notes: no failing ("red") and passing ("green") test names, no result bundles, and no list of device checks. The tests read as if they were written first, but the agents' handoff reports, if they exist, are where to check.

### 5. Points from the plan review still open

These are expected in later stages:

- A Debug mode that runs the app on the test fakes, so the simulator can reach the ready and playing screens (stage 5).
- A timed device check with a large library.
- A Debug log of the submitted order, for comparing it with what plays.
- A fresh result path in the plan's acceptance command.

## Recommended next steps

1. Update `IMPLEMENTATION_PLAN.md` to match what was built.
2. If an iPhone is available, check early whether playback song IDs match library song IDs, and whether the real player's change notifications fire for outside pause and skip.
3. Then start Assignment 5.
