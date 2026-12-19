#!/usr/bin/env python3
"""Seeds a freshly installed Desktop Postcard with the stand-in wallpapers, so captures never show
a real Spotlight or Bing photo and the app makes no network request.

Usage: seed.py <bundle id> <wallpapers folder> <index of the image on screen>

The folder holds items.json (a list of {"id", "title", "caption", "copyright", "file"}) and the
JPEGs it names. Every item goes into the Spotlight history in order, with the given one on screen,
so Previous and Next step through them without going online. The app must have run once (so its
sandbox container exists) and must not be running.
"""
import json
import os
import plistlib
import shutil
import subprocess
import sys
from datetime import datetime, timezone

bundle_id, folder, index = sys.argv[1], sys.argv[2], int(sys.argv[3])
container = os.path.expanduser(f"~/Library/Containers/{bundle_id}/Data")
images = os.path.join(container, "Library/Application Support/Desktop Postcard/Images")
prefs = os.path.join(container, "Library/Preferences", f"{bundle_id}.plist")

with open(os.path.join(folder, "items.json")) as f:
    entries = json.load(f)

shutil.rmtree(images, ignore_errors=True)
os.makedirs(images)
items = []
for entry in entries:
    safe_id = "".join(c if c.isalnum() else "_" for c in entry["id"])
    target = os.path.join(images, f"spotlight-{safe_id}.jpg")
    shutil.copyfile(os.path.join(folder, entry["file"]), target)
    # Matches WallpaperItem's Codable form. The URL is never fetched because the file exists.
    items.append({
        "id": entry["id"],
        "source": "spotlight",
        "title": entry["title"],
        "caption": entry.get("caption", ""),
        "copyright": entry.get("copyright", ""),
        "imageURL": "https://example.com/" + entry["file"],
        "infoURL": entry.get("infoURL", "https://desktoppostcard.com/"),
    })


def data(value):
    return json.dumps(value).encode()


# plistlib writes naive datetimes as UTC.
now = datetime.now(timezone.utc).replace(tzinfo=None)
current = items[index]
settings = {}
if os.path.exists(prefs):
    with open(prefs, "rb") as f:
        settings = plistlib.load(f)
for key in list(settings):
    if key.startswith(("history.", "historyPosition.", "todayItem.", "todayDate.")):
        del settings[key]
settings.update({
    "source": "spotlight",
    "currentItem": data(current),
    "lastRefresh": now,
    "history.spotlight": data(items),
    "historyPosition.spotlight": index,
    "todayItem.spotlight": data(items[0]),
    "todayDate.spotlight": now,
    "seenIDs": [item["id"] for item in items],
})
os.makedirs(os.path.dirname(prefs), exist_ok=True)
with open(prefs, "wb") as f:
    plistlib.dump(settings, f, fmt=plistlib.FMT_BINARY)
# cfprefsd caches preferences; restart it so the app reads the file above.
subprocess.run(["killall", "-u", os.environ.get("USER", ""), "cfprefsd"], check=False)
print(f"Seeded {len(items)} images, showing {current['title']!r}")
