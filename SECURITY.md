# Security Policy

## Supported versions

Security fixes are applied to the latest release and to the `main` branch.

## Reporting a vulnerability

Please **do not open a public issue** for security problems.

Use GitHub's private reporting instead: open the repository's **Security** tab and choose **Report a vulnerability**. Include what you found, how to reproduce it, and the device and iOS version.

You should get a reply within a week. Once a fix is released, the report is credited in the changelog unless you prefer to stay anonymous.

## Scope

HoloFold is an offline app. The areas most relevant to security and privacy are:

- **Camera data.** Frames are used only for on-device eye tracking and must never be stored or transmitted. Any path by which camera data could persist or leave the device is a vulnerability.
- **Imported models.** `.usdz` files chosen by the user are parsed by the system's SceneKit and Model I/O frameworks. Crashes or memory-safety problems reachable through HoloFold's own handling of an imported file are in scope; bugs inside Apple's frameworks should be reported to Apple.
- **Network.** The app makes no network requests. Any unexpected network activity is a bug.
