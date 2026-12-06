# Repository Guidelines

## Product Scope and Architecture

Build a native iPhone music app. Use Swift for all app development, including the user interface, playback integration, shuffle logic, and tests.

The app owns the custom shuffle algorithm and the resulting track order. Use MusicKit’s `SystemMusicPlayer` for playback and the rest of the player functionality. Keep shuffle logic separate from player calls so tests can verify track order without accessing a music library or starting playback.

## Red–Green Test-Driven Development

Use this cycle for every behavior change, including bug fixes.

1. **Red.** Write a focused Swift test first. Run it and confirm it fails for the intended reason.
2. **Green.** Make the smallest implementation change that passes the test. Run the relevant tests to check for regressions.
3. **Refactor.** Improve the code while preserving behavior. Rerun the tests after each refactor.

Control randomness in shuffle tests so failures are reproducible. Cover empty and single-track inputs and verify that shuffling preserves every queue entry exactly once. Keep unit tests independent of device playback and verify changes to the system player integration on an iPhone.

## Project Setup and Local Workflow

Group Swift files by responsibility and keep tests in a dedicated test target. When the Xcode project is added, record the required Xcode version, scheme, and exact build, test, and run steps in the root README. Follow the naming and formatting conventions of neighboring Swift files and name tests for the behavior they verify.

## Commits and Pull Requests

Keep commits focused and use short, imperative subjects, such as `Add tests for single-track shuffle`. In pull requests, explain the behavior change, report the tests and any device checks performed, and link the related issue when available. Include a screenshot or recording for visible changes.
