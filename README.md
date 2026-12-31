# Desktop Postcard

A macOS menu bar app that sets your desktop wallpaper, on every display, to the daily image from Windows Spotlight or Bing.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="site/images/guide/menu-dark.webp">
  <img src="site/images/guide/menu-light.webp" width="720" alt="The Desktop Postcard menu open in the menu bar, showing the photo's title, place and copyright, then Today's Image, Choose Image, Source, Launch at Login, About, Check for Updates and Quit">
</picture>

- Requires macOS 15 or later on a Mac with Apple Silicon.
- Website, user guide and privacy policy: [desktoppostcard.com](https://desktoppostcard.com).
- Install with Homebrew: `brew install --cask desktop-postcard/tap/desktop-postcard`, or download the disk image from [Releases](https://github.com/desktop-postcard/desktop-postcard/releases).
- Checks for a new image each day and after the Mac wakes. **Source** picks whether that daily image comes from Spotlight or Bing.
- Bing combines the photos of 12 Bing regions into one stream with no repeats, about two new photos a day. The daily image is your region's photo of the day if your Mac is set to one of the 12, otherwise the US one; the other regions' photos are in **Choose Image**. Each photo's title and caption stay in its region's language.
- Bing marks each photo as allowed as wallpaper or not; the app skips the ones that aren't (rare), in every region, and shows the newest one that is.
- **Choose Image…** opens a window with the last two weeks of photos from both Spotlight and Bing, newest first, each with a preview, its title and where it came from (for Bing, the region). Click one to set it as the wallpaper; the one on your desktop has a check mark. The arrow keys and Return work too. Command-W closes the window. **Today's Image** goes back to the daily image.
- Previews are small copies kept on the Mac. Bing sends small previews; Spotlight only has full-size images, so each Spotlight photo is downloaded once (about 2 MB) to make its preview.
- Images are 4K (3840 × 2160). If your region isn't available, it falls back to US images.
- macOS only lets apps set the wallpaper for the visible Space, so the app sets it again when you switch Spaces, and macOS turns off "Show on all Spaces" for that display.
- **About** shows the version and build number, like "Version 2.0.0 (3)", with links to the user guide and the privacy policy.
- Updates itself: once a day it checks desktoppostcard.com for a new version and offers to install it. **Check for Updates** is in the menu. Only the IP address and the app name reach the update server: no ID and no system details. To update itself the app must be in your Applications folder; if it isn't, **Check for Updates** explains how to move it.
- Not affiliated with Microsoft. Spotlight images come from an undocumented Microsoft service that may change.

## Build

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
xcodegen generate
open DesktopPostcard.xcodeproj
```

Every push to `main` is also built by GitHub Actions; the unsigned app is attached to the run for one day as the `DesktopPostcard` (zip) and `DesktopPostcard-dmg` (disk image) artifacts.

The app updates itself with [Sparkle](https://sparkle-project.org). `AppUpdater.swift` builds an empty stand-in when Sparkle isn't in the project, for example in a fork that leaves the updater out. Debug builds never check for updates.

## Releases

Each release on GitHub has `DesktopPostcard-<version>.dmg` (open it and drag Desktop Postcard to Applications), the same app as `DesktopPostcard-<version>.zip`, and `SHA256SUMS.txt` with the checksums of both. The app and the disk image are signed with a Developer ID certificate and notarized by Apple, so they open without a Gatekeeper warning. Releases are made with `pwsh scripts/release.ps1`, and GitHub publishes one only after the owner approves it; the disk image comes from `scripts/make-dmg.sh`.

## Icons

The app icon is an Icon Composer file, `DesktopPostcard/AppIcon.icon`, so macOS 26 and later show it with their glass and depth effects, and Xcode also makes the classic icon for macOS 15. Building it needs Xcode 26 or later. The icon's layers, the GitHub avatar and the website's stamp logo (`Design/Stamp.svg`, and the site's icons `site/images/icon.svg` and `icon-32.png`) are all drawn by `scripts/icons.mjs`. To change them, edit the script and run it from the repository root:

```sh
npm install --no-save sharp
node scripts/icons.mjs
```

## Screenshots

The screenshots in this README and the website's guide (`site/images/guide`) are made by the `screenshots.yml` workflow on a macOS runner, in light and dark mode, with the project's own photos in `Design/Screenshots/Wallpapers` as the wallpapers. After a change to the menu, commit it and run this from the repository root; it records them again on the current branch and puts the new files in the checkout:

```sh
pwsh scripts/screenshots.ps1
```

## Tests

`DesktopPostcardTests` checks that saved Spotlight and Bing responses (in `DesktopPostcardTests/Fixtures`) are read correctly. Run them in Xcode with Product › Test, or:

```sh
xcodebuild test -project DesktopPostcard.xcodeproj -scheme DesktopPostcard -destination "platform=macOS"
```

GitHub Actions runs them on every push to `main` and every pull request (`tests.yml`). Every other day, `live-check.yml` also checks that the real Spotlight and Bing services still answer the way the app expects (`scripts/check-services.mjs`), since the Spotlight service is undocumented and may change. `sparkle-advisories.yml` checks Sparkle's security advisories on the same days, against the Sparkle version in `project.yml` and in the newest release (`scripts/check-sparkle-advisories.mjs`, which has a list for advisories that don't affect the app).
## Updates

Each release's `release.yml` run signs the zip with the Sparkle EdDSA key and attaches `appcast.xml` (one item, the CHANGELOG section as release notes) to the release; the website serves it at `https://desktoppostcard.com/appcast.xml`.

One-time setup, on any computer with OpenSSL (Git for Windows includes it). No Mac is needed, and the private key never has to be on one:

1. Make an Ed25519 key: `openssl genpkey -algorithm ed25519 -outform DER -out key.der`.
2. The public key is the last 32 bytes of `openssl pkey -inform DER -in key.der -pubout -outform DER`, in Base64. Put it in `SPARKLE_PUBLIC_KEY` in `project.yml`. Releases fail without it.
3. The private key is the last 32 bytes of `key.der`, in Base64 (the same format as Sparkle's `generate_keys -x`). Set it as the repository secret `SPARKLE_PRIVATE_KEY` straight from a file (`gh secret set SPARKLE_PRIVATE_KEY < file`), keep a backup in your password manager, and delete both files. Without this key no update can reach apps already installed. Every build checks that the secret matches the public key.

## Website

The website is `site/`, plus pages made from `docs/user-guide.md`, `docs/privacy.md` and `docs/support.md` on `main`: a change to them goes live when it's pushed, so describe a new feature in the guide when its release is out. The download link, the version and the update feed come from the newest release. `.github/workflows/website.yml` builds it with `scripts/build-site.mjs` and publishes it with GitHub Pages, with the newest release's `appcast.xml` at the site root. A release rebuilds it once `appcast.yml` has attached the feed; if that job fails, attach the feed and run Website by hand. To preview it locally (needs Node.js):

```sh
npm ci
node scripts/build-site.mjs _site 0.1.0
npx http-server _site
```

## Privacy

Desktop Postcard collects nothing about you: no account, no analytics, no ads. It goes online only for the photos (Microsoft's Spotlight and Bing services) and for its own updates. The [privacy policy](docs/privacy.md) has the details.

## Help and contributing

Questions, bug reports and ideas go to [GitHub Issues](https://github.com/desktop-postcard/desktop-postcard/issues); there's no support email. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to report a bug and when a pull request is welcome. Security problems are reported privately, as [SECURITY.md](SECURITY.md) explains.

## License

Desktop Postcard's code is under the [MIT license](LICENSE). The wallpaper images are not part of it: they come from Microsoft's services and belong to their owners, credited in the menu. The photos in the screenshots are the project's own. If Microsoft or a photo's owner asks, Desktop Postcard will remove a source or a photo.
