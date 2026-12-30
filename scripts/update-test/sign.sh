#!/bin/bash
# Signs an app with the Developer ID the way release.yml does: Sparkle's helpers first, then the app.
#
# Usage: sign.sh <app>
# Env: KEYCHAIN and SIGNING_HASH, from the workflow's certificate step. Prints no signing details.
set -euo pipefail
APP="$1"
ENTITLEMENTS=$(mktemp)
trap 'rm -f "$ENTITLEMENTS"' EXIT

codesign -d --entitlements - --xml "$APP" > "$ENTITLEMENTS" 2>/dev/null
/usr/libexec/PlistBuddy -c "Delete :com.apple.security.get-task-allow" "$ENTITLEMENTS" > /dev/null 2>&1 || true
if grep -q '$(' "$ENTITLEMENTS" || ! grep -q app-sandbox "$ENTITLEMENTS"; then
  echo "Could not read the app's entitlements"
  exit 1
fi

sign() { codesign --force --options runtime --timestamp --keychain "$KEYCHAIN" -s "$SIGNING_HASH" "$@" > /dev/null 2>&1; }

# Autoupdate is a bare executable, so the find below misses it.
sign "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/Autoupdate" || { echo "Could not sign Autoupdate"; exit 1; }
find "$APP/Contents" -depth \( -name "*.framework" -o -name "*.dylib" -o -name "*.appex" \
  -o -name "*.xpc" -o -name "*.app" \) -print0 \
  | while IFS= read -r -d '' ITEM; do
      sign --preserve-metadata=entitlements "$ITEM" || { echo "Could not sign $(basename "$ITEM")"; exit 1; }
    done
sign --entitlements "$ENTITLEMENTS" "$APP" || { echo "Could not sign the app"; exit 1; }
codesign --verify --deep --strict "$APP" > /dev/null 2>&1 || { echo "Signature check failed"; exit 1; }
