#!/bin/bash
# Drives Choose Image in the real app on a macOS runner (or a Mac you don't mind changing: it sets
# the wallpaper and quits the app) and checks what a person would notice.
#
# Usage: check.sh "<path to Desktop Postcard.app>" <out folder>
# Needs: a main display (virtual-display.swift on CI), Screen Recording and Accessibility for the
# shell, and internet access (the picker loads real Spotlight and Bing photos).
#
# Writes a screenshot per step to <out folder> and prints PASS or FAIL per check. Exits 1 if any
# check failed. The screenshots show real Microsoft photos: keep them as short-lived run
# downloads, never commit them.
set -uo pipefail

APP="$1"
OUT="$2"
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist")
PROCESS="Desktop Postcard"
WINDOW="Choose Image"
THUMBNAILS="$HOME/Library/Containers/$BUNDLE_ID/Data/Library/Application Support/Desktop Postcard/Thumbnails"
mkdir -p "$OUT"
# Reads what macOS reports about the app: its window text and whether it has a Dock icon.
AX_TEXT="$OUT/../ax-text"
swiftc -O "$(dirname "$0")/ax-text.swift" -o "$AX_TEXT" || { echo "FAIL  could not build ax-text"; exit 1; }
FAILED=0
STEP=0

shot() { STEP=$((STEP + 1)); screencapture -x -D 1 -t png "$OUT/$(printf %02d $STEP)-$1.png"; }
pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

