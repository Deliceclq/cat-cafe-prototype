extends RefCounted
## Shared paper, type and illustration palette for the two rooms and their menus.
const INK := "272524"
const PAPER := "fffaf0"
const YELLOW := "ffcf49"
const MINT := "a6d9c6"
const CORAL := "f16e55"
const SOFT := "f3ecdc"
const MUTED := "665f56"
const SHEET := preload("res://assets/ui/flat_hud/icons.png")
const IconMap := preload("res://assets/ui/flat_hud/regions.gd")
const HEADERS := preload("res://assets/ui/flat_hud/headers.png")
static var _font: Font
static var _display: Font

static func display_font() -> Font:
	if OS.has_feature("web"):
		return font()
	if not _display:
		var serif := SystemFont.new()
		serif.font_names = PackedStringArray(["Noto Serif SC", "Songti SC", "Noto Serif CJK SC", "STSong"])
		serif.font_weight = 900
		serif.fallbacks = [font()]
		_display = serif
	return _display

static func banner(index: int) -> AtlasTexture:
	var header := AtlasTexture.new()
	header.atlas = HEADERS
	header.region = Rect2(0, index * 320, 1320, 320)
	header.filter_clip = true
	return header


static func font() -> Font:
	if _font:
		return _font
	if OS.has_feature("web"):
		_font = preload("res://assets/fonts/CatCafeSC.ttf")
	else:
		var system := SystemFont.new()
		system.font_names = PackedStringArray(["Microsoft YaHei", "PingFang SC", "Noto Sans SC", "Noto Sans CJK SC", "sans-serif"])
		system.font_weight = 800
		system.allow_system_fallback = true
		system.fallbacks = [preload("res://assets/fonts/CatCafeSC.ttf")]
		_font = system
	return _font

static func icon(key: String) -> AtlasTexture:
	var art := AtlasTexture.new()
	art.atlas = SHEET
	art.region = IconMap.region(key)
	art.filter_clip = true
	return art

static func box(fill: String, radius: int, border := "", line := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(fill)
	style.set_corner_radius_all(radius)
	if line > 0:
		style.border_color = Color(border)
		style.set_border_width_all(line)
	return style

static func skin(button: Button, fill: String, size := 24, radius := 32, ink := INK) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", font())
	button.add_theme_font_size_override("font_size", size)
	for mode in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
		var background := Color(fill)
		var label := Color(ink)
		if mode == "disabled":
			background = Color("ebe5da")
			label = Color("81786c")
		elif mode.contains("pressed"):
			background = background.darkened(.12)
		elif mode == "hover":
			background = background.lerp(Color("ffd772"), .1)
		var style := box(background.to_html(), radius)
		style.set_content_margin_all(0)
		style.content_margin_left = 14
		style.content_margin_right = 14
		button.add_theme_stylebox_override(mode, style)
		var prop: String = "font_color" if mode == "normal" else "font_" + mode + "_color"
		button.add_theme_color_override(prop, label)
