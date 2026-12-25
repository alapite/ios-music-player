# MusicPlayer — Personal use completion plan

**Goal:** Make Smart Shuffle the way I prefer to listen to my own library on my iPhone, with $0 in additional developer fees. Install through Xcode using a free Apple Account and Personal Team.

**Time budget:** Three to five focused development sessions, followed by a week of listening. Allow extra time if live playback needs a different adapter.

This plan builds on the [original implementation plan](../../IMPLEMENTATION_PLAN.md) and [Stage 6 verification](../../STAGE_6_VERIFICATION.md). The most important open question is whether the current MusicKit adapters work with my library under free signing. Test that early.

## Definition of done

- [ ] Install on my iPhone for free and renew the installation with little effort.
- [ ] Access my actual library and start Smart Shuffle with one tap from Library.
- [ ] Submit every playable entry exactly once per shuffle, preserving intentional duplicate occurrences.
- [ ] Hear the submitted order, with artists distributed more evenly throughout the queue.
- [ ] Keep shuffle responsive with my entire library.
- [ ] Continue playback when leaving the app or locking the phone.
- [ ] Control playback from MusicPlayer, Music and the lock screen.
- [ ] Open MusicPlayer without interrupting an existing session.
- [ ] Prefer Smart Shuffle to Music's native shuffle after a week of listening.

## Execution order

Follow [AGENTS.md](../../AGENTS.md) for every behaviour change: write a focused Swift test, confirm the intended failure, implement the minimum fix, rerun and refactor. Use seeded randomness and deterministic fakes. Keep signing details, traces and personal library metadata outside Git.

| Order | Assignment | Estimated effort |
| ---: | --- | --- |
| 1 | A1 — Fresh engineering baseline | 30–60 min |
| 2 | B1 — Free signing and deployment | 30–60 min |
| 3 | B2 — MusicKit compatibility | 30–90 min |
| 4 | B3 — Alternative adapter, only if necessary | 2–6 hours |
| 5 | A2 — Shuffle quality | 1–2 hours |
| 6 | A3 — Performance benchmarks | 1–2 hours |
| 7 | A4 — Personal-use interface | 1–3 hours |
| 8 | A5 — Device diagnostics | 30–60 min |
| 9 | B4 — Physical playback acceptance | 1–2 hours |
| 10 | B5 — Real library performance | 30–60 min |
| 11 | B6 — Personal listening trial | 7 calendar days |
| 12 | B7 — Renewal workflow (prepare before the trial, verify during it) | 30–60 min |

## Stage A — Complete and validate the application

### A1. Establish a fresh engineering baseline

