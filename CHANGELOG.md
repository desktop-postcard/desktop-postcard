# Changelog

## Unreleased

- About links to the user guide and the privacy policy.

## 2.2.2

- Bing: the daily image is your region's photo whatever language your Mac is in. Macs in Germany, France or Japan, for example, got the US photo before. Its title and caption are in the region's language.
- Bing: yesterday's photo no longer stays all day when the app checks before Bing has switched to the new one. The daily image now changes when Bing's does, which can be during your day.
- Spotlight: titles and captions come in your Mac's language where Microsoft has them.
- Switching Source while an image loads no longer saves it under the wrong source.
- Learn More only opens secure web links.

## 2.2.1

- Updater: Sparkle 2.11.2, with its safety fixes.

## 2.2.0

- Choose Image works from the keyboard: the arrow keys move between photos, and Return or Space sets the one with the outline.
- Choose Image: VoiceOver says when the wallpaper has changed, or what went wrong.
- Choose Image: "Current wallpaper" comes before the source, so a long region name no longer cuts it off.
- Choose Image stays in the Dock and the app switcher after a check for updates.
- Error messages are shorter and easier to read. Click the one in the menu to try again.
- Launch at Login says so when macOS doesn't allow the change, and can open Login Items.
- Updater: Sparkle 2.11.1, with its safety fixes.

## 2.1.0

- Updates itself: once a day it checks desktoppostcard.com for a new version and offers Install, Remind Me Later or Skip This Version, with the release notes. Check for Updates is in the menu. Only the IP address and the app name reach the update server.
- The source code is public, under the MIT license.

## 2.0.2

- The menu says "Loading…" with an ellipsis while an image loads.
- The app no longer keeps or sends cookies, so Bing can't recognize your Mac from one request to the next. Cookies earlier versions kept are deleted.

## 2.0.1

- Bing: photos that Bing marks as not available as wallpaper are skipped, in every region.
- Choose Image: Command-W closes the window with Caps Lock on too.
- Choose Image: previews are saved under new names, so soft ones left by early test builds are replaced. The first time the window opens, it downloads the previews again.
- Bing: if your region's feed doesn't answer, the daily image no longer waits up to 30 seconds for the slowest region.
- Built with Xcode 27.3 for macOS 27; still runs on macOS 15 and later.

## 2.0.0

- Choose Image: a window with the last two weeks of Spotlight and Bing photos together, newest first, each with a preview, its title and where it came from (for Bing, the region). Click one to set it on every display; the one on your desktop is marked. Today's Image returns to the daily image. Command-W closes the window.
- Previous Image and Next Image are gone from the menu: Choose Image replaces them.
- Bing now combines the photos of 12 Bing regions into one stream with no repeats. The daily image is your region's photo of the day if your Mac is set to one of the 12, otherwise the US one; the other regions' photos are in Choose Image. Each photo's text stays in its region's language.
- Bing photos from its worldwide feed show their caption as the title instead of "Info".
- About shows the build number too, like "Version 2.0.0 (3)".

## 1.0.0

First version, a private build that was never published.

- Lives in the menu bar and sets the daily image as the wallpaper on every display.
- Two sources: Windows Spotlight and Bing. The Source menu picks which one the daily image comes from.
- Next Image shows a different image from the active source, Previous Image goes back, and Today's Image returns to today's.
- 4K images (3840 × 2160). Falls back to US images if your region isn't available.
- Shows the image's title, place and photographer, with a Learn More link.
- Checks for a new image each day and after the Mac wakes; sets the image again when you switch Spaces or connect a display.
- Launch at Login.
- Signed and notarized by Apple, so it opens without a security warning.
- Comes as a disk image (DMG) or a zip, with SHA-256 checksums for both.
- App icon: a postage stamp with a landscape on it, in the new macOS icon style.
- About shows the version.