ui() { osascript -e "tell application \"System Events\" to tell process \"$PROCESS\" to $1" 2>/dev/null; }
wallpapers() { osascript -e 'tell application "System Events" to get picture of every desktop' 2>/dev/null; }
# "Foreground" while the app has a Dock icon, "UIElement" as a menu bar app. Read from the app's
# activation policy: lsappinfo stopped reporting it on macOS 27.
app_type() { "$AX_TEXT" "$PROCESS" --policy 2>/dev/null; }
window_open() { [ "$(ui "count (windows whose name is \"$WINDOW\")")" = "1" ]; }

wait_for() { # <seconds> <condition>
  for _ in $(seq 1 "$1"); do eval "$2" && return 0; sleep 1; done
  return 1
}

# Clicking a status item through System Events waits until its menu closes, so it runs in the
# background while the menu item is clicked.
open_picker() {
  ui "click menu bar item 1 of menu bar 2" &
  sleep 2
  ui "click menu item \"Choose Image…\" of menu 1 of menu bar item 1 of menu bar 2"
  wait 2>/dev/null
  wait_for 15 window_open
}

window_size() { ui "get size of window \"$WINDOW\"" | tr -d ' '; }

big_enough() { # <"w,h"> : at least the window's minimum, 480 x 360 points of content
  local w=${1%,*} h=${1#*,}
  [ -n "$w" ] && [ "$w" -ge 480 ] && [ "$h" -ge 380 ]
}

# --- Start ---------------------------------------------------------------------------------------

open "$APP"
wait_for 20 "pgrep -xq \"$PROCESS\"" || { echo "FAIL  the app did not start"; exit 1; }
sleep 10  # the daily check sets the first wallpaper
shot started
check "runs as a menu bar app (no Dock icon) at first" '[ "$(app_type)" = UIElement ]'
echo "      app type: $(app_type)"

# --- Opening -------------------------------------------------------------------------------------

if open_picker; then pass "Choose Image… opens the window"; else fail "Choose Image… opens the window"; fi
shot opened
SIZE=$(window_size)
echo "      window size: $SIZE"
check "the window opens at a usable size, not tiny" 'big_enough "$SIZE"'
check "the app has a Dock icon while the window is open" '[ "$(app_type)" = Foreground ]'
echo "      app type: $(app_type)"

# --- Photos --------------------------------------------------------------------------------------

# Every piece of text macOS's accessibility reports in the window, one per line. SwiftUI's grid
# doesn't map cleanly to buttons, so checks look for text in it rather than for particular elements.
contents() { "$AX_TEXT" "$PROCESS" "$WINDOW" 2>/dev/null; }
has_photos() { contents | grep -Eq "Windows Spotlight|Bing, "; }
check "photos appear in the window" 'wait_for 60 has_photos'
has_previews() { [ "$(ls "$THUMBNAILS" 2>/dev/null | wc -l)" -gt 0 ]; }
check "previews are made" 'wait_for 60 has_previews'
sleep 5
shot photos
echo "      previews saved: $(ls "$THUMBNAILS" 2>/dev/null | wc -l | tr -d ' ')"
contents | sort -u > "$OUT/accessibility.txt"
echo "      accessibility: $(wc -l < "$OUT/accessibility.txt" | tr -d ' ') entries saved"
check "no tile is titled \"Info\" (Bing's worldwide placeholder)" '[ -s "$OUT/accessibility.txt" ] && ! grep -qx "Info" "$OUT/accessibility.txt"'

# --- Choosing a photo ----------------------------------------------------------------------------

# Clicks the photo in the first row's column 0, 1 or 2, by its position in the window: the grid is
# 20 pt in from the content's edge, tiles about 240 pt wide and 259 pt apart, previews 135 pt tall.
click_tile() { # <column>
  local pos x y
  pos=$(ui "get position of window \"$WINDOW\"" | tr -d ' ')
  x=$(( ${pos%,*} + 20 + 120 + $1 * 259 ))
  y=$(( ${pos#*,} + 28 + 20 + 68 ))
  ui "click at {$x, $y}" >/dev/null
}

BEFORE=$(wallpapers)
CHANGED=1
for column in 1 2 0; do
  ui "set frontmost to true"
  click_tile $column
  if wait_for 45 '[ "$(wallpapers)" != "$BEFORE" ]'; then
    CHANGED=0
    echo "      chose the photo in column $column"
    break
  fi
done
sleep 3
shot chosen
check "clicking a photo sets it as the wallpaper" '[ $CHANGED -eq 0 ]'
check "the chosen photo is labeled \"Current wallpaper\"" 'wait_for 10 "contents | grep -qi \"current wallpaper\""'

# --- Keyboard ------------------------------------------------------------------------------------

# Tab, then an arrow key, then Return. The arrows start at the photo just set, so one step to the
# right is another photo, or one step left if it's the last. If nothing changes, Tab again: the
# click may already have put the focus on the photos, and then the first Tab moves it away.
BEFORE=$(wallpapers)
CHANGED=1
ui "set frontmost to true"
sleep 1
for keys in "48 124" "123" "48 124" "123"; do # Tab and right, left, and both again
  for key in $keys; do
    ui "key code $key"
    sleep 1
  done
  shot keyboard
  ui "key code 36"
  if wait_for 20 '[ "$(wallpapers)" != "$BEFORE" ]'; then
    CHANGED=0
    echo "      worked with key codes $keys, then Return"
    break
  fi
done
check "the arrow keys and Return set another photo as the wallpaper" '[ $CHANGED -eq 0 ]'

# --- Closing -------------------------------------------------------------------------------------

ui "set frontmost to true"
sleep 1
ui "keystroke \"w\" using command down"
check "Command-W closes the window" 'wait_for 10 "! window_open"'
sleep 2
shot closed
check "the Dock icon goes away after closing" 'wait_for 10 "[ \"\$(app_type)\" = UIElement ]"'
echo "      app type: $(app_type)"

# --- About ---------------------------------------------------------------------------------------

ui "click menu bar item 1 of menu bar 2" &
sleep 2
ui "click menu item \"About\" of menu 1 of menu bar item 1 of menu bar 2"
wait 2>/dev/null
about_text() { "$AX_TEXT" "$PROCESS" --all 2>/dev/null; }
check "About shows the version" 'wait_for 10 "about_text | grep -q \"Version \""'
check "About links to the user guide and the privacy policy" 'about_text | grep -q "User Guide" && about_text | grep -q "Privacy Policy"'
shot about
# Clicks a link in About with the mouse, up to three times: a click can be lost while a window comes
# to the front. Passes once a browser has that page open.
opens_page() { # <link text> <address>
  "$AX_TEXT" --pages | grep -qxF "$2" && { echo "      $2 was already open"; return 1; }
  for _ in 1 2 3; do
    ui "set frontmost to true"
    sleep 1
    "$AX_TEXT" "$PROCESS" --click "$1" | sed 's/^/      /'
    wait_for 20 "\"$AX_TEXT\" --pages | grep -qxF \"$2\"" && return 0
  done
  echo "      pages open: $("$AX_TEXT" --pages | sort -u | tr '\n' ' ')"
  return 1
}
check "User Guide in About opens the guide in the browser" 'opens_page "User Guide" "https://desktoppostcard.com/guide/"'
shot about-guide
check "Privacy Policy in About opens the policy in the browser" 'opens_page "Privacy Policy" "https://desktoppostcard.com/privacy/"'
shot about-privacy
ui "set frontmost to true"
ui "keystroke \"w\" using command down"
sleep 2

# --- Opening again -------------------------------------------------------------------------------

if open_picker; then pass "the window opens again"; else fail "the window opens again"; fi
SIZE=$(window_size)
echo "      window size: $SIZE"
check "it opens again at a usable size" 'big_enough "$SIZE"'
sleep 5
shot reopened

osascript -e "tell application id \"$BUNDLE_ID\" to quit" 2>/dev/null
sleep 3

# --- Cookies -------------------------------------------------------------------------------------
# By now the app has asked Bing and Spotlight for photos. It turns cookies off, so no cookie may be
# stored in its container. URLSession keeps cookies in a .binarycookies file, or in the cookies table
# of HTTPStorages' database (which also holds harmless data such as which sites need HTTPS).
LIBRARY="$HOME/Library/Containers/$BUNDLE_ID/Data/Library"
COOKIES=0
while IFS= read -r -d '' FILE; do
  echo "      $FILE"
  case "$FILE" in
    *.binarycookies) grep -qail -e bing -e microsoft "$FILE" && COOKIES=1 ;;
    *.sqlite)
      for TABLE in $(sqlite3 "$FILE" .tables 2>/dev/null); do
        ROWS=$(sqlite3 "$FILE" "SELECT count(*) FROM $TABLE" 2>/dev/null)
        echo "        table $TABLE: $ROWS rows"
        case "$TABLE" in
          *[Cc]ookie*) [ "${ROWS:-0}" -gt 0 ] && { sqlite3 "$FILE" "SELECT * FROM $TABLE LIMIT 5" | cut -c1-120; COOKIES=1; } ;;
          *) sqlite3 "$FILE" "SELECT * FROM $TABLE LIMIT 5" 2>/dev/null | grep -ai -e bing -e microsoft | cut -c1-120 | sed 's/^/          /' ;;
        esac
      done ;;
    *-wal) # changes not yet written into the database; show what mentions Bing or Microsoft
      strings -a "$FILE" | grep -i -e bing -e microsoft | sort -u | head -20 | cut -c1-120 | sed 's/^/        /'
      strings -a "$FILE" | grep -qi -e 'set-cookie' -e 'MUID' && COOKIES=1 ;;
  esac
done < <(find "$LIBRARY/HTTPStorages" "$LIBRARY/Cookies" -type f -print0 2>/dev/null)
check "no cookies are stored" '[ $COOKIES -eq 0 ]'

ls -la "$OUT"
if [ $FAILED -eq 0 ]; then echo "All checks passed."; else echo "Some checks failed."; fi
exit $FAILED
