#!/bin/bash
# Snapshot the working tree (and the last device build, if there is one) into
# backups/<timestamp>-<label>/ so a known-good version can be reinstalled fast.
#
# Usage: scripts/backup.sh <label>        e.g. scripts/backup.sh v4-music
set -euo pipefail
cd "$(dirname "$0")/.."

label="${1:-snapshot}"
dir="backups/$(date +%Y%m%d-%H%M%S)-$label"
mkdir -p "$dir"

items=()
for item in project.yml HoloFold HoloFoldTests Config scripts HoloFold.xcodeproj; do
    [ -e "$item" ] && items+=("$item")
done
zip -rq "$dir/source.zip" "${items[@]}" -x "*.DS_Store" "*/xcuserdata/*"
unzip -tq "$dir/source.zip" > /dev/null

app="build/device/Build/Products/Debug-iphoneos/HoloFold.app"
if [ -d "$app" ]; then
    ditto "$app" "$dir/HoloFold.app"
fi

echo "$dir"
