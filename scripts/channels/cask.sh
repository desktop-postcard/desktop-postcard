#!/usr/bin/env bash
# Writes the Homebrew cask for a published release.
#   scripts/channels/cask.sh 1.0.0 <out folder>
# → <out>/desktop-postcard.rb (Casks/desktop-postcard.rb in desktop-postcard/homebrew-tap).
#
# Run from a checkout of the release tag: the bundle ID, and whether the app updates itself (Sparkle's
# SUFeedURL), come from project.yml. The download is the release's DMG if it has one, else its zip; its
# SHA-256 is computed from the file itself and checked against GitHub's own digest of it.
# Publishes nothing; .github/workflows/channels.yml does that. Needs gh with GH_TOKEN set.
set -euo pipefail

REPO=desktop-postcard/desktop-postcard
version=${1:-}
out=${2:-}
if ! [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || [ -z "$out" ]; then
  echo "usage: scripts/channels/cask.sh <x.y.z> <out folder>" >&2
  exit 1
fi

checkout_version=$(sed -n 's/.*MARKETING_VERSION: "\(.*\)"/\1/p' project.yml | head -n 1)
if [ "$checkout_version" != "$version" ]; then
  echo "project.yml here is version $checkout_version, not $version: check out v$version first" >&2
  exit 1
fi
bundle_id=$(sed -n 's/^ *PRODUCT_BUNDLE_IDENTIFIER: *"\{0,1\}\([^"]*\)"\{0,1\} *$/\1/p' project.yml | head -n 1)
if [ -z "$bundle_id" ]; then echo "No PRODUCT_BUNDLE_IDENTIFIER in project.yml" >&2; exit 1; fi

# "<name> <digest>" for each file of the release
assets=$(gh api "repos/$REPO/releases/tags/v$version" --jq '.assets[] | "\(.name) \(.digest // "")"')
file=
for candidate in "DesktopPostcard-$version.dmg" "DesktopPostcard-$version.zip"; do
  if grep -q "^$candidate " <<< "$assets"; then file=$candidate; break; fi
done
if [ -z "$file" ]; then echo "Release v$version has no DesktopPostcard-$version.dmg or .zip" >&2; exit 1; fi
ext=${file##*.}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
gh release download "v$version" -R "$REPO" --pattern "$file" --dir "$tmp"
if command -v sha256sum > /dev/null; then sha=$(sha256sum "$tmp/$file" | cut -d ' ' -f 1)
else sha=$(shasum -a 256 "$tmp/$file" | cut -d ' ' -f 1); fi
digest=$(grep "^$file " <<< "$assets" | cut -d ' ' -f 2)
if [ -n "$digest" ] && [ "$digest" != "sha256:$sha" ]; then
  echo "$file: the downloaded file's SHA-256 and GitHub's digest differ" >&2
  exit 1
fi

# With Sparkle the app updates itself, so brew upgrade leaves it alone.
auto_updates=
if grep -Eq '^ +SUFeedURL:' project.yml; then auto_updates=$'  auto_updates true\n'; fi

mkdir -p "$out"
cat > "$out/desktop-postcard.rb" <<EOF
cask "desktop-postcard" do
  version "$version"
  sha256 "$sha"

  url "https://github.com/$REPO/releases/download/v#{version}/DesktopPostcard-#{version}.$ext",
      verified: "github.com/$REPO/"
  name "Desktop Postcard"
  desc "Sets the daily Windows Spotlight or Bing image as the wallpaper"
  homepage "https://desktoppostcard.com/"

  livecheck do
    url :url
    strategy :github_latest
  end

${auto_updates}  depends_on macos: ">= :sequoia"

  app "Desktop Postcard.app"

  uninstall quit: "$bundle_id"

  zap trash: [
    "~/Library/Application Scripts/$bundle_id",
    "~/Library/Containers/$bundle_id",
  ]
end
EOF

echo "Wrote the cask for $version ($file) to $out/desktop-postcard.rb"
