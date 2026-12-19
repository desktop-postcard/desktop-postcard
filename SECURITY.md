# Security

## Reporting a problem

If you find a security problem in Desktop Postcard, please report it privately: open the repository's **Security** tab and choose **Report a vulnerability**. Please don't open a public issue for it.

Include what you found, how to reproduce it, and which version of Desktop Postcard and macOS you used. You'll get an answer as soon as possible; a fix ships in the next release, and the release notes say what was fixed.

## What counts

Desktop Postcard is a small menu bar app that downloads images and sets them as the wallpaper. These would be security problems:

- An image or a response from the image services makes Desktop Postcard run code, crash in a way someone could cause on purpose, or read or write files outside its own folder.
- Desktop Postcard sends data anywhere other than the Windows Spotlight and Bing image services and its update server, or sends them more than they need: the image services get the Mac's language and region, the update server only the IP address and the app name.
- Desktop Postcard writes anywhere other than its own folder and settings.

## Supported versions

Only the latest release gets fixes. Updating to it is the way to get them.

## How Desktop Postcard limits the damage

- The app runs in the macOS App Sandbox with one permission, outgoing network connections, plus the exception Sparkle needs to reach its own installer. It can't read your files or reach anything else on your Mac.
- Updates are signed with an EdDSA key and checked against the public key built into the app, on top of Apple's Developer ID signature and notarization.
- It connects only over https: to the Windows Spotlight and Bing image services and the image links they return, once a day to desktoppostcard.com to check for updates, and to GitHub only to download one.
- It keeps the last few downloaded images in its own sandboxed folder and deletes older ones.
