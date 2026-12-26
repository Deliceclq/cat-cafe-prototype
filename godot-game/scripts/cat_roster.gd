extends Control
## A shared window portrait with a scrollable shelf of owned cats.

signal care_changed

const SHEET := preload("res://assets/ui/cat_roster/roster.png")
const REGIONS := preload("res://assets/ui/cat_roster/regions.gd").REGIONS
const COATS := {
	"英短": "brit", "蓝猫": "brit", "布偶": "rag", "橘猫": "orange", "橘狸": "orange",
	"暹罗": "siam", "缅因": "coon", "金渐层": "gold", "三花": "calico",
	"奶牛": "tux", "黑白": "tux", "燕尾服": "tux",
}
const QUALITIES := ["普通", "良好", "稀有", "臻品", "传说"]
const UI := preload("res://scripts/flat_ui.gd")
const WINDOW := preload("res://assets/ui/flat_hud/window.png")
const STATS := [
	["satiety", "饱腹", "bowl", "efaa45"],
	["health", "健康", "health", "ea7865"],
	["mood", "心情", "mood", "e9c044"],
	["bond", "亲密", "bond", "76aea2"],
]
const VIEW := Vector2(720, 1280)
const CONTENT_Y := 572
const ROW_HEIGHT := 179
const PER_ROW := 5

class HeaderArt extends Control:
	func _draw() -> void:
		for sign_x in [-1, 1]:
			for y in [53, 68]:
				var x: int = 360 + sign_x * 126
				var delta := -11 if y == 53 else 1
				var ends := [Vector2(x, y), Vector2(x + sign_x * 19, y + delta)]
				draw_line(ends[0], ends[1], Color(UI.PAPER), 4.4, true)
				for tip in ends:
					draw_circle(tip, 2.2, Color(UI.PAPER), true, -1, true)

class Gauge extends Control:
	var amount: int
	var ink: Color

	func _draw() -> void:
		var origin := size * .5
		var start := -PI * .5
		var finish := start + TAU * amount / 100.0
		draw_arc(origin, 48, start, start + TAU, 96, Color("eee7d9"), 8, true)
		if amount > 0:
			draw_arc(origin, 48, start, finish, 96, ink, 8, true)
			for angle in [start, finish]:
				draw_circle(origin + Vector2.from_angle(angle) * 48, 4, ink, true, -1, true)

# The paper edge and the active cat pointer scale with the number of rows.
class Shelf extends Control:
	func _draw() -> void:
		var edge := PackedVector2Array()
		for i in 91:
			var x := float(i * 8)
			edge.append(Vector2(x, 19 - 4 * sin(TAU * x / 420.0) - 2 * sin(TAU * x / 166.0)))
		edge.append(Vector2(720, size.y))
		edge.append(Vector2(0, size.y))
		draw_colored_polygon(edge, Color("f1e8d6"))

class Marker extends Control:
	func _draw() -> void:
		draw_circle(Vector2(66, 79), 53, Color("ffda64"), true, -1, true)
		draw_circle(Vector2(66, 79), 60, Color(UI.INK), false, 3, true)
		draw_colored_polygon(PackedVector2Array([Vector2(57, 2), Vector2(66, 12), Vector2(75, 2)]), Color(UI.INK))

var _textures := {}
var _display: Font
var _caption: Label
var _portrait: Button
var _arrows: Array[Button] = []
var _list: Control
var _capacity: Label
var _indicator: Control
var _marker: Panel
var _scroll: ScrollContainer
var _body: Control
var _rows: Control
var _stock: Label
var _empty: Label
var _profile: Control
var _selected := -1
var _current := -1
var _detail: Control
var _stats: Control
var _extra: Control
var _feedback: Label
var _message_timer: Timer
var _snapshot: Array = []

static func interface_font() -> Font:
	return UI.font()

func _ready() -> void:
	name = "CatRoster"
	size = VIEW
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 110
	_display = UI.display_font()
	_plate(self, Rect2(Vector2.ZERO, VIEW), UI.PAPER, 0)
	_art(self, WINDOW, Rect2(0, 0, 720, 620))
	_list = Control.new()
	_put(self, _list, Rect2(Vector2.ZERO, VIEW))
	_profile = Control.new()
	_profile.name = "Profile"
	_put(self, _profile, Rect2(Vector2.ZERO, VIEW))
	_build_header()
	_build_list()
	_build_detail()
	_feedback = _text(self, "", Rect2(60, 111, 600, 56), 22, UI.PAPER)
	_feedback.add_theme_stylebox_override("normal", UI.box("272524ed", 28))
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

