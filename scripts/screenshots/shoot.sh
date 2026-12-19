#!/bin/bash
# Captures Desktop Postcard's screenshots in light and dark mode on a macOS runner (or any Mac you
# don't mind changing: it switches the appearance and the wallpaper, and quits the app).
#
# Usage: shoot.sh "<path to Desktop Postcard.app>" <out folder>
# Needs: a 1440 x 900 pt Retina main display (virtual-display.swift on CI), Screen Recording and
# Accessibility for the shell, and the stand-in wallpapers in Design/Screenshots/Wallpapers.
#
# Writes raw full-screen PNGs (2880 x 1800) named <scene>-<light|dark>.png, plus status-item.txt
# with the menu bar icon's position, which compose.swift uses to crop.
set -uo pipefail

APP="$1"
OUT="$2"
HERE="$(cd "$(dirname "$0")" && pwd)"
WALLPAPERS="${WALLPAPERS:-$HERE/../../Design/Screenshots/Wallpapers}"
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist")
PROCESS="Desktop Postcard"
mkdir -p "$OUT"

shot() { screencapture -x -D 1 -t png "$OUT/$1.png"; echo "captured $1"; }

quit_app() {
  osascript -e "tell application id \"$BUNDLE_ID\" to quit" 2>/dev/null
  for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -xq "$PROCESS" || return 0; sleep 0.5; done
  pkill -x "$PROCESS"; sleep 1
}

set_dark() {
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $1"
  sleep 2
}

# Clicking a status item through System Events waits until its menu closes, so run it in the
# background and carry on while the menu is open.
open_menu() {
  osascript -e "tell application \"System Events\" to tell process \"$PROCESS\" to click menu bar item 1 of menu bar 2" &
  sleep 2
}

close_menu() {
  osascript -e 'tell application "System Events" to key code 53'
  sleep 1
  wait 2>/dev/null
}

menu_item() {
  osascript <<EOF
tell application "System Events" to tell process "$PROCESS"
  $1 menu item "$2" of menu 1 of menu bar item 1 of menu bar 2
end tell
EOF
}

launch() {
  quit_app
  python3 "$HERE/seed.py" "$BUNDLE_ID" "$WALLPAPERS" "$1" || { echo "seeding failed"; exit 1; }
  open "$APP"
  sleep 8
}

# First run creates the sandbox container (it may download a real image; seeding replaces it).
open "$APP"; sleep 10

osascript -e "tell application \"System Events\" to tell process \"$PROCESS\" to get {position, size} of menu bar item 1 of menu bar 2" \
  > "$OUT/status-item.txt" || echo "could not read the status item position"
cat "$OUT/status-item.txt"

COUNT=$(python3 -c "import json,sys; print(len(json.load(open(sys.argv[1]))))" "$WALLPAPERS/items.json")
for theme in light dark; do
  # A different photo per scene where there are enough (light 0, 1, 2; dark 3, 4, 2).
  if [ "$theme" = dark ]; then set_dark true; a=3; b=4; else set_dark false; a=0; b=1; fi
  c=2
  a=$((a % COUNT)); b=$((b % COUNT)); c=$((c % COUNT))

  launch $a
  shot "desktop-$theme"
  open_menu
  shot "menu-$theme"
  close_menu

  launch $b
  open_menu
  menu_item click "Source" || true
  sleep 1.5
  shot "source-$theme"
  close_menu

  launch $c
  open_menu
  shot "menu2-$theme"
  close_menu
done

set_dark false
quit_app
ls -la "$OUT"
