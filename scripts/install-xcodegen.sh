#!/bin/bash
# Installs XcodeGen on a GitHub runner at a pinned version, checked against its checksum, so the tool that
# makes the Xcode project can't change without a change here. For later steps too (GITHUB_PATH).
# To update: the newest release of yonaskolb/XcodeGen, and the SHA-256 GitHub shows for its xcodegen.zip.
#
#   bash scripts/install-xcodegen.sh
set -euo pipefail

VERSION=2.49.1
SHA256=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b

DIR="$RUNNER_TEMP/xcodegen-$VERSION"
mkdir -p "$DIR"
curl -fsSL --retry 3 -o "$DIR/xcodegen.zip" \
  "https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip"
echo "$SHA256  $DIR/xcodegen.zip" | shasum -a 256 -c -
ditto -x -k "$DIR/xcodegen.zip" "$DIR"
echo "$DIR/xcodegen/bin" >> "$GITHUB_PATH"
"$DIR/xcodegen/bin/xcodegen" --version