func _plate(parent: Control, area: Rect2, fill: String, radius: int) -> void:
	var node := Panel.new()
	node.add_theme_stylebox_override("panel", UI.box(fill, radius))
	_put(parent, node, area)

func _art(parent: Control, texture: Texture2D, rect: Rect2) -> TextureRect:
	var node := TextureRect.new()
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE
	node.texture = texture
	_put(parent, node, rect)
	return node

func _icon(parent: Control, key: String, x: float, y: float, span: float) -> TextureRect:
	return _art(parent, UI.icon(key), Rect2(x - span * .5, y - span * .5, span, span))

func _text(parent: Control, value: String, rect: Rect2, pts: int, color := UI.INK) -> Label:
	var node := Label.new()
	node.text = value
	node.clip_text = true
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font", UI.font())
	node.add_theme_font_size_override("font_size", pts)
	node.add_theme_color_override("font_color", Color(color))
	_put(parent, node, rect)
	return node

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

func _build_header() -> void:
	for pane in [_list, _profile]:
		var key := "BackToList" if pane == _profile else "CloseRoster"
		var back := _button(pane, key, Rect2(13, 20, 96, 96), _back)
		_plate(back, Rect2(15, 15, 66, 66), UI.PAPER, 33)
		_icon(back, "back", 48, 48, 54)
	_art(self, UI.icon("underline"), Rect2(233, 0, 254, 184))
	_put(self, HeaderArt.new(), Rect2(0, 0, 720, 106))
	_caption = _text(self, "", Rect2(238, 23, 244, 76), 45)
	_caption.add_theme_font_override("font", _display)
	_icon(self, "cat_head", 569, 65, 48)
	_capacity = _text(self, "", Rect2(591, 37, 111, 56), 27)
	for direction in [-1, 1]:
		var arrow := _button(self, "PrevCat" if direction < 0 else "NextCat",
			Rect2(312 + direction * 292, 304, 96, 96), _cycle.bind(direction))
		_plate(arrow, Rect2(18, 18, 60, 60), UI.PAPER, 30)
		_icon(arrow, "next", 48, 48, 47).flip_h = direction < 0
		_arrows.append(arrow)
	_empty = _text(self, "猫舍还有空位，去宠物市场看看吧", Rect2(51, 656, 618, 96), 28)

func _build_list() -> void:
	# Use the full care panel as a swipe target. Only the avatar shelf moves.
	_scroll = ScrollContainer.new()
	_scroll.name = "CatScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.scroll_deadzone = 12
	_scroll.position = Vector2(0, CONTENT_Y)
	_scroll.size = Vector2(720, 615)
	_list.add_child(_scroll)
	_body = Control.new()
	_body.mouse_filter = MOUSE_FILTER_PASS
	_scroll.add_child(_body)
	_rows = Shelf.new()
	_put(_body, _rows, Rect2(0, 1001 - CONTENT_Y, 720, ROW_HEIGHT + 10))
	_rows.mouse_filter = MOUSE_FILTER_PASS
	_indicator = Control.new()
	_put(_list, _indicator, Rect2(704, 1024, 5, 139))
	_plate(_indicator, Rect2(0, 0, 5, 139), "daccb5", 3)
	_marker = Panel.new()
	_marker.add_theme_stylebox_override("panel", UI.box("918775", 3))
	_put(_indicator, _marker, Rect2(0, 0, 5, 42))
	_scroll.get_v_scroll_bar().value_changed.connect(_slide_shelf)
	_plate(_list, Rect2(0, 1187, 720, 93), "f1e8d6", 0)
	_icon(_list, "food", 141, 1219, 68)
	_stock = _text(_list, "", Rect2(185, 1189, 173, 60), 24)
	var batch := _button(_list, "FeedAll", Rect2(372, 1187, 244, 84), func(): _after_care(feed_all()))
	_plate(batch, Rect2(4, 3, 236, 60), UI.INK, 30)
	_icon(batch, "paw", 45, 33, 32)
	_text(batch, "一键喂食", Rect2(63, 6, 146, 54), 25, UI.PAPER)

