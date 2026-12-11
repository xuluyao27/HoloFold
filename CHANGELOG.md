# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Continuous integration: GitHub Actions builds the app and runs the unit tests on every push and pull request.

## [1.0.0] - 2026-12-10

First public release.

### Added

- Head-tracked off-axis rendering across both halves of the iPhone Duo's inner display, with live hinge-angle tracking.
- Tabletop and Handheld placements with automatic selection, plus *Swap Floor*.
- Virtual room behind the screens with a 1 cm grid and floating orbs for depth.
- Eye tracking from the front camera at 60 fps with One Euro smoothing and velocity prediction; calibration controls for mirroring and distance.
- Manual view (drag, pinch, double-tap) and Auto Sway when tracking is unavailable.
- Ten procedural scenes: Dancer, Aquarium, Snow, Fireworks, Bouncing Balls, Solar System, DNA, Planet, Gyroscope and Robot.
- USDZ model import.
- Procedural background music: seven tracks from a built-in step-sequencer synth, synchronized to the animation clock.
- Interface in eight languages with an in-app language switch: Simplified Chinese, Traditional Chinese, English, Japanese, Korean, French, German and Spanish.
- Unit tests for the projection geometry, the smoothing filter, the synthesizer and the bundled localizations.
- Documentation: how it works, architecture, adding a scene, localization and troubleshooting.

[Unreleased]: https://github.com/xuluyao27/HoloFold/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/xuluyao27/HoloFold/releases/tag/v1.0.0
