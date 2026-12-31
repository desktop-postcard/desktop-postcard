# Desktop Postcard User Guide

Desktop Postcard lives in the menu bar. Each day it sets a new photo from Windows Spotlight or Bing as the wallpaper on every display. It needs macOS 15 or later on a Mac with Apple Silicon.

## Contents

1. [Getting started](#getting-started)
2. [The menu](#the-menu)
3. [Sources](#sources)
4. [Choose Image](#choose-image)
5. [Spaces and displays](#spaces-and-displays)
6. [Launch at Login](#launch-at-login)
7. [Troubleshooting](#troubleshooting)
8. [Uninstalling](#uninstalling)

## Getting started

1. Open the download and drag Desktop Postcard to your Applications folder.
2. Open Desktop Postcard. Its icon appears in the menu bar, and a few seconds later today's image is your wallpaper.

There's no Dock icon. Everything starts from the menu bar menu; only **Choose Image** and **About** open a window.

## The menu

Click the Desktop Postcard icon in the menu bar.

<img src="../site/images/guide/menu-light.webp" data-light="../site/images/guide/menu-light.webp" data-dark="../site/images/guide/menu-dark.webp" width="720" height="450" alt="The Desktop Postcard menu open in the menu bar, showing the photo's title, place, and copyright, then Today's Image, Choose Image, Source, Launch at Login, About, Check for Updates, and Quit.">

The top of the menu describes the current image: its title, the place, and the copyright. **Learn More** opens Microsoft's page about it in your browser.

| Item | Shortcut | What it does |
| --- | --- | --- |
| Today's Image | ⌘T | Goes back to today's image. |
| Choose Image… | ⌘O | Opens a window with the last two weeks of photos to pick from. See [Choose Image](#choose-image). |
| Source | | Picks whether the daily image comes from Windows Spotlight or Bing. |
| Launch at Login | | Starts Desktop Postcard when you log in. |
| About | | Shows the version and build number, like "Version 2.2.3 (15)", with links to this guide and the privacy policy. |
| Check for Updates… | | Checks for a new version and offers to install it. The app also checks once a day. When one is waiting, this item reads **Update Available…**. |
| Quit | ⌘Q | Quits. The wallpaper stays as it is. |

The shortcuts work while the menu is open.

## Sources

<img src="../site/images/guide/source-light.webp" data-light="../site/images/guide/source-light.webp" data-dark="../site/images/guide/source-dark.webp" width="720" height="450" alt="The Source submenu open in the Desktop Postcard menu, with Windows Spotlight checked and Bing below it.">

**Source** decides where the daily image comes from. **Choose Image** always shows photos from both.

- **Windows Spotlight:** the photos from the Windows lock screen.
- **Bing:** Bing's image of the day. Desktop Postcard combines the photos of 12 Bing regions into one stream with no repeats, about two new photos a day. The daily image is your region's photo of the day if your Mac is set to one of the 12, otherwise the US one; the other regions' photos are in Choose Image. Each photo's title and caption stay in its region's language. The daily image changes when Bing switches to the new photo, which can be during your day: the US photo, for example, changes at midnight Pacific time.

Bing marks each photo as allowed as wallpaper or not. Desktop Postcard skips the ones that aren't (this is rare) and shows the newest one that is.

Images are 4K (3840 × 2160). Spotlight follows your Mac's language and region; if Microsoft has no images for your region, you get the US images.

## Choose Image

Click **Choose Image…** in the menu to see the last two weeks of photos from both Spotlight and Bing, newest first. Each one has a preview, its title, and where it came from (for Bing, the region). The photo on your desktop has a check mark and says "Current wallpaper".

- Click a photo to set it as the wallpaper on every display. It doesn't change **Source** or what the next daily image will be.
- Or use the keyboard: the arrow keys move an outline between the photos, and Return or Space sets the outlined one.
- With VoiceOver on, you hear "Wallpaper changed to" and the photo's title once it's set, or what went wrong.
- **Today's Image** in the menu goes back to the daily image.
- Command-W closes the window. While the window is open, Desktop Postcard has a Dock icon, so you can find the window again behind other windows.

The first time, previews take a moment: Bing sends small previews, but Spotlight only has full-size images, so each Spotlight photo is downloaded once (about 2 MB) to make its preview. Previews are kept on your Mac.

## Spaces and displays

Every display gets the same image. When you connect a display, it gets the image too.

macOS only lets apps set the wallpaper for the Space you're looking at. So Desktop Postcard sets it again when you switch Spaces, and macOS turns off **Show on all Spaces** for that display in System Settings > Wallpaper. That's expected.

The app checks for a new image each day and after your Mac wakes.

## Launch at Login

Turn on **Launch at Login** in the menu. You can also see and change it in System Settings > General > Login Items.

If macOS doesn't allow the change, Desktop Postcard tells you. Click **Open Login Items** in that message to change it there.

## Troubleshooting

- **The menu says "You're offline." or "Couldn't load the image.":** your Mac has no internet connection, or Microsoft's service didn't answer. To try again, click the message.
- **One Space still shows an old wallpaper:** switch to it once, and Desktop Postcard updates it.
- **The image doesn't match your region:** Microsoft doesn't offer every region; the US images are used instead.
- **Check for Updates asks you to move the app:** updates install only when Desktop Postcard is in your Applications folder. Quit it, drag it into Applications in the Finder, and open it from there.

Spotlight images come from an undocumented Microsoft service that may change. If it stops working, a new version usually fixes it; the app checks for one once a day.

## Uninstalling

1. Turn off **Launch at Login**, then choose **Quit**.
2. Drag Desktop Postcard from Applications to the Trash.
3. To remove its settings, saved images, and previews too, delete the folder `~/Library/Containers/app.desktoppostcard` (in the Finder, choose Go > Go to Folder and paste the path).

Your wallpaper stays as it was until you pick another one.
