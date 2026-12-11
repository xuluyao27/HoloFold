# Adding a scene

A scene is a function that builds some SceneKit nodes and returns a `HoloContent`. This guide adds a simple one, a spinning cube called "Cube", and wires it into the app.

- [1. Choose the kind of scene](#1-choose-the-kind-of-scene)
- [2. Write the scene](#2-write-the-scene)
- [3. Register it](#3-register-it)
- [4. Give it music](#4-give-it-music)
- [5. Translate its name](#5-translate-its-name)
- [6. Try it](#6-try-it)
- [Guidelines](#guidelines)

## 1. Choose the kind of scene

| Kind | Coordinates | Use for | Examples |
|---|---|---|---|
| **Stage scene** | Local units. The object should be centered at `(0, 1, 0)` with a radius of about 1. It is scaled and positioned to fit the stage for every posture automatically. | A single object to look at. | Planet, DNA, Robot, Dancer |
| **World scene** | Real centimeters in room coordinates. You are handed the current `HoloLayout` every frame and position things yourself. | Things that roam the whole room, behind and in front of the glass. | Aquarium, Snow, Fireworks |

A scene can use both: the Snow scene puts a snowman on the stage and lets snowflakes fall through the room.

Stage scenes live in `HoloPresets.swift`, world scenes in `HoloWorldScenes.swift`.

## 2. Write the scene

### A stage scene

```swift
extension HoloContent {
    static func cube() -> HoloContent {
        let root = SCNNode()

        let box = SCNBox(width: 1.1, height: 1.1, length: 1.1, chamferRadius: 0.08)
        box.firstMaterial = pbr(.systemTeal, metalness: 0.3, roughness: 0.4)
        let cube = SCNNode(geometry: box)
        cube.position = SCNVector3(0, 1, 0)        // centered one unit above the floor
        root.addChildNode(cube)

        return HoloContent(node: root) { time in
            cube.eulerAngles = SCNVector3(0.4, Float(time.truncatingRemainder(dividingBy: 3600)) * 0.8, 0)
        }
    }
}
```

`pbr(_:metalness:roughness:)` and `glow(_:)` are the two shared material helpers: a physically based material that reacts to the scene's lights, and an unlit, self-coloured one for things that should look like they emit light.

### A world scene

World scenes set `worldNode` and `updateWorld`. Use `layout.playVolume` to stay inside the visible room whatever the posture, and express positions as fractions of that volume so the scene adapts when the fold angle or stance changes:

```swift
static func fireflies() -> HoloContent {
    let world = SCNNode()
    var rng = SeededRandom(seed: 42)             // same layout on every launch

    let flies: [(node: SCNNode, home: SIMD3<Float>, phase: Float)] = (0..<40).map { _ in
        let sphere = SCNSphere(radius: 0.12)     // 1.2 mm across; world units are centimeters
        sphere.firstMaterial = glow(.systemYellow)
        let node = SCNNode(geometry: sphere)
        world.addChildNode(node)
        return (node, SIMD3(rng.next(), rng.next(), rng.next()), rng.next() * 6.28)
    }

    var content = HoloContent(node: SCNNode(), worldNode: world, showsOrbs: false)
    content.updateWorld = { time, layout in
        let volume = layout.playVolume
        let t = Float(time.truncatingRemainder(dividingBy: 3600))
        for fly in flies {
            let drift = SIMD3(sin(t * 0.7 + fly.phase), cos(t * 0.9 + fly.phase), sin(t * 0.5 + fly.phase)) * 0.6
            fly.node.simdPosition = volume.min + volume.size * fly.home + drift
        }
    }
    return content
}
```

Room coordinates: the screens sit near Z = 0 (the exact shape depends on the stance), negative Z is behind the glass, and positive Z comes toward the viewer. In the Tabletop stance Y = 0 is the table. See [How it works](how-it-works.md#step-1-measure-the-screens).

## 3. Register it

In `HoloModel.swift`, add a case to `HoloPreset` with a title and an [SF Symbol](https://developer.apple.com/sf-symbols/):

```swift
case dancer, aquarium, snow, fireworks, balls, solar, dna, planet, gyro, robot, cube, imported
…
case .cube: "立方体"          // title: the Simplified Chinese source string
…
case .cube: "cube"            // symbol
```

In `HoloPresets.swift`, map it in `HoloContent.make(_:importedURL:)`:

```swift
case .cube: return cube()
```

The scene chip appears in the control panel automatically, because the UI iterates over `HoloPreset.allCases`.

## 4. Give it music

In `MusicEngine.swift`, pick a track for the preset in `HoloPreset.musicTrack`:

```swift
case .dna, .gyro, .robot, .cube: .electro
```

To write a new track instead, add a case to `MusicTrack` and a score in `Song.song(for:)` in `MusicSynth.swift`. A score is a tempo, a chord loop and five 16-step patterns:

| Field | Meaning |
|---|---|
| `bpm`, `chords`, `beatsPerChord` | Tempo and the chord loop, as MIDI note numbers. |
| `kick`, `snare`, `hat` | Hit velocity (0 to 1) for each sixteenth note of a bar. |
| `bass` | Semitone offset from the chord's root, or `nil` for a rest. |
| `arp` | Index into the current chord's notes, or `nil`. |
| `melody` | MIDI notes; may span several bars. |
| `…Level`, `echo` | Mix levels. |

`MusicSynthTests` renders every track and fails if one is silent, clips or produces invalid samples, so run the tests after editing a score.

## 5. Translate its name

The title you added is a new string key. Build once so Xcode adds it to `Localizable.xcstrings`, then fill in the other seven languages. See [Localization](localization.md).

## 6. Try it

Launch a Debug build straight into the scene with a launch argument:

```bash
xcrun simctl launch booted com.example.HoloFold -preset cube -musicEnabled NO
```

(Use your own bundle ID prefix if you set one in `Config/Local.xcconfig`.) Check it in both stances and at several hinge angles, then add a line to `CHANGELOG.md`.

## Guidelines

- **Use depth.** Spread things between the back of the room and the space in front of the screen. A scene that is flat in Z gives no parallax and no 3D effect.
- **Keep "pop-out" objects small and central.** Anything in front of the glass is cut off at the screen edges, which destroys the illusion.
- **Stay deterministic.** Use `SeededRandom`, not `Float.random`, so the scene looks the same on every launch and in every screenshot.
- **Wrap time.** `time` is seconds since boot and loses `Float` precision when large; take it modulo something before converting, as in the examples.
- **Cast shadows on the floor** when there is one. They anchor objects better than anything else.
- **No asset files.** Build geometry and textures in code so the repository stays asset-free. For one-off models, use *Import USDZ…* instead.
- **Mind the frame budget.** The scene is drawn twice per frame at up to 120 Hz. Prefer a few hundred simple nodes over thousands, and reuse geometries and materials.
