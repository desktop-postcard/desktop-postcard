# Privacy Policy

Effective date: December 19, 2026

**Desktop Postcard collects nothing about you.** There's no account, no analytics, no ads, and no tracking. Nothing about you or your Mac is sent to us, and we have no server.

This page covers the Desktop Postcard app for Mac and the website at desktoppostcard.com.

## Daily images

To find the day's image, the app asks the source you picked in the Source menu:

- **Windows Spotlight:** Microsoft's Spotlight service at `fd.api.iris.microsoft.com`, the same one Windows uses. The request carries your Mac's language and region (for example `en-US`), so you get the images for your region.
- **Bing:** Bing's image of the day at `www.bing.com`. The app asks 12 Bing regions (for example `en-GB` and `ja-JP`) and your Mac's own region, one request each; each request carries only that region's code.

No ID, no account, and no cookies are sent: the app turns cookies off for every request. The app then downloads the chosen image from Microsoft. Microsoft sees these requests like any web request (your IP address and the time), under the [Microsoft Privacy Statement](https://privacy.microsoft.com/privacystatement).

The app checks for a new image when it starts, once a day, after your Mac wakes, and when you choose Today's Image or Try Again. For Bing it also checks when your region's next photo is due, and up to five more times that day, about an hour apart, if that photo is late.

When you open **Choose Image**, the app asks both Spotlight and Bing for their recent photos in the same way, and downloads a preview of each from Microsoft: a small one from Bing, and the full image once from Spotlight, which has no small ones. Choosing a photo downloads it in full.

**Learn More** opens the link Microsoft gives for the image (usually a Bing search about the place) in your browser. From there, your browser and Microsoft's privacy terms apply.

## Updates

The app checks for a new version once a day, and when you choose Check for Updates. It reads a short list of versions from desktoppostcard.com, and downloads an update from GitHub Releases when you choose Install, or by itself if you turned on automatic updates in the update window. The check sends no ID, no version, and no system profile; it identifies itself only as "Desktop Postcard". GitHub, which hosts both, sees it like any web request (your IP address and the time), under [GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).

The daily images and the update check are the only times the app goes online.

## On your Mac

The app keeps its settings (the source you picked), the list of recent photos for Choose Image, and the images it has shown, on your Mac only, in its folder `~/Library/Containers/app.desktoppostcard`. It keeps the ten most recent full-size images and the previews of the last two weeks of photos, and deletes older ones.

Launch at Login is a macOS setting that you can also change in System Settings > General > Login Items.

## The website

desktoppostcard.com is hosted on GitHub Pages. GitHub logs visitors' IP addresses to run and secure the service, as described in [GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement). We don't see those logs.

The site uses no cookies and no analytics. If you switch between light and dark, the choice is kept only in your browser.

## Downloads

Downloads come from GitHub Releases, under GitHub's privacy statement.

macOS may send crash reports to Apple if you have that turned on in System Settings. Desktop Postcard itself sends none.

## Not affiliated with Microsoft

Desktop Postcard is an independent app. It is not made, endorsed, or supported by Microsoft. Windows Spotlight and Bing are trademarks of Microsoft, and the images belong to their photographers and owners.

## Questions

Ask in [GitHub Issues](https://github.com/desktop-postcard/desktop-postcard/issues). To report a security problem privately, see [SECURITY.md](https://github.com/desktop-postcard/desktop-postcard/blob/main/SECURITY.md).

## Changes

If Desktop Postcard's handling of data changes, this page changes first, with a new effective date. Every change to this page is listed in the [repository's history](https://github.com/desktop-postcard/desktop-postcard/commits/main/docs/privacy.md).
