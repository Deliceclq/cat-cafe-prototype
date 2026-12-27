"""Godot 4.8 SCons options for the single-threaded cat cafe Web runtime."""

target = "template_release"
threads = False
dlink_enabled = False
debug_symbols = False
optimize = "size"
lto = "thin"

# Rooms, guests, furniture and cats are canvas items. The game uses AStarGrid2D
# from core, not a navigation server. OptionButton still needs advanced GUI.
disable_3d = True
disable_physics_2d = True
disable_navigation_2d = True
minizip = False
brotli = False

# Keep JS bridge and WebGL 2 support from the Web platform. The embedded TTF
# covers the Chinese UI, and external images and imported sheets use WebP.
modules_enabled_by_default = False
module_gdscript_enabled = True
module_text_server_fb_enabled = True
module_freetype_enabled = True
module_webp_enabled = True
