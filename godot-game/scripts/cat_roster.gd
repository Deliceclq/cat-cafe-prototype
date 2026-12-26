extends Control
## Modal shared by the cafe and cattery. Only the list viewport scrolls.

signal care_changed

const SHEET := preload("res://assets/ui/cat_roster/roster.png")
const REGIONS := preload("res://assets/ui/cat_roster/regions.gd").REGIONS
const COATS := {
	"英短": "brit", "蓝猫": "brit", "布偶": "rag", "橘猫": "orange", "橘狸": "orange",
	"暹罗": "siam", "缅因": "coon", "金渐层": "gold", "三花": "calico",
	"奶牛": "tux", "黑白": "tux", "燕尾服": "tux",
}
const QUALITIES := ["普通", "良好", "稀有", "臻品", "传说"]
const RIBBONS := ["plain", "green", "blue", "purple", "amber"]
const STATS := [
	["satiety", "饱腹", "kibble", "ff971c", "c4590e"],
	["health", "健康", "heart", "ff5962", "cd283f"],
	["mood", "心情", "mood", "ffce25", "dc8911"],
	["bond", "亲密", "bond", "fc729a", "c73565"],
]
const ROW_HEIGHT := 194
const GAP := 6
const BROWN := "582911"
const CREAM := "fff6df"
const VIEW := Vector2(720, 1280)

var _textures := {}
var _font: Font
var _sheet: Control
var _frame: NinePatchRect
var _caption: Label
var _subtitle: Label
var _list: Control
var _capacity: Label
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _footer: Control
var _stock: Label
var _empty: Label
var _profile: Control
var _selected := -1
var _profile_content: Control
var _feedback: Label
var _message_timer: Timer
var _snapshot: Array = []
var _scroll_before_profile := 0

func _ready() -> void:
	name = "CatRoster"
	size = VIEW
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 110
	_font = interface_font()
	var shade := ColorRect.new()
	shade.color = Color("#29160ebb")
	_put(self, shade, Rect2(Vector2.ZERO, VIEW))
	_sheet = Control.new()
	_put(self, _sheet, Rect2(Vector2.ZERO, VIEW))
	_frame = NinePatchRect.new()
	_frame.texture = _tex("frame")
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		_frame.set_patch_margin(side, 136)
	_frame.scale = Vector2.ONE * 0.5
	_put(_sheet, _frame, Rect2(20, 80, 1360, 2040))
	_image(_sheet, "header", Rect2(100, 0, 520, 150))
	_caption = _text(_sheet, "", Rect2(245, 32, 230, 58), 43, BROWN, CREAM, 9)
	_subtitle = _text(_sheet, "", Rect2(304, 84, 112, 27), 18, "814019", CREAM, 3)
	var close := _button(_sheet, "CloseRoster", Rect2(592, 57, 94, 94), _back)
	_image(close, "close", Rect2(7, 5, 80, 80))
	_build_list()
	_build_profile()
	_feedback = _text(self, "", Rect2(66, 0, 588, 60), 22, "fff7dd")
	_feedback.add_theme_stylebox_override("normal", _box("542b19f5", 26, "ffd99b", 2))
	_feedback.hide()
	_message_timer = Timer.new()
	_message_timer.one_shot = true
	_message_timer.timeout.connect(_feedback.hide)
	add_child(_message_timer)
	hide()

func _tex(key: String) -> AtlasTexture:
	if not _textures.has(key):
		var part := AtlasTexture.new()
		part.atlas = SHEET
		part.region = REGIONS[key]
		part.filter_clip = true
		_textures[key] = part
	return _textures[key]

func _put(parent: Control, node: Control, rect: Rect2) -> void:
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(node)

func _image(parent: Control, key: String, rect: Rect2) -> TextureRect:
	var node := TextureRect.new()
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE
	node.texture = _tex(key)
	_put(parent, node, rect)
	return node

