#!/bin/bash
# Roll back to a snapshot made by backup.sh: snapshots the current state first,
# restores the sources, then reinstalls the saved build on the device.
#
# Usage: scripts/rollback.sh backups/<snapshot-dir>
# The device comes from $HOLOFOLD_DEVICE or scripts/local.env.
set -euo pipefail
cd "$(dirname "$0")/.."

dir="${1:?usage: scripts/rollback.sh backups/<snapshot-dir>}"
[ -f "$dir/source.zip" ] || { echo "error: $dir/source.zip not found" >&2; exit 1; }
[ -f scripts/local.env ] && source scripts/local.env

echo "Saved current state to: $(scripts/backup.sh before-rollback)"

# Restore sources. The scripts themselves are left alone so this one is not
# replaced while it is running.
rm -rf HoloFold HoloFoldTests HoloFold.xcodeproj
unzip -q -o "$dir/source.zip" -x "scripts/*"
echo "Sources restored from $dir"

if [ ! -d "$dir/HoloFold.app" ]; then
    echo "This snapshot has no saved build; rebuild and install it yourself."
elif [ -z "${HOLOFOLD_DEVICE:-}" ]; then
    echo "HOLOFOLD_DEVICE is not set; skipping reinstall (see scripts/local.env.example)."
else
    xcrun devicectl device install app --device "$HOLOFOLD_DEVICE" "$dir/HoloFold.app"
    echo "Reinstalled the saved build on the device."
fi