- [x] Record the commit, Xcode version, simulator model and runtime. Use the [documented scheme and commands](../../README.md#build-and-run) from a clean checkout and a fresh result path per run.
- [x] Build Debug and run the full Swift Testing and XCTest UI suites. Confirm the purpose-string test and all expected suites ran.
- [x] Build Release for the simulator and unsigned for iPhone. Check the Release executable excludes demo and tracing functionality.
- [x] Investigate failures and unexpected skips, fix regressions and rerun the full suite.
- [x] Update `STAGE_6_VERIFICATION.md` with build results, counts, result bundle locations and outstanding checks.

**Pass:** All builds and automated tests succeed with no unexpected skips. Proceed directly to B1 and B2.

### A2. Validate Smart Shuffle quality

Measure the existing `ArtistSpacingShuffle` before changing its policy.

- [x] Confirm empty and singleton inputs, occurrence preservation, repeated song IDs, normalized and missing artist names, minimum adjacent repeats, dominant-artist distribution and same-seed reproducibility.
- [x] Compare Smart Shuffle with Swift's ordinary random shuffle using the same fixture inputs and at least 100 fixed seeds per distribution. Check variation across seeds. Treat ordinary random shuffle as a baseline, not a reproduction of Apple's algorithm.

| Fixture | Songs | Artists | Purpose |
| --- | ---: | ---: | --- |
| Small | 100 | 15 | Everyday correctness |
| Medium | 1,000 | 100 | Typical collection |
| Large | 10,000 | 500 | Scale |
| Artist-heavy | 5,000 | 50 | Concentrated favourites |
| Highly unbalanced | 1,000 | 101 | One artist owns half the library |
| Long tail | 10,000 | 2,000 | Many occasional artists |
| Extreme | 50,000 | 5,000 | Stress testing |

- [x] Require zero missing or unintended duplicate occurrences. For the algorithm's artist groups, require `max(0, 2 × largest group count − total count − 1)` adjacent repeats.
- [x] Measure same-artist returns within three and five tracks, distinct artists in the first 25 and 50 tracks, artist share by queue quarter and variation between runs.
- [x] Report whether wider spacing and early diversity improve, and check for systematic front-loading. Treat these as observations until the listening trial establishes preferences.

**Deliverable:** Reproducible statistical tests and `SHUFFLE_QUALITY_REPORT.md`. A sequence like A–B–A–C–A–D avoids adjacent repeats but may still feel repetitive. Use the results to decide whether wider spacing is worthwhile.

### A3. Benchmark performance

- [x] In optimized builds, measure artist grouping, order generation, resolution and simulated queue submission separately. Record hardware, build configuration and repeatable inputs.
- [x] Profile memory, main-thread stalls, scrolling and search with large libraries.
- [x] Optimize measured bottlenecks and rerun. Preserve the full queue at every size.

| Songs | Provisional shuffle computation target |
| ---: | ---: |
| 100 | <10 ms |
| 1,000 | <50 ms |
| 5,000 | <150 ms |
| 10,000 | <300 ms |
| 50,000 | <1.5 s |

**Deliverable:** `PERFORMANCE_REPORT.md` with reproducible results. Keep computation separate from MusicKit startup. Check that ordinary use has no noticeable freezes.

### A4. Finish the personal-use interface

- [x] **Library:** Make whole-library Smart Shuffle discoverable and available in one tap. Show playable count, title, artist and available artwork. Check refresh, search, loading and actionable errors.
- [x] **Playback:** Show the current song and available artwork. Keep play, pause, next and previous where supported accessible while browsing. Provide retry after startup failure.
- [x] **Queue:** Show submitted order and upcoming tracks. Indicate the current item only when identifiable. Distinguish external playback changes from the submitted queue; never guess which duplicate is playing. Check large-queue scrolling.
- [ ] **Usability:** Check light and dark appearance, Dynamic Type, VoiceOver, rapid taps, backgrounding and foregrounding. *(Automated checks pass; check VoiceOver by hand on the iPhone.)*

Run the Debug app with `-demoLibrary` alone and then with each modifier:

| Modifier | Scenario |
| --- | --- |
| None | Normal listening |
| `-demoPlaying` | Existing session |
| `-demoLarge` | 10,000 songs |
| `-demoDenied` | Permission denied |
| `-demoEmpty` | Empty library |
| `-demoFailOnce` | Playback failure and retry |
| `-demoReverseOrder` | Predictable queue verification |

**Deliverable:** Ready and playing screenshots and automated interaction coverage for the daily listening flow.

### A5. Prepare physical-device diagnostics

- [x] Retain the existing `-traceShuffleQueue` flag and add opt-in `-debugPlaybackDiagnostics` if needed.
- [x] Record authorization status, discovered, playable and excluded counts, and library loading time.
- [x] Time shuffle, resolution, assignment and observed playback startup separately.
- [x] Compare submitted order with observed playback changes. Capture MusicKit error domains and codes.
- [x] Keep diagnostics Debug-only and local. Verify tracing failures cannot block playback.

**Pass:** A failed device run can be narrowed to provisioning, authorization, library discovery, filtering, shuffle, assignment, startup or observation.

## Stage B — Free physical-device deployment

### B1. Configure Personal Team signing

- [ ] Sign in under Xcode → Settings → Apple Accounts. Confirm Personal Team is available and let Xcode create a development signing identity.
- [ ] Connect and trust the Mac. Enable Settings → Privacy & Security → Developer Mode on the iPhone and restart as prompted.
- [ ] Enable automatic signing. Set the Personal Team ID and a unique bundle identifier in the git-ignored root `Local.xcconfig`:

```xcconfig
MUSICPLAYER_DEVELOPMENT_TEAM = YOUR_PERSONAL_TEAM_ID
MUSICPLAYER_BUNDLE_IDENTIFIER = com.abiola.musicplayer
```

- [ ] Verify effective settings using the [README instructions](../../README.md#testing-musickit-on-iphone). Select the iPhone, build and run with `-demoLibrary`.
- [ ] Disconnect the Mac and confirm the app launches independently. Xcode launch arguments do not persist when opening from the Home Screen.

**Pass:** The app installs and launches on the iPhone under free provisioning. This establishes signing only; B2 establishes live compatibility.

### B2. Test MusicKit compatibility before further polish

Remove `-demoLibrary` and all demo modifiers. Record the device, OS, build, signing type and results in `FREE_ACCOUNT_COMPATIBILITY.md`. Test purchased, manually synced, downloaded subscription and cloud-only tracks separately where available.

1. **Authorization:** Launch without prompting, tap Connect Music, grant access and record the resulting status.
2. **Discovery:** Run the existing `MusicLibraryRequest<Song>`. Compare counts, titles, artists and playable filtering with Music.
3. **Playback:** Select a known playable song, verify audible `SystemMusicPlayer` playback, pause, resume and skip.
4. **Order:** Submit a short known sequence with native shuffle off, check actual order and confirm playback continues outside MusicPlayer.

| Result | Next action |
| --- | --- |
| Library and playback work | Keep MusicKit and continue to A2. |
| Local tracks work but cloud tracks fail | Measure coverage and decide whether it meets personal needs. |
| Authorization or discovery fails | Check configuration and permissions, correct issues and retry. |
| Songs load but playback fails | Check playback eligibility, subscription, player errors and implementation. |
| A required developer service is confirmed unavailable | Consider B3. |
| Neither approach covers the required library for free | Reassess scope before spending money. |

An ambiguous runtime error is insufficient evidence that paid membership is required. Distinguish developer-service access from listener subscription, connectivity, device configuration and implementation defects.

### B3. Investigate an alternative adapter only if necessary

The repository requires MusicKit's `SystemMusicPlayer`. Get explicit approval to revise that constraint before implementing this experiment.

- [ ] Build an isolated proof of concept using `MPMediaLibrary` for authorization, `MPMediaQuery` for discovery and `MPMusicPlayerController.systemMusicPlayer` for playback.
- [ ] Verify free signing, real library coverage, ordered queue submission, audible playback and background continuity.
- [ ] Compare coverage with MusicKit and review API availability and deprecation risks.
- [ ] Integrate only if the experiment meets personal needs. Reuse the existing domain contracts, coordinator, Smart Shuffle and SwiftUI where feasible, then repeat B2.

### B4. Complete real-world playback acceptance

Use a signed Debug build with demo mode off and [queue tracing enabled](../../README.md#capture-the-submitted-shuffle-order). Record outcomes in `STAGE_6_VERIFICATION.md`.

- [ ] Start music in Music. Open MusicPlayer and confirm uninterrupted playback, unchanged queue and correct current metadata.
- [ ] Start with native shuffle on and repeat off. Tap Smart Shuffle, confirm native shuffle turns off and export the trace before another submission.
- [ ] Compare the first ten observed songs (or the entire shorter queue) with the trace. Compare library and observed song IDs. Check later manual changes in Music are respected.
- [ ] Check controls and metadata in each applicable location:

| Check | MusicPlayer | Music | Lock screen |
| --- | :---: | :---: | :---: |
| Play / resume | ☐ | ☐ | ☐ |
| Pause | ☐ | ☐ | ☐ |
| Next | ☐ | ☐ | ☐ |
| Previous where supported | ☐ | ☐ | ☐ |
| Current metadata | ☐ | ☐ | ☐ |

- [ ] Lock the phone, leave MusicPlayer in the background for 30 minutes, use external controls and verify synchronization on return.
- [ ] Connect and disconnect Bluetooth headphones, test headphone controls and interrupt playback with another audio app.
- [ ] Check offline playback with eligible downloads, recovery after playback failure and reopening after termination.
- [ ] Revoke and restore access in Settings. Add music and verify refresh.

### B5. Measure real library performance

Use the largest available library, aiming for 10,000 songs. Record actual size, eligible and submitted counts, scale shortfall and playback errors. Measure initial load separately from tapping Smart Shuffle to observing the new queue playing.

| Run | Library load | Shuffle | Resolution | Assignment | Tap to playing |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 | — | — | — | — | — |
| 2 | — | — | — | — | — |
| 3 | — | — | — | — | — |
| 4 | — | — | — | — | — |
| 5 | — | — | — | — | — |
| Median | — | — | — | — | — |

**Targets:** Submit 100% of playable occurrences, with no unintended duplicates, unexpected reordering or startup failures. Aim for under 300 ms computation at 10,000 songs and under five seconds median tap-to-playing. If slow, isolate the measured bottleneck, optimize and repeat. Document reproducible platform limits before considering truncation or chunking.

### B6. Conduct a seven-day listening trial

Use MusicPlayer as the primary shuffle launcher for a week. Compare a few similar sessions using Music's native shuffle. Record the source and compare skips relative to listening time.

| Day | Source / time | Artist repetition | Song variety | Skips | Satisfaction /10 |
| --- | --- | --- | --- | ---: | ---: |
| 1 | | | | | |
| 2 | | | | | |
| 3 | | | | | |
| 4 | | | | | |
| 5 | | | | | |
| 6 | | | | | |
| 7 | | | | | |

At the end of the week, ask:

- Am I rediscovering forgotten songs and hearing more of the library?
- Do favourite artists recur too often? Do new shuffles keep opening with the same songs?
- Am I skipping less? Does the order feel natural or overly structured?
- Is MusicPlayer convenient enough to keep using? What would make me stop?

**Decision:** Record which experience I prefer and why. If fresh shuffles repeatedly open with recent tracks, investigate cross-session suppression first. Other candidates include artist cooldowns, album spacing, persistent shuffle progress, forgotten-song weighting and collaboration normalization. Choose the next change from observed problems and repeat the comparison.

### B7. Make free installation sustainable

[Personal Team provisioning](https://developer.apple.com/help/account/basics/about-your-developer-account/) expires after seven days. Prepare before the trial so renewal does not interrupt listening.

- [ ] Record the profile expiry and set a six-day renewal reminder.
- [ ] Document rebuilding and reinstalling from Xcode with the same team and bundle identifier. Verify local data survives an in-place reinstall.
- [ ] Test wireless deployment where available and confirm the renewed app works disconnected from the Mac.
- [ ] If useful, automate build and installation with a local `scripts/install-on-iphone.sh` using authorized Xcode signing.

**Target:** Less than five minutes of active effort per renewal.

## Milestones and scope

| Milestone | Completion evidence |
| --- | --- |
| M1 — Stable | Current builds and automated tests pass. |
| M2 — Installable | Personal Team build runs on my iPhone. |
| M3 — Playable | My actual library loads and music plays. |
| M4 — Reliable | The custom queue survives everyday playback scenarios. |
| M5 — Better shuffle | Measurements and the listening trial show improvement. |
| M6 — Sustainable | Weekly renewal is simple and repeatable. |

Defer App Store and TestFlight distribution, marketing, accounts, cloud infrastructure, analytics, monetization, sharing, catalog search, external recommendations, cross-device sync, elaborate onboarding and general Music feature parity. Prioritize changes that improve everyday listening.
