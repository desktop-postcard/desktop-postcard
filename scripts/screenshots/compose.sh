#!/bin/bash
# Turns shoot.sh's raw 2880 x 1800 captures into the files the repo uses:
#   site/images/guide/{menu,source}-{light,dark}.webp  top-right corner around the menu, 1440 x 900
#                                                      (720 x 450 pt at 2x): user guide and README
#
# Usage: compose.sh <raw folder> <repo root>
# (needs sips and cwebp: brew install webp)
set -euo pipefail

RAW="$1"
ROOT="$2"
GUIDE="$ROOT/site/images/guide"
mkdir -p "$GUIDE"
TMP=$(mktemp -d)

# The menu hangs from the right end of the menu bar, so a fixed top-right crop holds it and the
# Source submenu (about 460 pt wide together) with some wallpaper around them.
crop_corner() { # <in.png> <out.webp>
  sips -c 900 1440 --cropOffset 0 1440 "$1" --out "$TMP/crop.png" >/dev/null
  cwebp -quiet -q 86 -m 6 -metadata none "$TMP/crop.png" -o "$2"
}

for theme in light dark; do
  crop_corner "$RAW/menu-$theme.png" "$GUIDE/menu-$theme.webp"
  crop_corner "$RAW/source-$theme.png" "$GUIDE/source-$theme.webp"
done

rm -rf "$TMP"
sips -g pixelWidth -g pixelHeight "$GUIDE"/*.webp 2>/dev/null | paste - - - || true
ls -la "$GUIDE"