func _text(parent: Control, value: String, rect: Rect2, pts: int, color := BROWN, outline := "", width := 0) -> Label:
	var node := Label.new()
	node.text = value
	node.clip_text = true
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font", _font)
	node.add_theme_font_size_override("font_size", pts)
	node.add_theme_color_override("font_color", Color(color))
	if width > 0:
		node.add_theme_constant_override("outline_size", width)
		node.add_theme_color_override("font_outline_color", Color(outline))
	_put(parent, node, rect)
	return node

func _box(fill: String, radius: int, border := "", line := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(fill)
	style.set_corner_radius_all(radius)
	if line > 0:
		style.border_color = Color(border)
		style.set_border_width_all(line)
	return style

func _button(parent: Control, key: String, rect: Rect2, action: Callable) -> Button:
	var button := Button.new()
	button.name = key
	for state in ["normal", "pressed", "hover", "hover_pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.focus_mode = FOCUS_NONE
	button.pressed.connect(action)
	button.button_down.connect(func(): button.modulate = Color("ffe5bb"))
	button.button_up.connect(func(): button.modulate = Color.WHITE)
	button.mouse_exited.connect(func(): button.modulate = Color.WHITE)
	_put(parent, button, rect)
	button.mouse_filter = MOUSE_FILTER_STOP
	return button

func _build_list() -> void:
	_list = Control.new()
	_put(_sheet, _list, Rect2(Vector2.ZERO, VIEW))
	_image(_list, "capacity", Rect2(60, 133, 600, 68))
	_capacity = _text(_list, "", Rect2(267, 140, 239, 48), 28, BROWN, "fff1cf", 3)
	_scroll = ScrollContainer.new()
	_scroll.name = "CatScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.scroll_deadzone = 12
	_scroll.position = Vector2(52, 210)
	_list.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.mouse_filter = MOUSE_FILTER_PASS
	_rows.add_theme_constant_override("separation", GAP)
	_scroll.add_child(_rows)
	_empty = _text(_list, "猫舍还有空位，去宠物市场看看吧", Rect2(60, 256, 600, 96), 24, "8f5030")
	_footer = Control.new()
	_put(_list, _footer, Rect2(0, 0, 720, 96))
	_image(_footer, "stock", Rect2(57, 6, 274, 75))
	_stock = _text(_footer, "", Rect2(121, 13, 193, 57), 24)
	var batch := _button(_footer, "FeedAll", Rect2(347, 0, 315, 89), func(): _after_care(feed_all()))
	_image(batch, "feed", Rect2(2, 2, 310, 84))
	_image(batch, "bowl", Rect2(24, 8, 60, 60))
	_text(batch, "一键全员喂食", Rect2(82, 9, 210, 58), 31, "ffffeb", "465415", 5)

func _build_profile() -> void:
	_profile = Control.new()
	_profile.name = "Profile"
	_put(_sheet, _profile, Rect2(Vector2.ZERO, VIEW))
	_profile_content = Control.new()
	_put(_profile, _profile_content, Rect2(0, 0, 720, 770))
	var feed := _button(_profile, "FeedCat", Rect2(98, 770, 246, 90), _feed_one)
	_image(feed, "feed", Rect2(0, 4, 246, 78))
	_image(feed, "bowl", Rect2(38, 14, 52, 52))
	_text(feed, "喂食", Rect2(96, 5, 104, 66), 32, "ffffeb", "464c12", 4)
	var play := _button(_profile, "PlayCat", Rect2(376, 770, 246, 90), _play)
	_image(play, "small", Rect2(0, 4, 246, 78))
	_image(play, "bond", Rect2(40, 20, 42, 42))
	_text(play, "陪玩", Rect2(94, 5, 104, 66), 32)
	var back := _button(_profile, "BackToList", Rect2(240, 862, 240, 70), _back)
	_text(back, "返回猫咪列表", Rect2(0, 0, 240, 64), 24, "8b431b")

static func interface_font() -> Font:
	if OS.has_feature("web"):
		return preload("res://assets/fonts/CatCafeSC.ttf")
	var system := SystemFont.new()
	system.font_names = PackedStringArray(["Microsoft YaHei", "PingFang SC", "Noto Sans SC", "Noto Sans CJK SC", "sans-serif"])
	system.font_weight = 800
	system.allow_system_fallback = true
	system.fallbacks = [preload("res://assets/fonts/CatCafeSC.ttf")]
	return system

func show_list() -> void:
	_selected = -1
	_scroll_before_profile = 0
	_feedback.hide()
	show()
	_show_page()
	_scroll.scroll_vertical = 0

func _show_page() -> void:
	var viewing := _selected >= 0
	_profile.visible = viewing
	_list.visible = not viewing
	_caption.text = "猫咪档案" if viewing else "我的猫咪"
	_subtitle.text = "PROFILE" if viewing else "MY CATS"
	_feedback.hide()
	refresh()
	if viewing:
		_layout(966)
	else:
		_scroll.scroll_vertical = _scroll_before_profile

func _layout(height: int) -> void:
	_sheet.position.y = floorf((VIEW.y - height) * .5)
	_frame.size.y = (height - _frame.position.y) * 2
	_feedback.position.y = maxf(4.0, _sheet.position.y - 66.0)

func _back() -> void:
	if _selected >= 0:
		_selected = -1
		_show_page()
	else:
		hide()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()

func _tell(message: String) -> void:
	_feedback.text = message
	_feedback.show()
	_message_timer.start(1.7)

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

# Keep the row nodes (and the drag position) stable across the main one-second tick.
func refresh() -> void:
	if not visible:
		return
	var cats := GameState.cats
	var count := cats.size()
	var capacity := 4 + GameState.house_level
	_capacity.text = "猫舍容量  %d / %d" % [count, capacity]
	_stock.text = "猫粮  %d 份" % GameState.food_stock
	var height := clampi(count, 1, 4) * (ROW_HEIGHT + GAP) - GAP
	_scroll.size = Vector2(616, height)
	_footer.position.y = 210 + height + 13
	_empty.visible = count == 0
	if _selected < 0:
		_layout(int(_footer.position.y) + 125)
	if _selected >= 0 and GameState.get_cat(_selected).is_empty():
		_back()
		return
	if _snapshot.size() != count or not _same_order(cats):
		_clear(_rows)
		_snapshot.clear()
		for cat in cats:
			var id := int(cat.id)
			var row := _button(_rows, "CatRow%d" % id, Rect2(), show_profile.bind(id))
			row.custom_minimum_size = Vector2(616, ROW_HEIGHT)
			row.mouse_filter = MOUSE_FILTER_PASS
			_snapshot.append([])
	for index in count:
		var cat: Dictionary = cats[index]
		# Ignore background simulation fields such as cafe fatigue and timestamps.
		var fields := [cat.id, cat.name, cat.breed, cat.quality, cat.tier, _states(cat),
			cat.satiety, cat.health, cat.mood, cat.bond]
		if _snapshot[index] != fields:
			var row := _rows.get_child(index) as Button
			_clear(row)
			_draw_row(row, cat)
			_snapshot[index] = fields
		if int(cat.id) == _selected:
			var profile_fields := fields + [cat.trait, GameState.food_stock, GameState.toy_uses]
			if _profile_content.get_meta("fields", []) != profile_fields:
				_draw_profile(cat)
				_profile_content.set_meta("fields", profile_fields)

func _same_order(cats: Array) -> bool:
	for index in cats.size():
		if int(_snapshot[index][0]) != int(cats[index].id):
			return false
	return true

func show_profile(id: int) -> void:
	if GameState.get_cat(id).is_empty():
		return
	_scroll_before_profile = _scroll.scroll_vertical
	_selected = id
	_show_page()

static func coat_for(cat: Dictionary) -> String:
	for breed in COATS:
		if String(cat.breed).contains(breed):
			return COATS[breed]
	return ["calico", "tux", "brit", "orange"][posmod(int(cat.id), 4)]

func _states(cat: Dictionary) -> Array:
	var states := []
	if cat.get("treatment", false):
		states.append(["teal", "health", "治疗中"])
	elif cat.sick:
		states.append(["red", "health", "生病待治"])
	if cat.breeding:
		states.append(["purple", "love", "繁育中"])
	if cat.dispatching:
		states.append(["amber", "travel", "派遣中"])
	if cat.at_cafe:
		states.append(["green", "coffee", "营业中"])
	if states.is_empty():
		states.append(["blue", "rest", "休息中"])
	return states

func _state_badge(parent: Control, state: Array, x: int, y: int) -> void:
	_image(parent, state[0], Rect2(x, y, 136, 50))
	_image(parent, state[1], Rect2(x+10, y+8, 30, 30))
	_text(parent, state[2], Rect2(x+39, y+2, 89, 40), 20 if state[2].length() == 4 else 23, "ffffff", "532f24a2", 2)

func _quality(parent: Control, cat: Dictionary, end_x: int, y: int) -> void:
	var rank := maxi(0, QUALITIES.find(String(cat.quality)))
	var width := 65 + 17 * (rank + 1)
	var left := end_x - width
	_image(parent, RIBBONS[rank], Rect2(left, y, width, 36))
	_text(parent, str(cat.quality), Rect2(left+7, y, 48, 32), 19, "fffbe8", "5934229c", 2)
	for index in rank + 1:
		_image(parent, "star", Rect2(left+54+index*17, y+6, 20, 20))

func _portrait(parent: Control, cat: Dictionary, rect: Rect2) -> void:
	_image(parent, "portrait", rect)
	_image(parent, coat_for(cat), rect)

func _fit_name(value: String, pts: int, max_width: float) -> String:
	if _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pts).x <= max_width:
		return value
	while value.length() > 1:
		value = value.left(-1)
		if _font.get_string_size(value + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, pts).x <= max_width:
			break
	return value + "…"

func _draw_row(row: Button, cat: Dictionary) -> void:
	_image(row, "card", Rect2(0, 0, 616, ROW_HEIGHT))
	_portrait(row, cat, Rect2(7, 9, 148, 150))
	_image(row, "tier", Rect2(34, 146, 94, 36))
	_text(row, "%d 阶" % cat.tier, Rect2(34, 145, 94, 33), 20)
	var end_x := 461
	var name_space := end_x - 158 - (82 + 17 * maxi(0, QUALITIES.find(cat.quality)))
	var breed_value := "· " + str(cat.breed)
	var breed_width := mini(98, ceili(_font.get_string_size(breed_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x) + 4)
	var available := name_space - breed_width - 8
	var pts := 27
	while pts > 20 and _font.get_string_size(str(cat.name), HORIZONTAL_ALIGNMENT_LEFT, -1, pts).x > available:
		pts -= 1
	var value := _fit_name(str(cat.name), pts, available)
	var name_width := ceili(_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pts).x) + 4
	var title := _text(row, value, Rect2(158, 4, name_width, 43), pts)
	title.name = "CatName"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var breed := _text(row, breed_value, Rect2(161 + name_width, 9, breed_width, 36), 20, "91522e")
	breed.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_quality(row, cat, end_x, 10)
	_state_badge(row, _states(cat)[0], 469, 14)
	_image(row, "detail", Rect2(471, 91, 132, 62))
	_text(row, "详情", Rect2(508, 95, 68, 48), 25)
	_stats(row, cat, Vector2(155, 54), 1.0)

func _stats(parent: Control, cat: Dictionary, origin: Vector2, factor: float) -> void:
	var group := Control.new()
	_put(parent, group, Rect2(origin, Vector2(307, 130)))
	group.scale = Vector2.ONE * factor
	for index in STATS.size():
		var stat: Array = STATS[index]
		var value := clampi(int(cat.get(stat[0], 0)), 0, 100)
		var y := index * 32
		_image(group, stat[2], Rect2(0, y, 31, 31))
		_text(parent, stat[1], Rect2(origin + Vector2(32, y) * factor, Vector2(50, 30) * factor), roundi(20 * factor))
		var track := Panel.new()
		track.add_theme_stylebox_override("panel", _box("f4e0c5", 10, "dbac7e", 2))
		_put(group, track, Rect2(86, y+6, 142, 19))
		var fill := Panel.new()
		fill.name = str(stat[0]).capitalize() + "Bar"
		fill.add_theme_stylebox_override("panel", _box(stat[3], 8, stat[4], 1))
		var span := roundf(138.0 * value / 100.0)
		_put(track, fill, Rect2(2, 2, span, 15))
		fill.visible = value > 0
		if span >= 12:
			var gleam := Panel.new()
			gleam.add_theme_stylebox_override("panel", _box("ffffff86", 2))
			_put(fill, gleam, Rect2(4, 2, span - 8, 3))
		var bounds := Rect2(origin + Vector2(229, y-1) * factor, Vector2(78, 31) * factor)
		var label := _text(parent, "%d/100" % value, bounds, roundi(18 * factor))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _draw_profile(cat: Dictionary) -> void:
	_clear(_profile_content)
	var page := _profile_content
	_portrait(page, cat, Rect2(225, 142, 270, 274))
	_text(page, "%s · %s" % [cat.name, cat.breed], Rect2(76, 412, 568, 50), 32)
	var states := _states(cat)
	var meta := "%s   ·   %d 阶   ·   %s" % [cat.quality, cat.tier, cat.trait]
	if states.size() == 1:
		_text(page, meta, Rect2(95, 465, 350, 46), 24, "87451e")
		_state_badge(page, states[0], 448, 465)
		_stats(page, cat, Vector2(133, 526), 1.47)
	else:
		_text(page, meta, Rect2(106, 457, 508, 38), 22, "87451e")
		for index in states.size():
			_state_badge(page, states[index], 360 - states.size()*70 + index*140, 493)
		_stats(page, cat, Vector2(150, 544), 1.36)
	_text(page, "猫粮 %d 份     ·     玩具剩余 %d 次" % [GameState.food_stock, GameState.toy_uses], Rect2(90, 718, 540, 48), 22, "97542e")

func _feed_one() -> void:
	var cat := GameState.get_cat(_selected)
	if cat.is_empty():
		return
	if int(cat.satiety) >= 100:
		_tell("%s 已经吃饱啦" % cat.name)
	elif GameState.feed(_selected):
		_after_care("已喂食 %s，剩余猫粮 %d 份" % [cat.name, GameState.food_stock])
	else:
		_tell("猫粮不足，请前往商店补充")

func _play() -> void:
	if GameState.play(_selected):
		_after_care("陪玩完成，玩具剩余 %d 次" % GameState.toy_uses)
	else:
		_tell("玩具次数不足，请前往商店补充")

func _after_care(message: String) -> void:
	care_changed.emit()
	_tell(message)

static func feed_all() -> String:
	var hungry := GameState.cats.filter(func(cat: Dictionary) -> bool: return int(cat.satiety) < 100)
	hungry.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.satiety) < int(b.satiety))
	if GameState.cats.is_empty():
		return "还没有可以喂食的猫咪"
	if hungry.is_empty():
		return "猫咪都吃饱啦"
	if GameState.food_stock <= 0:
		return "猫粮不足，请前往商店补充"
	var fed := 0
	for cat in hungry:
		if GameState.food_stock <= 0:
			break
		if GameState.feed(int(cat.id)):
			fed += 1
	if fed < hungry.size():
		return "猫粮不足，已喂食 %d 只，还有 %d 只未喂" % [fed, hungry.size()-fed]
	return "已喂食 %d 只猫咪，剩余猫粮 %d 份" % [fed, GameState.food_stock]