func _slide_shelf(offset: float) -> void:
	if _selected < 0:
		_detail.position.y = offset
	var delta := _body.custom_minimum_size.y - _scroll.size.y
	if delta > 0:
		_marker.position.y = (_indicator.size.y - _marker.size.y) * offset / delta

func _build_detail() -> void:
	_portrait = _button(_list, "OpenProfile", Rect2(130, 126, 460, 430), _open_current)
	_detail = Control.new()
	_put(_body, _detail, Rect2(0, 0, 720, 429))
	_detail.mouse_filter = MOUSE_FILTER_PASS
	var lip := AtlasTexture.new()
	lip.atlas = WINDOW
	lip.region = Rect2(0, CONTENT_Y * 2, 1440, (620 - CONTENT_Y) * 2)
	_art(_detail, lip, Rect2(0, 0, 720, 620 - CONTENT_Y))
	_plate(_detail, Rect2(0, 620 - CONTENT_Y, 720, 381), UI.PAPER, 0)
	_stats = Control.new()
	_put(_detail, _stats, Rect2(0, 0, 720, 328))
	var feed := _button(_detail, "FeedCat", Rect2(57, 906 - CONTENT_Y, 293, 78), _feed_one)
	_plate(feed, Rect2(0, 0, 293, 78), UI.YELLOW, 39)
	_icon(feed, "bowl", 103, 39, 58)
	_text(feed, "喂食", Rect2(139, 4, 84, 70), 31)
	var play := _button(_detail, "PlayCat", Rect2(370, 906 - CONTENT_Y, 293, 78), _play)
	_plate(play, Rect2(0, 0, 293, 78), UI.MINT, 39)
	_icon(play, "wand", 100, 39, 59)
	_text(play, "陪玩", Rect2(137, 4, 84, 70), 31)
	_extra = Shelf.new()
	_put(_profile, _extra, Rect2(0, 1001, 720, 279))

func show_list() -> void:
	_selected = -1
	_current = -1 if GameState.cats.is_empty() else int(GameState.cats[0].id)
	show()
	_show_page()
	_scroll.scroll_vertical = 0

func _show_page() -> void:
	var viewing := _selected >= 0
	_profile.visible = viewing
	_list.visible = not viewing
	_caption.text = "猫咪档案" if viewing else "我的猫咪"
	_feedback.hide()
	var parent := _profile if viewing else _list
	if _portrait.get_parent() != parent:
		_portrait.reparent(parent, false)
		_detail.reparent(_profile if viewing else _body, false)
		_detail.position.y = CONTENT_Y if viewing else _scroll.scroll_vertical
	_portrait.disabled = viewing
	_portrait.mouse_default_cursor_shape = CURSOR_ARROW if viewing else CURSOR_POINTING_HAND
	refresh()

func _open_current() -> void:
	if _selected < 0:
		show_profile(_current)

func show_profile(id: int) -> void:
	if GameState.get_cat(id).is_empty():
		return
	_current = id
	_selected = id
	_show_page()

func _cycle(direction: int) -> void:
	var cats := GameState.cats
	if cats.size() < 2:
		return
	var index := cats.find(GameState.get_cat(_current))
	var next := posmod(index + direction, cats.size())
	_current = int(cats[next].id)
	if _selected >= 0:
		_selected = _current
	_feedback.hide()
	refresh()
	if _selected < 0:
		_scroll.scroll_vertical = 0 if next < PER_ROW else int(next / PER_ROW) * ROW_HEIGHT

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

static func coat_for(cat: Dictionary) -> String:
	for breed in COATS:
		if String(cat.breed).contains(breed):
			return COATS[breed]
	return ["calico", "tux", "brit", "orange"][posmod(int(cat.id), 4)]

func _states(cat: Dictionary) -> Array:
	var states := []
	if cat.get("treatment", false):
		states.append(["health", "治疗中", "357966"])
	elif cat.sick:
		states.append(["health", "生病待治", "b34033"])
	if cat.breeding:
		states.append(["note", "繁育中", "a34f6c"])
	if cat.dispatching:
		states.append(["dispatch", "派遣中", "396877"])
	if cat.at_cafe:
		states.append(["to_cafe", "营业中", "376654"])
	if states.is_empty():
		states.append(["moon", "休息中", "437469"])
	return states

