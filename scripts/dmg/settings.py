# dmgbuild settings for the Desktop Postcard disk image (scripts/make-dmg.sh passes the values in -D).
# Same layout as Cutout's: a 520 x 320 window, 96-point icons, the app on the left and the
# Applications shortcut on the right. Keep the positions in step with background.swift.
import os.path

app = defines["app"]  # noqa: F821 (dmgbuild provides `defines`)
app_name = os.path.basename(app)

format = "UDZO"
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
hide_extensions = [app_name]

volume_icon = defines.get("volume_icon", "")  # noqa: F821
if volume_icon:
    icon = volume_icon

background = defines["background"]  # noqa: F821 (background@2x.png next to it is picked up too)
window_rect = ((200, 120), (520, 320))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
arrange_by = None
icon_size = 96
text_size = 12
icon_locations = {app_name: (149, 141), "Applications": (371, 141)}
