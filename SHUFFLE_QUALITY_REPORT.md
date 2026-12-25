# Smart Shuffle quality report

December 25, 2026 · `ArtistSpacingShuffle` with its policy unchanged · 100 fixed seeds (0–99) per fixture

## Conclusions

- **Correctness holds everywhere.** All 700 shuffles kept every entry exactly once and had the minimum possible number of adjacent artist repeats. Each seed gave a different order, and replaying seed 0 gave the same order.
- **Back-to-back repeats are solved; near repeats are only slightly better.** Returns within three tracks fall in every fixture except the unbalanced one. Returns within five tracks barely change: 28.0% against 28.8% in the artist-heavy library.
- **Early variety is about the same as random.** The first 25 tracks contain at most 0.8 more distinct artists on average, and slightly fewer in the largest library.
- **There is no front-loading of the largest artist. There is mild back-loading.** Except in the unbalanced library, the last quarter holds 26–32% of the largest artist's songs, where an even spread would be 25%. Never drawing the previous artist again makes large artists fall slightly behind their share, and the remainder collects at the end.

**Recommendation:** Keep the current policy until the listening trial. If favourite artists seem to return too soon, try an artist cooldown of a few tracks first, and use these measurements to check whether it increases the back-loading.

## Results

"Random" is Swift's `shuffled(using:)` on the same entries and seeds. It is a baseline, not a reproduction of Apple's shuffle. Values are means over 100 seeds.

| Fixture | Order | Adjacent repeats | Return ≤3 tracks, % | Return ≤5 tracks, % | Artists in first 25 | Artists in first 50 | Largest artist by quarter, % | Shared songs in consecutive openings |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- | ---: |
| Small | Smart | 0.0 | 19.2 | 32.3 | 12.3 | 14.6 | 21.1 / 23.0 / 25.0 / 30.9 | 6.4 |
| Small | Random | 9.0 | 23.6 | 34.3 | 11.7 | 14.3 | 22.6 / 25.7 / 27.0 / 24.7 | 5.9 |
| Medium | Smart | 0.0 | 5.8 | 10.7 | 19.8 | 33.2 | 22.8 / 24.1 / 24.8 / 28.3 | 0.5 |
| Medium | Random | 28.3 | 7.8 | 12.0 | 19.5 | 33.0 | 25.1 / 25.3 / 24.9 / 24.7 | 0.7 |
| Large | Smart | 0.0 | 2.5 | 4.8 | 22.6 | 41.9 | 23.7 / 24.3 / 24.7 / 27.4 | 0.1 |
| Large | Random | 122.3 | 3.5 | 5.6 | 22.3 | 40.9 | 25.0 / 25.2 / 24.9 / 24.9 | 0.1 |
| Artist-heavy | Smart | 0.0 | 17.5 | 28.0 | 15.5 | 23.3 | 21.5 / 22.4 / 24.3 / 31.8 | 0.1 |
| Artist-heavy | Random | 396.1 | 20.0 | 28.8 | 14.7 | 22.4 | 24.9 / 24.9 / 25.1 / 25.1 | 0.2 |
| Highly unbalanced | Smart | 0.0 | 50.3 | 50.7 | 13.3 | 23.7 | 25.0 / 25.0 / 25.0 / 25.0 | 0.7 |
| Highly unbalanced | Random | 251.7 | 44.3 | 49.3 | 12.8 | 23.5 | 25.0 / 25.1 / 25.2 / 24.8 | 0.7 |
| Long tail | Smart | 0.0 | 3.3 | 6.1 | 22.2 | 41.5 | 23.3 / 23.9 / 24.7 / 28.2 | 0.1 |
| Long tail | Random | 157.7 | 4.4 | 6.9 | 22.0 | 40.7 | 25.1 / 25.1 / 25.0 / 24.8 | 0.1 |
| Extreme | Smart | 0.0 | 0.7 | 1.4 | 24.1 | 46.9 | 24.2 / 24.7 / 24.8 / 26.3 | 0.0 |
| Extreme | Random | 174.5 | 1.0 | 1.7 | 24.3 | 47.1 | 25.0 / 24.9 / 25.0 / 25.0 | 0.0 |

- **Return ≤N tracks:** the share of all tracks whose artist last played one to N positions earlier.
- **Shared songs in consecutive openings:** how many of the first 25 songs also appear in the next seed's first 25. Smart Shuffle and random are nearly the same, so new shuffles don't favour the same opening songs. In a 100-song library, about six shared songs is expected by chance.
- **Highly unbalanced:** one artist owns half the songs, so alternating with that artist is the only way to avoid adjacent repeats. About half of all tracks therefore return within three. This is the A–B–A–C–A–D pattern: no adjacent repeats, but it may still feel repetitive.

## Fixtures

Each fixture has the plan's song and artist counts. `ShuffleFixture` gives every artist one song, then shares out the rest by a power law: exponent 0.8 for Small, Medium, Large and Extreme, and 1.0 for Artist-heavy and Long tail. Highly unbalanced is one artist with 500 songs and 100 artists with five each. These are assumed distributions, not measurements of a real library.

## Reproduce

The ordinary test run checks all fixtures, using 100 seeds up to 1,000 songs and three seeds for larger ones. For the full study:

```sh
TEST_RUNNER_SHUFFLE_FULL_STUDY=1 xcodebuild -project MusicPlayer.xcodeproj -scheme MusicPlayer \
  -configuration Release ENABLE_TESTABILITY=YES \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.4' \
  test -only-testing:MusicPlayerTests/ShuffleQualityTests | grep QUALITY
```