func _same_order(cats: Array) -> bool:
	if _snapshot.size() != cats.size():
		return false
	for index in cats.size():
		if int(_snapshot[index][0]) != int(cats[index].id):
			return false
	return true

func _build_rows(cats: Array) -> void:
	_clear(_rows)
	_snapshot.clear()
	var lines := maxi(1, ceili(cats.size() / float(PER_ROW)))
	_indicator.visible = lines > 1
	_marker.size.y = _indicator.size.y / lines
	_rows.size.y = lines * ROW_HEIGHT + 7
	_rows.queue_redraw()
	_body.custom_minimum_size = Vector2(720, 615 + (lines - 1) * ROW_HEIGHT)
	for i in cats.size():
		var id := int(cats[i].id)
		var width := mini(PER_ROW, cats.size() - (i / PER_ROW) * PER_ROW)
		var x := 360 - width * 66 + (i % PER_ROW) * 132
		var row := _button(_rows, "CatRow%d" % id, Rect2(x, (i / PER_ROW) * ROW_HEIGHT, 132, ROW_HEIGHT), show_profile.bind(id))
		row.mouse_filter = MOUSE_FILTER_PASS
		_snapshot.append([])

func refresh() -> void:
	if not visible:
		return
	var cats := GameState.cats
	var count := cats.size()
	_capacity.text = "%d / %d" % [count, 4 + GameState.house_level]
	_stock.text = "猫粮   %d 份" % GameState.food_stock
	_empty.visible = count == 0
	_detail.visible = count > 0
	_portrait.visible = count > 0
	for arrow in _arrows:
		arrow.visible = count > 1
	if GameState.get_cat(_current).is_empty():
		_current = int(cats[0].id) if count else -1
		if _selected >= 0:
			_back()
			return
	if not _same_order(cats):
		_build_rows(cats)
	# Keep buttons stable during the simulation's one-second refresh.
	for i in count:
		var cat: Dictionary = cats[i]
		var current := int(cat.id) == _current
		var states := _states(cat)
		var fields := [cat.id, cat.name, cat.breed, states, int(cat.satiety) < 60, current]
		if _snapshot[i] != fields:
			var row := _rows.get_child(i) as Button
			_clear(row)
			_draw_row(row, cat, current, states[0])
			_snapshot[i] = fields
		if current:
			var details := fields + [cat.tier, cat.quality, cat.trait, cat.satiety, cat.health,
				cat.mood, cat.bond, _selected, GameState.food_stock, GameState.toy_uses]
			if _detail.get_meta("fields", []) != details:
				_draw_selected(cat, states)
				_detail.set_meta("fields", details)

func _draw_row(row: Button, cat: Dictionary, current: bool, state: Array) -> void:
	if current:
		_put(row, Marker.new(), Rect2(0, 0, 132, ROW_HEIGHT))
	else:
		_plate(row, Rect2(16, 29, 100, 100), UI.PAPER, 50)
	_art(row, _tex(coat_for(cat)), Rect2(17, 26, 98, 99))
	var label := str(cat.name)
	if UI.font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x > 124:
		label = label.left(4) + "…"
	_text(row, label, Rect2(2, 138, 128, 36), 22, UI.INK if current else UI.MUTED).name = "CatName"
	if state[0] != "moon" or int(cat.satiety) < 60:
		var hungry: bool = state[0] == "moon"
		_plate(row, Rect2(90, 25, 38, 38), UI.YELLOW if hungry else UI.MINT, 19)
		_icon(row, "bowl" if hungry else state[0], 109, 44, 31)

