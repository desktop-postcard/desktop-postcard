#!/bin/bash
# Packages the app into a drag-to-install disk image, styled like Cutout's: a white window with
# "Drag Desktop Postcard to Applications", the app on the left, an arrow, and an Applications
# shortcut on the right.
#
#   scripts/make-dmg.sh "<path>/Desktop Postcard.app" DesktopPostcard-<version>.dmg
#
# Needs macOS and Python 3.11 or later. dmgbuild (pinned in dmg/requirements.txt) is installed into a temporary
# virtual environment; it writes Finder's window layout directly, so no Finder scripting is
# needed on CI runners.
#
# Packaging only. Signing the app happens before this script, and signing, notarizing and
# stapling the DMG happen after it (release.yml).
set -euo pipefail

if [ $# -ne 2 ]; then
  echo "usage: $0 <app path> <output .dmg>" >&2
  exit 2
fi
APP="$1"
DMG="$2"
if [ ! -d "$APP" ]; then
  echo "App not found: $APP" >&2
  exit 1
fi
HERE="$(cd "$(dirname "$0")" && pwd)"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

python3 -m venv "$WORK/venv"
"$WORK/venv/bin/pip" install --quiet --disable-pip-version-check \
  --require-hashes --only-binary :all: -r "$HERE/dmg/requirements.txt"

swift "$HERE/dmg/background.swift" "$WORK"

# The app's own icon as the volume icon, once the app has one.
VOLUME_ICON=""
if [ -f "$APP/Contents/Resources/AppIcon.icns" ]; then
  VOLUME_ICON="$APP/Contents/Resources/AppIcon.icns"
fi

rm -f "$DMG"
# Disk image tools sometimes fail with "Resource busy" on CI runners; retry a few times.
for attempt in 1 2 3; do
  if "$WORK/venv/bin/dmgbuild" -s "$HERE/dmg/settings.py" \
      -D app="$APP" -D background="$WORK/background.png" -D volume_icon="$VOLUME_ICON" \
      "Desktop Postcard" "$DMG"; then
    break
  fi
  if [ "$attempt" -eq 3 ]; then
    echo "dmgbuild failed" >&2
    exit 1
  fi
  sleep $((attempt * 10))
done

hdiutil verify -quiet "$DMG"
echo "Created $DMG"
