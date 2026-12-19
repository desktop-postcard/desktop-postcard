#!/bin/bash
# Writes the Sparkle update feed (appcast.xml) for one release.
#
#   scripts/appcast.sh <version> <app zip> <sign_update> <out.xml>
#
# Env: SPARKLE_PRIVATE_KEY (exported with Sparkle's generate_keys -x; read from
# stdin by sign_update, never printed) and SPARKLE_PUBLIC_KEY (the key in
# project.yml). The signature is checked against SPARKLE_PUBLIC_KEY with OpenSSL,
# so a release can't go out signed with a key the app doesn't trust.
#
# The feed has a single item, the latest version: Sparkle only needs that.
# Release notes are the version's CHANGELOG.md section, shown as Markdown.
set -euo pipefail

VERSION="$1" ZIP="$2" SIGN_UPDATE="$3" OUT="$4"
: "${SPARKLE_PRIVATE_KEY:?}" "${SPARKLE_PUBLIC_KEY:?}"
REPO="${GITHUB_REPOSITORY:-desktop-postcard/desktop-postcard}"
BUILD=$(sed -n 's/.*CURRENT_PROJECT_VERSION: "\(.*\)"/\1/p' project.yml | head -1)
MIN_OS=$(sed -n 's/.*macOS: "\(.*\)"/\1/p' project.yml | head -1)
URL="https://github.com/$REPO/releases/download/v$VERSION/$(basename "$ZIP")"
[ -n "$BUILD" ] && [ -n "$MIN_OS" ] || { echo "Can't read versions from project.yml"; exit 1; }

NOTES=$(awk -v v="## $VERSION" '$0==v {on=1; next} /^## / {on=0} on' CHANGELOG.md)
[ -n "$NOTES" ] || { echo "CHANGELOG.md has no '## $VERSION' section"; exit 1; }
case "$NOTES" in *"]]>"*) echo "Release notes can't contain ]]>"; exit 1 ;; esac

SIG=$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN_UPDATE" --ed-key-file - -p "$ZIP")
LENGTH=$(stat -f %z "$ZIP")

# Ed25519 public key as DER: fixed SubjectPublicKeyInfo prefix + the 32 key bytes.
OPENSSL="$(brew --prefix openssl@3)/bin/openssl"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
{ printf '\x30\x2a\x30\x05\x06\x03\x2b\x65\x70\x03\x21\x00'; printf '%s' "$SPARKLE_PUBLIC_KEY" | base64 -D; } > "$TMP/pub.der"
[ "$(stat -f %z "$TMP/pub.der")" = 44 ] || { echo "SPARKLE_PUBLIC_KEY is not a 32-byte Ed25519 key"; exit 1; }
printf '%s' "$SIG" | base64 -D > "$TMP/sig"
if ! "$OPENSSL" pkeyutl -verify -pubin -keyform DER -inkey "$TMP/pub.der" -rawin \
    -in "$ZIP" -sigfile "$TMP/sig" > /dev/null; then
    echo "The update signature doesn't match the public key in project.yml (wrong SPARKLE_PRIVATE_KEY?)"
    exit 1
fi

cat > "$OUT" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Desktop Postcard</title>
    <link>https://desktoppostcard.com/appcast.xml</link>
    <item>
      <title>$VERSION</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MIN_OS</sparkle:minimumSystemVersion>
      <description sparkle:format="markdown"><![CDATA[
$NOTES
]]></description>
      <enclosure url="$URL" length="$LENGTH" type="application/octet-stream" sparkle:edSignature="$SIG"/>
    </item>
  </channel>
</rss>
EOF
echo "Wrote $OUT for $VERSION (build $BUILD)"