func _draw_selected(cat: Dictionary, states: Array) -> void:
	_clear(_portrait)
	_clear(_stats)
	var coat := coat_for(cat)
	_art(_portrait, _tex(coat), Rect2(7, 27, 418, 423))
	_icon(_portrait, "shine", 100, 94, 39)
	_icon(_portrait, "heart_note", 357, 61, 116).name = "HeartNote"
	var title := str(cat.name)
	if _selected >= 0:
		title += " · " + str(cat.breed)
	var pts := 51 if _selected < 0 else 40
	while pts > 22 and _display.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pts).x > 587:
		pts -= 1
	var nameplate := _text(_stats, title, Rect2(48, 601 - CONTENT_Y, 624, 69), pts)
	nameplate.add_theme_font_override("font", _display)
	if title.length() <= 5:
		for sign_x in [-1, 1]:
			var side: int = 360 + sign_x * 177
			var mark := _icon(_stats, "paw", side, 669 - CONTENT_Y, 23)
			mark.self_modulate = Color("cbcbcb80")
			_plate(_stats, Rect2(52 if sign_x < 0 else 562, 668 - CONTENT_Y, 106, 2), "ddceb5", 1)
	_draw_meta(cat, states[0])
	for i in STATS.size():
		var stat: Array = STATS[i]
		var value := clampi(int(cat.get(stat[0], 0)), 0, 100)
		var x := 120 + i * 160
		var gauge := Gauge.new()
		gauge.name = str(stat[0]).capitalize() + "Bar"
		gauge.amount = value
		gauge.ink = Color(stat[3])
		_put(_stats, gauge, Rect2(x - 54, 735 - CONTENT_Y, 108, 108))
		_icon(gauge, stat[2], 54, 40, 49)
		_text(gauge, str(value), Rect2(11, 53, 86, 40), 27)
		_text(_stats, stat[1], Rect2(x - 54, 844 - CONTENT_Y, 108, 41), 23)
	if _selected >= 0:
		_draw_extra(cat, states)

func _draw_meta(cat: Dictionary, state: Array) -> void:
	var meta := "%d 阶  ·  %s" % [cat.tier, cat.quality]
	if _selected < 0:
		meta = str(cat.breed) + "  ·  " + meta
	var text_width := ceili(UI.font().get_string_size(meta, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x) + 5
	var stars := maxi(1, QUALITIES.find(cat.quality) + 1)
	var status_width := 58 + str(state[1]).length() * 23 if _selected < 0 else 0
	var x := 360 - (text_width + 12 + stars * 26 + status_width) / 2
	var y := 700 - CONTENT_Y
	_text(_stats, meta, Rect2(x, y - 20, text_width, 40), 23, UI.MUTED)
	x += text_width + 12
	for i in stars:
		_icon(_stats, "star", x + 12, y, 26)
		x += 26
	if _selected < 0:
		_icon(_stats, state[0], x + 31, y, 37)
		_text(_stats, state[1], Rect2(x + 55, y - 20, status_width - 54, 40), 23, state[2])

func _draw_extra(cat: Dictionary, states: Array) -> void:
	_clear(_extra)
	_text(_extra, str(cat.trait), Rect2(65, 31, 590, 58), 28)
	var half := UI.font().get_string_size(str(cat.trait), HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x / 2
	_icon(_extra, "leaf", 360 - half - 34, 61, 43).flip_h = true
	_icon(_extra, "leaf", 360 + half + 34, 61, 43)
	for i in states.size():
		var x := 360 - states.size() * 82 + i * 164
		var state: Array = states[i]
		_icon(_extra, state[0], x+33, 118, 41)
		_text(_extra, state[1], Rect2(x + 56, 96, 100, 44), 24, state[2])
	_icon(_extra, "food", 123, 196, 63)
	_text(_extra, "猫粮  %d 份" % GameState.food_stock, Rect2(157, 162, 165, 68), 24)
	_icon(_extra, "wand", 394, 196, 57)
	_text(_extra, "玩具剩余  %d 次" % GameState.toy_uses, Rect2(431, 162, 214, 68), 24)

func _feed_one() -> void:
	var cat := GameState.get_cat(_current)
	if cat.is_empty():
		return
	if int(cat.satiety) >= 100:
		_tell("%s 已经吃饱啦" % cat.name)
	elif GameState.feed(_current):
		_after_care("已喂食 %s，剩余猫粮 %d 份" % [cat.name, GameState.food_stock])
	else:
		_tell("猫粮不足，请前往商店补充")

func _play() -> void:
	if GameState.play(_current):
		_after_care("陪玩完成，玩具剩余 %d 次" % GameState.toy_uses)
	else:
		_tell("玩具次数不足，请前往商店补充")

func _after_care(message: String) -> void:
	care_changed.emit()
	var note := _portrait.get_node_or_null("HeartNote") as TextureRect
	if note and _current >= 0:
		note.pivot_offset = note.size * .5
		var pulse := note.create_tween()
		pulse.tween_property(note, "scale", Vector2.ONE * 1.17, .14).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(note, "scale", Vector2.ONE, .25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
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
