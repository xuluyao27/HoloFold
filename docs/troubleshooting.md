# Troubleshooting

- [Building](#building)
- [Running on a device](#running-on-a-device)
- [The 3D effect](#the-3d-effect)
- [Eye tracking](#eye-tracking)
- [Sound](#sound)
- [Simulator](#simulator)

## Building

**There is no `HoloFold.xcodeproj`.**
It is generated. Install XcodeGen (`brew install xcodegen`) and run `xcodegen generate` in the repository root.

**A file I added does not show up in Xcode, or "Cannot find X in scope".**
Run `xcodegen generate` again. The project file is rebuilt from the folder contents.

**"No such module" or API errors about `UIHingeInteraction` or `reservedRegions`.**
These APIs need the iOS 27.1 SDK or later. Use Xcode 27.2 or newer.

## Running on a device

**The phone does not appear in Xcode, or Xcode says Developer Mode is disabled.**
On the phone, open Settings > Privacy & Security > Developer Mode, turn it on, restart and confirm the prompt after the restart. The option only appears after the phone has been connected to a Mac running Xcode at least once.

**"No Accounts" or "No profiles for … were found".**
Sign in to Xcode with your Apple ID (Xcode > Settings > Accounts), then set `DEVELOPMENT_TEAM` in `Config/Local.xcconfig` and run `xcodegen generate`. A free Apple ID is enough.

**"Failed to register bundle identifier".**
Bundle IDs are global. Set `BUNDLE_ID_PREFIX` in `Config/Local.xcconfig` to something unique to you, for example `com.yourname`, and regenerate the project.

**The app installs but will not open: "Untrusted Developer".**
With a free account, trust your certificate once on the phone: Settings > General > VPN & Device Management.

**The app stops launching after a week.**
Apps signed with a free account expire after 7 days. Build and install again.

## The 3D effect

**It just looks like a flat picture that moves a bit.**
Work through this list:

1. **Check that tracking is on.** The status row must say *Tracking Eyes* with a distance. *Manual View* or *Looking for Face…* means the picture is not following you.
2. **Close one eye.** With both eyes open your stereo vision tells you the screen is flat. This is a limit of every single-image display, not a bug.
3. **Move your head, slowly, by 10 to 20 cm.** The effect is motion parallax. A still head sees a still picture.
4. **Fold to 90°–120° and use the Tabletop placement** on a table. The floor-and-wall arrangement gives the widest range of viewing angles.
5. **Turn the Grid on** and choose a scene with depth, such as Aquarium or Snow.
6. **Match the placement to how you hold the phone.** If the object looks sheared or leans over, the app is probably assuming the wrong stance. Pick Tabletop or Handheld by hand, and try *Swap Floor*.

**The object slides the wrong way when I move.**
Open *Tracking Calibration* and switch the left/right toggle.

**The object swims or lags behind my head.**
Some lag is unavoidable; the app predicts ahead to hide it. Good lighting helps: in dim light the camera may lower its frame rate and the pupil detection gets noisier.

**The perspective looks too strong or too weak.**
Adjust *Distance Scale* under *Tracking Calibration* until the displayed distance matches a ruler measurement from the screen to your eyes.

## Eye tracking

**The status says *Camera Not Allowed*.**
Allow camera access in Settings > Apps > HoloFold.

**The status stays on *Looking for Face…*.**
Make sure your whole face is in view of the inner front camera, not covered by a hand, and reasonably lit. Glasses are fine; masks and strong backlight are not. It was tuned for a viewing distance of roughly 30 to 50 cm.

**The picture jitters when I hold still.**
This usually means low light. Add light in front of your face.

## Sound

**No music.**
Check that the speaker icon in the control panel is not muted and that the volume is up. Music follows the scene, and pauses when the app goes to the background.

## Simulator

**The picture does not react to me.**
The simulator has no camera. Drag to orbit, pinch to zoom, double-tap to reset, or turn on *Auto Sway*.

**`xcrun simctl io booted screenshot` captures the wrong screen.**
The Duo simulator has several displays. Pass the display explicitly; the inner one is `--display=3` in Xcode 27.2.

**The fold is in the wrong place or missing.**
Use the simulator's posture controls to half-open the device. A fully open device reports a hinge angle of 180° and the scene becomes a single flat window.

---

Still stuck? [Open an issue](https://github.com/xuluyao27/HoloFold/issues/new/choose) with your device, iOS version, hinge angle, placement, and a screenshot of the control panel.
