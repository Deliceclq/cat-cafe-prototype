extends RefCounted
## Shared paper, type and illustration palette for the two rooms and their menus.
const INK := "272524"
const PAPER := "fffaf0"
const YELLOW := "ffcf49"
const MINT := "a6d9c6"
const CORAL := "f16e55"
const SOFT := "f3ecdc"
const MUTED := "665f56"
# Prices use a positive green when the player can afford them.  Keep this
# palette in the shared UI module so shop, market and upgrade sheets do not
# drift into different meanings for the same colour.
const PRICE_OK := "23634f"
const PRICE_LOW := "a83b35"
const QUALITY_COLORS := [
	["e9e0ce", "594937"], ["cde9dc", "215747"], ["d3e6fa", "26547c"],
	["e9d9f5", "694188"], ["ffe3a1", "824610"],
]
const TIER_COLORS := [
	["deead0", "435f31"], ["c7e9d6", "20573d"], ["c5ebe9", "20575d"],
	["c9e5fa", "244c76"], ["dbdefc", "404d89"], ["ead8fa", "5c3580"],
	["f4d4eb", "79345d"], ["ffd3cb", "843733"], ["ffdbb5", "80431b"], ["ffca76", "69360f"],
]
const SHEET := preload("res://assets/ui/flat_hud/icons.png")
const IconMap := preload("res://assets/ui/flat_hud/regions.gd")
const HEADERS := preload("res://assets/ui/flat_hud/headers.png")
const FEATHER := preload("res://assets/ui/flat_hud/feather.svg")
static var _font: Font
static var _display: Font
static var _name_font: FontFile
static var _name_chars := ""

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

## The Web engine cannot query system fonts. Supply a small bitmap fallback for
## custom names so all existing labels (including the HUD and reports) use it.
static func prepare_name_glyphs(value: String) -> void:
	if not OS.has_feature("web"):
		return
	var missing := ""
	for ch in value:
		if not font().has_char(ch.unicode_at(0)) and ch not in _name_chars and ch not in missing:
			missing += ch
	if missing.is_empty():
		return
	var renderer = JavaScriptBridge.get_interface("catNameGlyphs")
	if renderer == null:
		return
	const PX := 64
	const SIZE := Vector2i(PX, 0)
	if not _name_font:
		_name_font = FontFile.new()
		_name_font.fixed_size = PX
		_name_font.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
		_name_font.set_cache_ascent(0, PX, 54)
		_name_font.set_cache_descent(0, PX, 10)
	var data := JavaScriptBridge.js_buffer_to_packed_byte_array(renderer.render(missing, PX))
	var image := Image.create_from_data(PX * missing.length(), PX, false, Image.FORMAT_RGBA8, data)
	var index := _name_font.get_texture_count(0, SIZE)
	_name_font.set_texture_image(0, SIZE, index, image)
	for i in missing.length():
		var code := missing.unicode_at(i)
		_name_font.set_glyph_advance(0, PX, code, Vector2(PX, 0))
		_name_font.set_glyph_offset(0, SIZE, code, Vector2(0, -54))
		_name_font.set_glyph_size(0, SIZE, code, Vector2(PX, PX))
		_name_font.set_glyph_uv_rect(0, SIZE, code, Rect2(i * PX, 0, PX, PX))
		_name_font.set_glyph_texture_idx(0, SIZE, code, index)
	_name_chars += missing
	_font.fallbacks = [_name_font]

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

static func price_color(price: int, balance: int) -> String:
	return PRICE_OK if balance >= price else PRICE_LOW

## Tint a purchase action by affordability.  The disabled style from `skin`
## normally turns every label grey, which makes an affordable price look like
## an error in compact mobile sheets.  Keep the button background and icon
## unchanged and only tint the label, including the disabled state when the
## disabled reason is insufficient coins.
static func price_button(button: Button, price: int, balance: int) -> Button:
	var ink := Color(price_color(price, balance))
	button.add_theme_color_override("font_color", ink)
	button.add_theme_color_override("font_hover_color", ink)
	button.add_theme_color_override("font_pressed_color", ink)
	button.add_theme_color_override("font_hover_pressed_color", ink)
	# A button can be disabled for another reason, such as a full room or an
	# active promotion. The amount still communicates affordability, so retain
	# the same green/red colour in the disabled state as well.
	button.add_theme_color_override("font_disabled_color", ink)
	return button

static func cat_badges(parent: Control, cat: Dictionary, area: Rect2, pts := 21) -> void:
	var tier := clampi(int(cat.tier), 1, TIER_COLORS.size())
	var quality := GameState.quality_rank(cat.quality)
	var width := (area.size.x - 8) * .5
	for i in 2:
		var pair: Array = TIER_COLORS[tier - 1] if i == 0 else QUALITY_COLORS[quality - 1]
		var rect := Rect2(area.position + Vector2((width + 8) * i, 0), Vector2(width, area.size.y))
		var badge := Label.new()
		badge.text = "%d阶" % tier if i == 0 else cat.quality
		badge.name = "Tier" if i == 0 else "Quality"
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_font_override("font", font())
		badge.add_theme_font_size_override("font_size", pts)
		badge.add_theme_color_override("font_color", Color(pair[1]))
		badge.add_theme_stylebox_override("normal", box(pair[0], int(rect.size.y / 2)))
		badge.position = rect.position
		badge.size = rect.size
		parent.add_child(badge)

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
