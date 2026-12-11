# How it works

HoloFold is a "fish tank VR" display built from two screens that meet at an angle. This page explains the idea, the geometry and the tricks that make it feel solid.

- [The idea](#the-idea)
- [Step 1: measure the screens](#step-1-measure-the-screens)
- [Step 2: find the eye](#step-2-find-the-eye)
- [Step 3: off-axis projection](#step-3-off-axis-projection)
- [Step 4: render both panels in one frame](#step-4-render-both-panels-in-one-frame)
- [Fighting latency](#fighting-latency)
- [Depth cues](#depth-cues)
- [What it cannot do](#what-it-cannot-do)

## The idea

A normal 3D app draws the scene with a fixed virtual camera, so the picture is the same wherever you stand. It looks like a picture *of* a 3D object.

If the app instead knows where your eye really is, it can draw exactly what you would see if the screen were a sheet of glass with a real object behind it (or in front of it). Move your head and the picture changes the way the real view would. The brain reads this *motion parallax* as depth.

A flat screen can only be a single window. A folded screen is two windows at an angle, so the virtual object can sit in the corner between them and be seen from a much wider range of directions, a bit like a real object standing on a table in front of a wall.

## Step 1: measure the screens

All geometry is done in **centimeters in the real world**. The iPhone Duo's inner display has 460 pixels per inch at 3x scale, which is about 60.4 points per centimeter, so the view's size in points converts directly to a physical size.

Two system APIs (iOS 27.1+) describe the fold:

- `UIHingeInteraction` reports the hinge angle (π radians when fully open).
- `UIView.reservedRegions(kind: .division)` reports the rectangle the fold occupies in the view. A second kind, `.occlusion`, gives the camera cut-out, which tells the app where the front camera sits on the glass.

From these, `HoloLayout.make` builds two `HoloPanel` values. A panel is a rectangle in the world described by three of its corners: `pa` (bottom-left), `pb` (bottom-right) and `pc` (top-left), as seen by the viewer. How the world axes are laid out depends on the *stance*:

| Stance | World coordinates |
|---|---|
| Tabletop | One half lies in the plane Y = 0 and is the floor. The fold is the X axis. The other half rises from the fold, tilted back by the hinge angle. +Z points toward the viewer. |
| Handheld | The two halves open symmetrically around the +Z axis like a book, and the object floats in the V between them. |
| Flat | No fold (an ordinary iPhone). One panel in the plane Z = 0; the object floats in front of the screen. |

"Auto" picks Tabletop when the fold runs horizontally in the current orientation and Handheld when it runs vertically.

## Step 2: find the eye

The Duo has no depth camera on the inside, so HoloFold estimates the eye position from the ordinary front camera (`HeadTracker.swift`):

1. `AVCaptureSession` delivers 1280×720 frames at 60 fps.
2. `VNDetectFaceLandmarksRequest` returns the two pupil positions in the image.
3. The **direction** to the midpoint between the pupils follows from the camera's field of view.
4. The **distance** follows from how far apart the pupils appear. Adult interpupillary distance is close to 6.3 cm, so
   `distance = 6.3 cm × focal length in pixels / pupil separation in pixels`.

That gives a 3D point in the camera's own frame. The renderer then moves it into world coordinates using the panel the camera is mounted on:

```
eye = cameraPositionOnPanel + panel.right × x + panel.up × y + panel.normal × z
```

Because the camera sits on one of the two panels, its orientation in the world changes with the hinge angle. Using the panel's own axes handles that automatically.

The interpupillary distance varies from person to person, so the control panel has a *Distance Scale* slider under *Tracking Calibration*.

## Step 3: off-axis projection

A standard perspective matrix assumes the eye is centered in front of the screen. Here the eye is almost never centered, and for the floor panel it is looking at the screen from a steep angle. The fix is Robert Kooima's *generalized perspective projection*: build the frustum from the eye to the actual corners of the screen.

For a panel with unit axes **r** (right), **u** (up) and **n** (normal, toward the viewer), and an eye at **e**:

```
va = pa − e        vb = pb − e        vc = pc − e
d  = n · (e − pa)                     distance from eye to the screen plane

left   = (r · va) × near / d
right  = (r · vb) × near / d
bottom = (u · va) × near / d
top    = (u · vc) × near / d
```

These four numbers go into an ordinary `glFrustum`-style matrix. The camera is placed at the eye with its axes aligned to the panel (not pointed at the object), which is what makes the frustum asymmetric.

Two properties fall out of this, and both are unit-tested in `GeometryTests`:

- **A point on the screen's surface is always drawn at its own pixel**, wherever the eye is. Things touching the glass do not slide around.
- **Points on the fold project to the same pixel from both panels.** The two renders join without a seam.

The code is in `HoloPanel.projection(eye:near:far:)` and `HoloPanel.cameraTransform(eye:)` in `HoloGeometry.swift`.

## Step 4: render both panels in one frame

`HoloRenderer` draws the same SceneKit scene twice per frame into one Metal drawable, once per panel, each with its own camera node and viewport:

1. Pass 1 clears the drawable and renders the first panel's viewport.
2. Pass 2 loads the result and renders the second panel's viewport.

Both passes share one 4x multisampled color buffer that resolves into the drawable. The renderer owns these buffers itself, because their contents have to survive between the two passes.

## Fighting latency

Any delay between moving your head and seeing the picture respond breaks the illusion: the object appears to swim. HoloFold attacks this in four places.

| Technique | Where | Effect |
|---|---|---|
| 60 fps capture | `HeadTracker.selectFastFormat` | Halves the age of the newest sample compared with 30 fps. |
| One Euro filter | `OneEuroFilter` | Heavy smoothing when the head is still (no jitter), little smoothing when it moves fast (little lag). |
| Velocity extrapolation | `HoloRenderer.targetEye` | Predicts the eye position 30 to 80 ms ahead using the filtered velocity, to cover capture and processing time. |
| 120 Hz rendering | `CADisableMinimumFrameDurationOnPhone` | The newest estimate reaches the screen sooner. |

## Depth cues

With no stereo, every other depth cue matters. The scene is designed around that:

- **A room behind the screen.** Five grid-lined walls extend up to 22 cm behind the glass. Far surfaces shift the most against the screen edges when you move, so the back wall is the strongest parallax signal in the picture. Grid cells are exactly 1 cm.
- **Things at many depths.** Floating orbs deep in the room, fish that swim from behind the glass to in front of it, snow that falls through the whole volume.
- **Shadows.** A spot light casts each object's shadow on the floor, pinning it to the ground.
- **Real scale.** One world unit is one centimeter, so sizes match the hand holding the phone.

## What it cannot do

- **No stereo.** Both eyes see the same picture, and your binocular vision correctly reports that the screen is flat. Closing one eye, or viewing through a camera, removes that conflict. This is why videos of displays like this look more impressive than the real thing.
- **One viewer.** The image is right only for the tracked eye.
- **Objects cannot leave the frustum.** Something floating in front of the glass is still clipped by the screen's edges, so objects that "pop out" must stay small or near the middle.
