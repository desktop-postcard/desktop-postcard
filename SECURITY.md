# Security

## Reporting a problem

If you find a security problem in Desktop Postcard, please report it privately: open the repository's **Security** tab and choose **Report a vulnerability**. Please don't open a public issue for it.

Include what you found, how to reproduce it, and which version of Desktop Postcard and macOS you used. You'll get an answer as soon as possible; a fix ships in the next release, and the release notes say what was fixed.

## What counts

Desktop Postcard is a menu bar app that downloads images and sets them as the wallpaper. These would be security problems:

- An image or a response from the image services makes Desktop Postcard run code, crash in a way someone could cause on purpose, or read or write files outside its own folder.
- Desktop Postcard sends data anywhere other than the Windows Spotlight and Bing image services and its update server, or sends them more than they need: the image services get the Mac's language and region, the update server only the IP address and the app name.
- Desktop Postcard writes anywhere other than its own folder and settings.

## Supported versions

Only the latest release gets fixes. Updating to it is the way to get them.

## Checking a download

The app and the disk image are signed with an Apple Developer ID and notarized by Apple, so macOS checks them when they open. To check the app yourself, run this in Terminal; it should say `accepted` and `source=Notarized Developer ID`:

```bash
spctl -a -vv "/Applications/Desktop Postcard.app"
```

There are also two ways to check that a download is the file the release workflow built. Put the version you downloaded in place of `2.2.1`.

**Checksum.** Each release lists the SHA-256 checksums of its disk image and zip in `SHA256SUMS.txt`. Compute your download's checksum and compare it with the line for that file:

```bash
shasum -a 256 DesktopPostcard-2.2.1.dmg
```

**Build provenance.** Both files also come with a signed record from GitHub that they were built by this repository's release workflow. With the [GitHub CLI](https://cli.github.com/) installed, check a file with:

```bash
gh attestation verify DesktopPostcard-2.2.1.dmg --repo desktop-postcard/desktop-postcard
```

## How Desktop Postcard limits the damage

- The app runs in the macOS App Sandbox with one permission, outgoing network connections, plus the exception Sparkle needs to reach its own installer. It can't read your files or reach anything else on your Mac.
- Updates are signed with an EdDSA key and checked against the public key built into the app, on top of Apple's Developer ID signature and notarization.
- It connects only over https: to the Windows Spotlight and Bing image services and the image links they return, once a day to desktoppostcard.com to check for updates, and to GitHub only to download one.
- It keeps the last few downloaded images in its own sandboxed folder and deletes older ones.
