# Contributing to HoloFold

Thank you for helping. Bug reports, scenes, translations, documentation and code are all welcome.

By taking part you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Ways to contribute

- **Report a bug** with the [bug report form](https://github.com/xuluyao27/HoloFold/issues/new/choose). Include the device, iOS version, hinge angle, placement and a screenshot of the control panel.
- **Suggest a feature** with the feature request form. Explain the problem first, then the idea.
- **Add a scene.** See [docs/adding-a-scene.md](docs/adding-a-scene.md).
- **Improve a translation or add a language.** See [docs/localization.md](docs/localization.md). Corrections from native speakers are especially valuable.
- **Test on hardware.** The app has been run on one iPhone Duo. Reports from other devices and iOS versions help a lot.

For anything larger than a small fix, please open an issue first so the approach can be agreed before you spend time on it.

## Development setup

You need Xcode 27.2 or later and XcodeGen (`brew install xcodegen`).

```bash
git clone https://github.com/xuluyao27/HoloFold.git
```

```bash
cd HoloFold && xcodegen generate
```

To run on a real device, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and set your team ID and bundle ID prefix. That file is git-ignored. Never put a team ID, a device identifier or a personal bundle ID in `project.yml`, `Config/Base.xcconfig` or the scripts.

Run the tests before you open a pull request:

```bash
xcodebuild test -project HoloFold.xcodeproj -scheme HoloFold -destination 'platform=iOS Simulator,name=iPhone Duo'
```

## Pull requests

1. Fork the repository and create a branch from `main` (`feature/fireflies-scene`, `fix/handheld-shear`).
2. Keep the change focused. One topic per pull request.
3. Add or update tests for anything that can be tested without a screen (geometry, filters, the synth, model logic).
4. For visual changes, attach simulator screenshots, ideally in both placements. Say whether you tested on a real device.
5. Update the documentation and add a line under *Unreleased* in [CHANGELOG.md](CHANGELOG.md).
6. Make sure the project builds without new warnings and the tests pass.

The project file is generated, so do not commit `HoloFold.xcodeproj`. If you add or rename files, `xcodegen generate` picks them up.

## Coding guidelines

- **Swift style.** Follow the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/) and the style of the surrounding code: four-space indentation, lines up to about 130 characters, `// MARK:` to divide long files.
- **Comments in English.** Explain *why*, and document units. Geometry is in centimeters, angles in radians unless a name says degrees.
- **UI text in Simplified Chinese in code**, translated in the String Catalogs. Every new string needs all eight languages before merging.
- **No third-party dependencies and no binary assets** without discussing it first. Being small and self-contained is a feature of this project.
- **Keep `HoloGeometry.swift` pure.** No UIKit, no SceneKit, no global state, so it stays easy to test.
- **Respect the real-time threads.** Do not allocate, lock or log in `MusicSynth.render`, and keep per-frame work in `HoloRenderer.draw` small.
- **Privacy.** Camera frames must never be stored or leave the device. The app makes no network requests; please keep it that way.

## Commit messages

Write a short imperative summary (72 characters or fewer), then a blank line and any detail that helps a reviewer:

```
Add fireflies scene

Forty glowing spheres drift through the play volume. Uses the
electro track. Tested in the simulator in both placements.
```

## Releases

Maintainers cut releases by updating `MARKETING_VERSION` in `project.yml`, moving the *Unreleased* notes in `CHANGELOG.md` under a new version heading, and tagging the commit `vX.Y.Z`. Versions follow [Semantic Versioning](https://semver.org/).

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
