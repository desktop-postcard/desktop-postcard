#!/bin/bash
# Updates the real app through its own Check for Updates on a macOS runner, twice:
#   1. the newest published release updates to this version
#   2. this version updates to a copy of itself with a higher build number
# The second is the only one that uses this version's own Sparkle to install.
#
# Usage: check.sh <this version's app> <the published release's app> <folder with Sparkle's tools>
# Env: KEYCHAIN and SIGNING_HASH (see sign.sh).
#
# Every copy is changed the same way before signing: it reads a feed on this Mac and trusts a
# throwaway key, so nothing is published and the real key isn't needed. The copies are signed with the
# Developer ID, like a release, but not notarized. Replaces /Applications/Desktop Postcard.app, so run
# it on a runner only.
#
# Not covered: the real feed address and key, the download from GitHub, Gatekeeper, an update that was
# already downloaded in the background, and whether a wrongly signed update is refused. The first
# update is skipped, and says so, when the newest release already has this build number.
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "Run this on a GitHub runner only: it replaces the installed app."; exit 1; }

THIS="$1" RELEASED="$2" SPARKLE_BIN="$3"
HERE=$(cd "$(dirname "$0")" && pwd)
NAME="Desktop Postcard"
INSTALLED="/Applications/$NAME.app"
PORT=8765
WORK=$(mktemp -d)
FEED="$WORK/feed"
mkdir -p "$FEED"
FAILED=0
SERVER=""
trap '[ -n "$SERVER" ] && { kill "$SERVER"; wait "$SERVER"; } 2>/dev/null; rm -rf "$WORK"' EXIT

pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }
stop() { echo "FAIL  $1"; exit 1; }
wait_for() { for _ in $(seq 1 "$1"); do eval "$2" && return 0; sleep 1; done; return 1; }
plist() { /usr/libexec/PlistBuddy -c "$1" "$2/Contents/Info.plist"; }
build_of() { plist "Print :CFBundleVersion" "$1" 2>/dev/null; }
label() { echo "$(plist "Print :CFBundleShortVersionString" "$1") ($(build_of "$1"))"; }
sparkle_of() {
  /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" \
    "$1/Contents/Frameworks/Sparkle.framework/Versions/B/Resources/Info.plist"
}
pid() { pgrep -x "$NAME" | head -1; }
ui() { osascript -e "tell application \"System Events\" to tell process \"$NAME\" to $1" 2>/dev/null; }

swiftc -O "$HERE/ax-press.swift" -o "$WORK/ax-press" || stop "could not build ax-press"
texts() { "$WORK/ax-press" "$NAME" --text 2>/dev/null; }

ACCOUNT="ci-update-test-${GITHUB_RUN_ID}-${GITHUB_RUN_ATTEMPT}"
"$SPARKLE_BIN/generate_keys" --account "$ACCOUNT" > /dev/null || stop "could not make a throwaway key"
"$SPARKLE_BIN/generate_keys" --account "$ACCOUNT" -x "$WORK/key" > /dev/null || stop "could not export the throwaway key"
PUBLIC_KEY=$("$SPARKLE_BIN/generate_keys" --account "$ACCOUNT" -p)

# Makes a signed copy that reads the feed on this Mac.
prepare() { # <app> <copy> [build number]
  mkdir -p "$(dirname "$2")"
  ditto "$1" "$2"
  rm -f "$2/Contents/CodeResources" # a release's notarization ticket; it no longer matches
  plist "Set :SUFeedURL http://localhost:$PORT/appcast.xml" "$2" || return 1
  plist "Set :SUPublicEDKey $PUBLIC_KEY" "$2" || return 1
  plist "Add :NSAppTransportSecurity dict" "$2" || return 1
  plist "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true" "$2" || return 1
  if [ -n "${3:-}" ]; then plist "Set :CFBundleVersion $3" "$2" || return 1; fi
  bash "$HERE/sign.sh" "$2"
}

publish() { # <app>
  local zip="$FEED/update-$(build_of "$1").zip" signature
  ditto -c -k --keepParent "$1" "$zip"
  signature=$("$SPARKLE_BIN/sign_update" --ed-key-file "$WORK/key" -p "$zip") || return 1
  cat > "$FEED/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>$NAME</title>
    <item>
      <title>Update test</title>
      <sparkle:version>$(build_of "$1")</sparkle:version>
      <sparkle:shortVersionString>$(plist "Print :CFBundleShortVersionString" "$1")</sparkle:shortVersionString>
      <description sparkle:format="markdown">Update test.</description>
      <enclosure url="http://localhost:$PORT/$(basename "$zip")" length="$(stat -f %z "$zip")" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
XML
}

# Clicking a status item through System Events waits until its menu closes, so it runs in the
# background while the menu item is clicked.
click_check_for_updates() {
  ui "click menu bar item 1 of menu bar 2" > /dev/null &
  local clicker=$!
  sleep 2
  ui 'click (first menu item of menu 1 of menu bar item 1 of menu bar 2 whose name starts with "Check for Updates" or name starts with "Update Available")' > /dev/null
  wait "$clicker" 2>/dev/null
}
offers_update() { texts | grep -qx "Install Update"; }

