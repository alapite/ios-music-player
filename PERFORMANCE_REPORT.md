# Performance report

December 25, 2026 · Apple M3 Pro, 36 GB, macOS 27.2.1 · Xcode 27.3 (`27C47`) · iPhone 17 Pro Simulator, iOS 26.4 · Release build with testability enabled

## Conclusions

- **Shuffle computation is well inside every target.** The 50,000-song median is 74 ms against 1.5 s, and 10,000 songs take 13 ms against 300 ms. No optimization was needed, and the full queue is kept at every size.
- **Building MusicKit's queue is the largest measured cost.** It takes about three times as long as the shuffle, and nearly 200 ms at 50,000 songs. Both run on the main actor.
- **Lists of 10,000 rows scroll without long stalls.** No gap between frames exceeded 50 ms in Songs or Queue.

These numbers come from a Mac, whose processor and memory differ from an iPhone's. They don't show device speed, MusicKit's startup time or real library loading. Stage B5 measures those.

## Shuffle computation

Milliseconds: median of 15 seeds, with the slowest in parentheses. The complete shuffle is timed separately, so it won't equal the exact sum of its stages.

| Songs | Artist grouping | Order generation | Complete shuffle | Target |
| ---: | ---: | ---: | ---: | ---: |
| 100 | 0.06 (0.27) | 0.05 (0.49) | **0.10 (0.15)** | <10 |
| 1,000 | 0.64 (5.95) | 0.44 (1.43) | **1.09 (1.82)** | <50 |
| 5,000 | 3.43 (6.42) | 2.65 (2.89) | **6.46 (16.13)** | <150 |
| 10,000 | 7.05 (17.38) | 5.42 (6.08) | **13.14 (26.20)** | <300 |
| 50,000 | 36.76 (62.15) | 30.85 (32.45) | **73.60 (79.56)** | <1,500 |

## Queue, search and memory

| Songs | Song resolution, ms | MusicKit queue construction, ms | Simulated submission, ms | Search index, ms | Search, ms | Memory, MB | Peak memory, MB |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 100 | 0.01 (0.02) | 0.40 (1.18) | 0.01 (0.01) | 0.34 (0.36) | 0.14 (0.56) | 47 | 47 |
| 1,000 | 0.16 (0.23) | 4.00 (4.12) | 0.09 (0.14) | 3.44 (3.73) | 2.70 (3.89) | 54 | 55 |
| 5,000 | 0.77 (1.01) | 19.95 (20.55) | 0.46 (0.61) | 17.19 (17.86) | 13.80 (14.49) | 86 | 90 |
| 10,000 | 1.61 (2.19) | 39.54 (41.53) | 1.18 (1.77) | 34.24 (35.72) | 22.32 (23.43) | 112 | 118 |
| 50,000 | 9.18 (16.25) | 198.49 (205.78) | 9.33 (11.33) | 175.89 (185.87) | 140.61 (143.26) | 579 | 640 |

- **Simulated submission** goes through `LiveSystemMusicPlayer`, including song resolution, to a stand-in player that only counts songs. Assignment to the real player is not included.
- **Search** matches "track 1", which matches a large share of rows, and sorts the results. The app builds the index and searches off the main actor, after a 150 ms typing delay.
- **Memory** is the whole test process, including the synthetic library and intermediate arrays the benchmark keeps. Sizes ran in order in one process, so treat it as an upper bound.

## Scrolling

The benchmark hosts the real screens with 10,000 rows, scrolls 90 points per frame for 300 frames and times the gaps between display updates on the main thread.

| Screen | Worst gap | Gaps over 50 ms |
| --- | ---: | ---: |
| Songs | 49.4 ms | 0 |
| Queue | 33.0 ms | 0 |

A gap of 33 ms or more means at least one dropped frame at 60 Hz. The rows have no artwork, so image loading isn't covered.

## Reproduce

Close other heavy work first. This run started while the Mac was still busy from earlier builds, so the slowest values may be high. The ordinary test run checks the same code at 100 and 1,000 songs without timing limits.

```sh
TEST_RUNNER_LIBRARY_BENCHMARKS=1 xcodebuild -project MusicPlayer.xcodeproj -scheme MusicPlayer \
  -configuration Release ENABLE_TESTABILITY=YES \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.4' \
  test -only-testing:MusicPlayerTests/LibraryBenchmarks | grep -E 'BENCHMARK|MEMORY|SCROLL'
```
