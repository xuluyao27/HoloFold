# Architecture

This page maps the ideas in [How it works](how-it-works.md) onto the source code.

## Overview

HoloFold is a small, dependency-free SwiftUI app of about 3,000 lines. It has five parts:

| Layer | Files | Responsibility |
|---|---|---|
| UI | `HoloFoldApp`, `ContentView`, `HoloModel` | Control panel, settings, language, music toggle. |
| View | `HoloView` | Hosts the Metal view. Reads the hinge and the fold regions. Handles gestures. |
| Rendering | `HoloRenderer`, `HoloScene`, `HoloGeometry` | Per-frame layout, eye position, cameras and the two render passes. |
| Content | `HoloPresets`, `HoloDancer`, `HoloWorldScenes`, `MusicSynth`, `MusicEngine` | The scenes and their music. |
| Input | `HeadTracker` | Camera capture and eye tracking on a background queue. |

```mermaid
flowchart TD
    subgraph UI [SwiftUI, main thread]
        CV[ContentView] <--> M[HoloModel]
        CV --> ME[MusicEngine]
    end
    subgraph UIKit [UIKit, main thread]
        HV[HoloView]
    end
    subgraph Render [Metal draw callback]
        HR[HoloRenderer] --> HS[HoloScene]
        HR --> G[HoloLayout / HoloPanel]
    end
    subgraph Capture [Camera queue]
        HT[HeadTracker]
    end
    subgraph Audio [Audio render thread]
        MS[MusicSynth]
    end
    CV -- HoloContainer --> HV
    HV -- fold, angle, stance, camera point --> HR
    HT -- latest sample --> HR
    HR -- hinge, tracking state --> HV --> M
    ME --> MS
```

## One frame

`HoloRenderer.draw(in:)` runs for every display refresh:

1. **Smooth the hinge angle** toward the latest value reported by the system.
2. **Build the layout**: `HoloLayout.make(viewSize:fold:angle:pointsPerCm:stance:)` returns the panels, the stage position, the virtual room and a default eye.
3. **Apply it to the scene**: `HoloScene.apply(layout:)` moves the stage and rebuilds the room walls when the layout changes.
4. **Pick the eye**: `targetEye(now:)` uses the tracker's newest sample if it is less than 0.6 s old, extrapolated by its velocity. Otherwise it orbits the default eye by the manual yaw, pitch and zoom, plus the optional auto sway.
5. **Update the cameras**: each panel's camera node gets `panel.cameraTransform(eye:)` and `panel.projection(eye:near:far:)`.
6. **Animate**: `HoloScene.update(time:layout:)` calls the current content's `update` closures.
7. **Render** the scene once per panel into the drawable and present it.

## Key types

### `HoloGeometry.swift`

- `HoloPanel`: one physical half-screen. Holds its viewport in view points and three world-space corners, and computes its axes, camera transform and off-axis projection.
- `HoloLayout`: everything derived from the current posture. `Stance` is the requested placement (`table(floorFirst:)` or `handheld`); `Mode` is the result (`table`, `handheld` or `flat`).
- `HoloRoom`: an axis-aligned box in centimeters. Used for the virtual room and for `playVolume`, the region where moving things are allowed to go.
- `OneEuroFilter`: the smoothing filter, which also exposes its filtered velocity.

This file imports only CoreGraphics and simd, has no side effects, and is the best-tested part of the app.

### `HoloScene.swift`

Owns the `SCNScene`: two camera nodes, the stage node, five wall planes with a generated grid texture, the floating orbs, a shadow-casting spot light and an ambient light.

`HoloContent` is the contract between the scene and a preset:

```swift
struct HoloContent {
    let node: SCNNode                                   // sits on the stage, scaled to fit
    var worldNode: SCNNode?                             // lives in room coordinates (cm)
    var showsOrbs = true                                // keep the default floating orbs?
    var update: (TimeInterval) -> Void                  // per-frame animation
    var updateWorld: ((TimeInterval, HoloLayout) -> Void)?
}
```

See [Adding a scene](adding-a-scene.md).

### `HoloView.swift`

A `UIView` that contains the `MTKView` and bridges system input to the renderer:

- adds a `UIHingeInteraction` and forwards the hinge angle;
- reads `reservedRegions(kind: .division)` for the fold and `.occlusion` for the camera position whenever the layout changes;
- turns pan, pinch and double-tap into manual view changes and a single tap into "toggle the control panel";
- keeps the screen awake while the scene is visible.

`HoloContainer` is the `UIViewRepresentable` wrapper used by `ContentView`.

### `HeadTracker.swift`

Runs an `AVCaptureSession` on its own queue and processes each frame with Vision. The newest result is published as a `Sample` (position, velocity, timestamp) that the renderer reads from the draw callback. The tracker normalizes mirroring and rotation so that samples are always in the same camera frame, and reports its state (`unavailable`, `unauthorized`, `searching`, `tracking`) to the UI.

### `MusicSynth.swift` and `MusicEngine.swift`

`MusicSynth` is a small software synthesizer: drums, bass, arpeggio, melody, pad and an echo, driven by a 16-step score per track (`Song`). It is deterministic and has no dependencies on audio hardware, so the tests render it offline.

Playback position is derived from the **host time** of each audio buffer, the same clock as `CACurrentMediaTime()` that drives the animations. This is what keeps the dancer's 118 BPM choreography locked to the 118 BPM track without any explicit synchronization.

`MusicEngine` wraps the synth in an `AVAudioSourceNode`, manages the audio session, and maps each `HoloPreset` to a `MusicTrack`.

## Threads

| Thread | Work | Shared state |
|---|---|---|
| Main | SwiftUI, `HoloView`, the Metal draw callback | Renderer inputs are plain properties written and read on the main thread. |
| Camera queue | Frame capture and Vision | `HeadTracker.latest`, guarded by a lock. |
| Audio render thread | `MusicSynth.render` | The requested track, guarded by a lock that the audio thread only ever tries (never waits on). |

## Configuration and build

- `project.yml` is the single source of truth for the Xcode project ([XcodeGen](https://github.com/yonaskolb/XcodeGen)). `HoloFold.xcodeproj` and `HoloFold/Info.plist` are generated and git-ignored.
- `Config/Base.xcconfig` holds shared defaults and optionally includes `Config/Local.xcconfig`, which is git-ignored and carries the developer's own team ID and bundle ID prefix.
- Info.plist keys are set through `INFOPLIST_KEY_*` build settings in `project.yml`.

## Design decisions

- **SceneKit rather than a custom Metal renderer.** The hard part of this app is the projection, not the shading. SceneKit accepts an arbitrary projection matrix per camera and can render into a caller-supplied Metal pass, which is all that is needed.
- **Procedural everything.** Scenes and music are generated in code. The repository has no binary assets, no licensing questions and a tiny download.
- **Real-world units.** Working in centimeters end to end removes a whole class of scale bugs between the tracker, the layout and the scenes.
- **Explicit stances.** Fold direction alone cannot tell "lying on a table" from "held in the hands", so the automatic guess can always be overridden.