update() { # <what> <old app> <new app>
  local what="$1" old="$2" new="$3" old_pid new_build pressed
  new_build=$(build_of "$new")
  echo
  echo "== $what: $(label "$old") with Sparkle $(sparkle_of "$old"), to $(label "$new") with Sparkle $(sparkle_of "$new")"
  osascript -e "tell application \"$INSTALLED\" to quit" > /dev/null 2>&1
  wait_for 15 '[ -z "$(pid)" ]' || pkill -x "$NAME"
  rm -rf "$INSTALLED"
  ditto "$old" "$INSTALLED"
  publish "$new" || { fail "$what: could not sign the update"; return; }

  open "$INSTALLED"
  wait_for 30 '[ -n "$(pid)" ]' || { fail "$what: the old version did not start"; return; }
  sleep 10
  old_pid=$(pid)
  check "$what: the old version runs from Applications" '[ "$(ps -p "$old_pid" -o comm=)" = "$INSTALLED/Contents/MacOS/$NAME" ]'

  # The daily check may have found the update already; if not, ask for it like a person would.
  for _ in 1 2 3; do
    offers_update && break
    click_check_for_updates
    wait_for 20 offers_update && break
  done
  if offers_update; then
    pass "$what: Check for Updates offers the new version"
  else
    fail "$what: Check for Updates offers the new version"
    diagnose; return
  fi

  # Install Update downloads the update, replaces the app and opens it again. Sparkle shows Install and
  # Relaunch only for an update it had already downloaded.
  for _ in $(seq 1 180); do
    pressed=$("$WORK/ax-press" "$NAME" "Install Update" "Install and Relaunch" 2>/dev/null) && echo "      pressed $pressed"
    [ "$(build_of "$INSTALLED")" = "$new_build" ] && [ -n "$(pid)" ] && [ "$(pid)" != "$old_pid" ] && break
    sleep 1
  done
  check "$what: the app in Applications is the new version" '[ "$(build_of "$INSTALLED")" = "$new_build" ]'
  check "$what: it opened again by itself" '[ -n "$(pid)" ] && [ "$(pid)" != "$old_pid" ]'
  sleep 5
  check "$what: the new version keeps running" '[ -n "$(pid)" ] && [ "$(ps -p "$(pid)" -o comm=)" = "$INSTALLED/Contents/MacOS/$NAME" ]'
  check "$what: its signature is intact" 'codesign --verify --deep --strict "$INSTALLED" > /dev/null 2>&1'
  check "$what: it is exactly the published copy" 'diff -r "$INSTALLED" "$new" > /dev/null 2>&1'
  [ "$(build_of "$INSTALLED")" = "$new_build" ] || diagnose
}

# Shown only after a failure. Lines that name the signer are left out. The job also masks those names,
# but only whole ones, so never cut a line short: half a name would be printed.
diagnose() {
  echo "      installed: $(label "$INSTALLED" 2>/dev/null), running: $(pid)"
  echo "      windows:"; texts | sort -u | sed 's/^/        /' | head -40
  echo "      feed requests:"; tail -20 "$WORK/server.log" | sed 's/^/        /'
  echo "      Sparkle's log:"
  log show --last 6m --style compact --predicate 'subsystem BEGINSWITH "org.sparkle-project" OR process IN {"Autoupdate", "Updater", "Installer"} OR (process == "Desktop Postcard" AND eventMessage CONTAINS[c] "sparkle")' 2>/dev/null \
    | grep -v -i -E 'authority|teamidentifier|team id|developer id|subject\.' | tail -60 | sed 's/^/        /'
}

THIS_BUILD=$(build_of "$THIS")
prepare "$RELEASED" "$WORK/released/$NAME.app" || stop "could not prepare the published release"
prepare "$THIS" "$WORK/this/$NAME.app" || stop "could not prepare this version"
prepare "$THIS" "$WORK/next/$NAME.app" $((THIS_BUILD + 1)) || stop "could not prepare the next build"

python3 -m http.server "$PORT" --directory "$FEED" > "$WORK/server.log" 2>&1 &
SERVER=$!
touch "$FEED/ready"
wait_for 15 "curl -sf http://localhost:$PORT/ready > /dev/null" || stop "the local feed did not start"

if [ "$(build_of "$RELEASED")" -lt "$THIS_BUILD" ]; then
  update "Release to this version" "$WORK/released/$NAME.app" "$WORK/this/$NAME.app"
else
  echo "Skipped the release to this version: the build number, $THIS_BUILD, isn't higher than the release's."
fi
update "This version to the next" "$WORK/this/$NAME.app" "$WORK/next/$NAME.app"

osascript -e "tell application \"$INSTALLED\" to quit" > /dev/null 2>&1
echo
if [ $FAILED -eq 0 ]; then echo "All checks passed."; else echo "Some checks failed."; fi
exit $FAILED
