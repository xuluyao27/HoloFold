# HoloFold

**A glasses-free "hologram" for the foldable iPhone Duo.** Fold the inner screen to an L or a V, and HoloFold turns the two halves into a window onto a small 3D stage that stays put while you move your head.

[![CI](https://github.com/xuluyao27/HoloFold/actions/workflows/ci.yml/badge.svg)](https://github.com/xuluyao27/HoloFold/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Platform: iOS 27.1+](https://img.shields.io/badge/platform-iOS%2027.1%2B-lightgrey.svg)
![Swift 5](https://img.shields.io/badge/Swift-5-orange.svg)

English | [简体中文](README.zh-CN.md)

<p align="center">
  <img src="docs/images/dancer.png" width="30%" alt="Dancer scene">
  <img src="docs/images/aquarium.png" width="30%" alt="Aquarium scene">
  <img src="docs/images/snow.png" width="30%" alt="Snow scene">
</p>

> The pictures above are flat captures of the unfolded screen, so the scene looks stretched across the fold. On the folded device, seen from the tracked eye position, the same pixels line up into an object standing in the corner between the two screens.

## Contents

- [How it works](#how-it-works)
- [Features](#features)
- [Requirements](#requirements)
- [Getting started](#getting-started)
- [Using the app](#using-the-app)
- [Project layout](#project-layout)
- [Documentation](#documentation)
- [Testing](#testing)
- [Limitations](#limitations)
- [Privacy](#privacy)
- [Contributing](#contributing)
- [License](#license)
- [Acknowledgments](#acknowledgments)

## How it works

HoloFold combines three things the iPhone Duo can already measure:

1. **Where the screens are.** The hinge angle and the position of the fold tell the app the exact shape of the two half-screens in the real world, in centimeters.
2. **Where your eyes are.** The front camera and the Vision framework find your pupils 60 times a second. The distance between them in the image gives the distance to your face.
3. **Off-axis projection.** Each half-screen is rendered separately with a perspective frustum whose apex is your eye and whose base is that physical screen rectangle (Kooima's *generalized perspective projection*). The two images meet exactly along the fold.

The result is motion parallax: when you move, the picture changes the way a real object behind and in front of the glass would. See [docs/how-it-works.md](docs/how-it-works.md) for the math and the latency tricks.

```mermaid
flowchart LR
    H[Hinge angle + fold region] --> L[HoloLayout<br/>two panels in cm]
    C[Front camera] --> V[Vision pupils] --> F[One Euro filter<br/>+ prediction] --> E[Eye position]
    L --> R[HoloRenderer]
    E --> R
    S[SceneKit scene] --> R
    R --> P1[Pass 1: first half-screen]
    R --> P2[Pass 2: second half-screen]
```

## Features

- **Head-tracked 3D** on both halves of the inner display, rendered at up to 120 Hz.
- **Live hinge tracking**: the geometry follows the fold angle as you open or close the device.
- **Two placements**, chosen automatically or by hand:
  - *Tabletop*: one half lies on the table as the floor, the other stands up as the back wall.
  - *Handheld*: the two halves form a symmetric V, like an open book, and the object floats inside it.
- **A room behind the glass**: grid-lined walls and floating orbs extend up to 22 cm behind the screens to give the eye depth cues.
- **Ten built-in scenes**, all generated in code with no asset files: Dancer, Aquarium, Snow, Fireworks, Bouncing Balls, Solar System, DNA, Planet, Gyroscope and Robot.
- **Bring your own model**: import any `.usdz` file.
- **Procedural background music**: seven tracks from a built-in step-sequencer synth, locked to the animation clock so the dancer stays on the beat.
- **Eight UI languages**, switchable inside the app: Simplified Chinese, Traditional Chinese, English, Japanese, Korean, French, German and Spanish.
- **Works without a camera**: in the simulator, or if camera access is denied, drag to look around or turn on Auto Sway.

## Requirements

| | |
|---|---|
| Device | iPhone Duo (the fold APIs need its inner display). Other iPhones run the app in single-screen mode. |
| iOS | 27.1 or later |
| Xcode | 27.2 or later |
| Tools | [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.46 or later (`brew install xcodegen`) |

No third-party libraries are used. Everything is built on SwiftUI, SceneKit, Metal, AVFoundation and Vision.

## Getting started

### 1. Clone and generate the Xcode project

```bash
git clone https://github.com/xuluyao27/HoloFold.git
```

```bash
cd HoloFold && xcodegen generate
```

`HoloFold.xcodeproj` is generated from [`project.yml`](project.yml) and is not checked in. Run `xcodegen generate` again whenever you add, remove or rename files.

### 2. Run in the simulator

Open `HoloFold.xcodeproj`, pick the **iPhone Duo** simulator and press Run. Use the simulator's posture controls to fold the device. The simulator has no camera, so drag on the scene to move the viewpoint.

### 3. Run on a real iPhone Duo

1. On the phone, enable **Settings > Privacy & Security > Developer Mode** and restart.
2. Copy the signing template and fill in your own team ID and bundle ID prefix:

   ```bash
   cp Config/Local.xcconfig.example Config/Local.xcconfig
   ```

3. Run `xcodegen generate`, select your phone in Xcode and press Run. Allow camera access when asked.

`Config/Local.xcconfig` is git-ignored, so your identifiers stay out of the repository. There is also a command-line helper, [`scripts/run-on-device.sh`](scripts/run-on-device.sh).

If something does not work, see [docs/troubleshooting.md](docs/troubleshooting.md).

## Using the app

1. Fold the inner screen to somewhere between 90° and 130°.
2. Either set the phone on a table like a tiny laptop (*Tabletop*), or hold it like an open book (*Handheld*).
3. Keep your face 30 to 50 cm away, in view of the front camera, and move your head slowly from side to side.

Tap the scene to show or hide the control panel:

<p align="center"><img src="docs/images/controls.png" width="45%" alt="Control panel over the Fireworks scene"></p>

| Control | What it does |
|---|---|
| Status row | Hinge angle, current placement and tracking state (with the measured eye distance). |
| Scene chips | Switch between the built-in scenes and your imported model. |
| Auto / Tabletop / Handheld | Choose how the phone is placed. *Swap Floor* picks which half is the floor. |
| Grid | Show or hide the grid lines of the virtual room. |
| Auto Sway | Slowly move the virtual viewpoint. Useful for demos and screen recordings. |
| Speaker | Turn the background music on or off. |
| Import USDZ… | Load your own 3D model. |
| Globe | Change the interface language. |
| Tracking Calibration | Flip left and right if the image moves the wrong way, and scale the estimated distance. |

Gestures when eye tracking is not active: drag to orbit, pinch to change distance, double-tap to reset.

> **Tip.** The illusion relies on motion parallax, not stereo vision. It is most convincing with one eye closed, or when filmed with another camera held where your eye would be.

## Project layout

```
HoloFold/
├── HoloFold/                 App sources
│   ├── HoloFoldApp.swift       App entry point
│   ├── ContentView.swift       SwiftUI control panel
│   ├── HoloModel.swift         Observable app state, presets, languages
│   ├── HoloView.swift          Metal view, hinge and fold-region tracking, gestures
│   ├── HoloRenderer.swift      Two-pass renderer, eye smoothing and prediction
│   ├── HoloGeometry.swift      Panels, layouts, off-axis projection, One Euro filter
│   ├── HoloScene.swift         SceneKit scene: cameras, virtual room, lights
│   ├── HoloPresets.swift       Stage scenes (planet, solar system, DNA, …) and USDZ import
│   ├── HoloDancer.swift        The dancer rig and choreography
│   ├── HoloWorldScenes.swift   Room-filling scenes (aquarium, snow, fireworks, balls)
│   ├── HeadTracker.swift       Camera capture and Vision eye tracking
│   ├── MusicSynth.swift        Step-sequencer synthesizer and the seven scores
│   ├── MusicEngine.swift       AVAudioEngine playback
│   └── *.xcstrings             String Catalogs (8 languages)
├── HoloFoldTests/            Unit tests
├── Config/                   Build settings (xcconfig)
├── docs/                     Documentation
├── scripts/                  Helper scripts
└── project.yml               XcodeGen project spec
```

## Documentation

| Document | Contents |
|---|---|
| [How it works](docs/how-it-works.md) | The geometry, the projection math, head tracking and latency compensation. |
| [Architecture](docs/architecture.md) | How the code is organized and how data flows each frame. |
| [Adding a scene](docs/adding-a-scene.md) | Step-by-step guide to writing a new scene, with its music track. |
| [Localization](docs/localization.md) | How strings are translated and how to add a language. |
| [Troubleshooting](docs/troubleshooting.md) | Build, signing, tracking and "the 3D effect looks weak" problems. |
| [Changelog](CHANGELOG.md) | Release history. |

## Testing

```bash
xcodebuild test -project HoloFold.xcodeproj -scheme HoloFold -destination 'platform=iOS Simulator,name=iPhone Duo'
```

The unit tests cover the parts that can be checked without a screen: the projection geometry (points on a screen project onto themselves, both panels agree along the fold), the smoothing filter, the synthesizer (every track is audible, finite and does not clip) and the bundled localizations.

Debug builds accept launch arguments that are handy for testing and screenshots:

| Argument | Example |
|---|---|
| `-preset <name>` | `-preset aquarium` (`dancer`, `aquarium`, `snow`, `fireworks`, `balls`, `solar`, `dna`, `planet`, `gyro`, `robot`) |
| `-stance <name>` | `-stance handheld` (`auto`, `table`, `handheld`) |
| `-hideHUD YES` | Start with the control panel hidden. |
| `-musicEnabled NO` | Start with music off. |
| `-appLanguage <code>` | `-appLanguage ja` |

## Limitations

- **It is not a true hologram and not stereoscopic.** Both eyes see the same image. Depth comes from motion parallax and perspective only.
- **One viewer at a time.** The picture is correct only from the tracked eye position.
- **Tracking needs light and a visible face.** Without it the app falls back to manual control.
- **Distance is estimated** from an average interpupillary distance of 6.3 cm. Use *Distance Scale* to calibrate.
- **Tested on a single device model** (iPhone Duo, iOS 27.2). Reports from other foldables are welcome.

## Privacy

Camera frames are used only to locate your eyes and are processed entirely on the device. Nothing is recorded, stored or sent anywhere. The app makes no network requests and contains no analytics.

## Contributing

Bug reports, new scenes, translations and fixes are all welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md) first. Security issues: see [SECURITY.md](SECURITY.md).

## License

HoloFold is released under the [MIT License](LICENSE).

## Acknowledgments

- Robert Kooima, [*Generalized Perspective Projection*](https://csc.lsu.edu/~kooima/articles/genperspective/) (2008), for the projection used for each panel.
- Johnny Chung Lee's 2007 Wii Remote head-tracking demo, which made "fish tank VR" famous.
- Géry Casiez, Nicolas Roussel and Daniel Vogel, [*1€ Filter*](https://gery.casiez.net/1euro/) (CHI 2012), for the eye-position smoothing.
