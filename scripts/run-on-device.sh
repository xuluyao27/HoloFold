#!/bin/bash
# Build HoloFold for a connected iPhone, install it and launch it.
#
# Usage: scripts/run-on-device.sh
# The device comes from $HOLOFOLD_DEVICE or scripts/local.env
# (list devices with `xcrun devicectl list devices`).
# Signing uses the team and bundle ID prefix from Config/Local.xcconfig.
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f scripts/local.env ] && source scripts/local.env
: "${HOLOFOLD_DEVICE:?set HOLOFOLD_DEVICE or create scripts/local.env (see scripts/local.env.example)}"

xcodegen generate --quiet
mkdir -p build
xcodebuild -project HoloFold.xcodeproj -scheme HoloFold -configuration Debug \
    -destination "id=$HOLOFOLD_DEVICE" -derivedDataPath build/device \
    -allowProvisioningUpdates build > build/device-build.log 2>&1 \
    || { tail -n 30 build/device-build.log >&2; echo "Build failed; full log: build/device-build.log" >&2; exit 1; }

app="build/device/Build/Products/Debug-iphoneos/HoloFold.app"
bundle_id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$app/Info.plist")
xcrun devicectl device install app --device "$HOLOFOLD_DEVICE" "$app"
xcrun devicectl device process launch --device "$HOLOFOLD_DEVICE" --terminate-existing "$bundle_id"
