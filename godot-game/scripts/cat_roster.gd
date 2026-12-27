extends Control
## A window portrait with a scrollable shelf of owned cats and a separate record card.

signal care_changed

const SHEET := preload("res://assets/ui/cat_roster/roster.png")
const REGIONS := preload("res://assets/ui/cat_roster/regions.gd").REGIONS
const COATS := {
	"英短": "brit", "橘猫": "orange", "三花": "calico",
	"布偶": "rag", "金渐层": "gold", "银渐层": "silver",
	"缅因": "coon", "孟加拉豹猫": "bengal", "土耳其梵猫": "van",
	"暹罗": "siam", "奶牛猫": "tux", "玳瑁猫": "tortie",
	"临清狮子猫": "lion", "美短": "silver", "俄罗斯蓝猫": "brit",
	"挪威森林猫": "coon", "波斯猫": "lion", "伯曼猫": "rag",
	"阿比西尼亚猫": "gold", "雪鞋猫": "rag", "英国长毛猫": "brit",
	"西伯利亚猫": "silver", "索马里猫": "orange", "土耳其安哥拉猫": "lion",
	"尼伯龙猫": "brit", "埃及猫": "bengal", "褴褛猫": "calico",
	"沙特尔猫": "silver", "拉邦猫": "tortie", "金吉拉": "lion",
}
# Portraits and every animated pose use the same coat and colour variant.
# Keep these separate from breed IDs so no new motion sheets need downloading.
const TINTS := {
	"美短": Color("c2c6c8"), "俄罗斯蓝猫": Color("b1cff9"),
	"挪威森林猫": Color("cbd8ee"), "波斯猫": Color("f4d2ba"), "伯曼猫": Color("ffcfa6"),
	"阿比西尼亚猫": Color("cf9c80"), "雪鞋猫": Color("c7defe"), "英国长毛猫": Color("ffd1b9"),
	"西伯利亚猫": Color("f9c896"), "索马里猫": Color("d88470"), "土耳其安哥拉猫": Color("daeafa"),
	"尼伯龙猫": Color("919fc6"), "埃及猫": Color("a6c8ed"), "褴褛猫": Color("c0d2f0"),
	"沙特尔猫": Color("8499b1"), "拉邦猫": Color("caaca9"), "金吉拉": Color("ffe2a1"),
}
const QUALITIES := ["普通", "良好", "稀有", "臻品", "传说"]
const CafeEconomy := preload("res://scripts/cafe_economy.gd")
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
const SHELF_Y := 1001
const SHELF_HEIGHT := 186
const AVATAR_SIZE := Vector2(132, 179)
const SHELF_MARGIN := 30
const DRAG_THRESHOLD := 14.0
const SWIPE_DISTANCE := 58.0
const POINTER_NONE := -2
const POINTER_MOUSE := -1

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

# Keep the paper edge stationary as the avatars slide.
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
var _portrait: Button
var _portrait_art: Control
var _record: Button
var _arrows: Array[Button] = []
var _list: Control
var _capacity: Label
var _header_attraction: Label
var _sell_button: Button
var _sell_label: Label
var _indicator: Control
var _marker: Panel
var _shelf: Control
var _rows: Control
var _pointer := POINTER_NONE
var _start := Vector2.ZERO
var _start_offset := 0.0
var _dragging := false
var _sliding_shelf := false
var _return_tween: Tween
var _stock: Label
var _toys: Label
var _empty: Label
var _profile: Control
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
	_profile.hide()
	_build_header()
	_build_list()
	_build_detail()
	_feedback = _text(self, "", Rect2(60, 111, 600, 56), 22, UI.PAPER)
	_feedback.name = "CareFeedback"
	_feedback.add_theme_stylebox_override("normal", UI.box("272524ed", 28))
	_feedback.hide()
	_message_timer = Timer.new()
	_message_timer.one_shot = true
	_message_timer.timeout.connect(_feedback.hide)
	add_child(_message_timer)
	hidden.connect(_cancel_gesture)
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
	# The record has its own stationery, so opening it is distinct from browsing.
	_plate(_profile, Rect2(Vector2.ZERO, VIEW), "453e37a0", 0)
	_plate(_profile, Rect2(30, 68, 660, 1144), UI.PAPER, 40)
	_art(_profile, UI.banner(2), Rect2(30, 68, 660, 160))
	_plate(_profile, Rect2(240, 221, 240, 240), "ffefcd", 120)
	var title := _text(_profile, "猫咪档案", Rect2(226, 96, 268, 76), 46)
	title.add_theme_font_override("font", _display)
	_sell_button = _button(_profile, "SellCat", Rect2(500, 168, 158, 58), _sell_current)
	_plate(_sell_button, Rect2(0, 0, 158, 58), "f3c7b6", 29)
	_sell_label = _text(_sell_button, "出售", Rect2(4, 0, 150, 58), 22, "7d3429")
	for pane in [_list, _profile]:
		var key := "BackToList" if pane == _profile else "CloseRoster"
		var back := _button(pane, key, Rect2(52, 89, 96, 96) if pane == _profile else Rect2(13, 20, 96, 96), _back)
		_plate(back, Rect2(15, 15, 66, 66), UI.PAPER, 33)
		_icon(back, "back", 48, 48, 54)
	_art(_list, UI.icon("underline"), Rect2(233, 0, 254, 184))
	_put(_list, HeaderArt.new(), Rect2(0, 0, 720, 106))
	var caption := _text(_list, "我的猫咪", Rect2(238, 23, 244, 76), 45)
	caption.add_theme_font_override("font", _display)
	# Keep the selected cat's attraction in the title area. It is the key
	# management value and should remain visible before opening the profile.
	_plate(_list, Rect2(255, 101, 210, 42), "d9efe5", 21)
	_header_attraction = _text(_list, "吸引力  —", Rect2(260, 101, 200, 42), 21, "28594b")
	_header_attraction.name = "HeaderAttraction"
	_icon(_list, "cat_head", 569, 65, 48)
	_capacity = _text(_list, "", Rect2(591, 37, 111, 56), 27)
	for direction in [-1, 1]:
		var arrow := _button(self, "PrevCat" if direction < 0 else "NextCat",
			Rect2(312 + direction * 292, 304, 96, 96), _cycle.bind(direction))
		_plate(arrow, Rect2(18, 18, 60, 60), UI.PAPER, 30)
		_icon(arrow, "next", 48, 48, 47).flip_h = direction < 0
		_arrows.append(arrow)
	_empty = _text(self, "猫舍还有空位，去宠物市场看看吧", Rect2(51, 656, 618, 96), 28)

func _build_list() -> void:
	_shelf = Shelf.new()
	_shelf.name = "CatScroll"
	_shelf.clip_contents = true
	_put(_list, _shelf, Rect2(0, SHELF_Y, VIEW.x, SHELF_HEIGHT))
	_rows = Control.new()
	_put(_shelf, _rows, Rect2(0, 0, VIEW.x, AVATAR_SIZE.y))
	_indicator = Control.new()
	_put(_shelf, _indicator, Rect2(277, 179, 166, 5))
	_plate(_indicator, Rect2(Vector2.ZERO, _indicator.size), "daccb5", 3)
	_marker = Panel.new()
	_marker.add_theme_stylebox_override("panel", UI.box("918775", 3))
	_put(_indicator, _marker, Rect2(0, 0, 42, 5))
	_plate(_list, Rect2(0, 1187, 720, 93), "f1e8d6", 0)
	_icon(_list, "food", 60, 1222, 60)
	_stock = _text(_list, "", Rect2(91, 1192, 146, 60), 23)
	_icon(_list, "wand", 277, 1222, 54)
	_toys = _text(_list, "", Rect2(310, 1192, 142, 60), 23)
	var batch := _button(_list, "FeedAll", Rect2(468, 1187, 229, 84), func(): _after_care(feed_all()))
	_plate(batch, Rect2(4, 3, 219, 64), UI.INK, 32)
	_icon(batch, "paw", 43, 35, 32)
	_text(batch, "一键喂食", Rect2(60, 7, 139, 56), 25, UI.PAPER)

func _slide_shelf(offset: float) -> void:
	var overflow := _rows.size.x - _shelf.size.x
	_rows.position.x = -clampf(offset, 0, overflow)
	if overflow > 0:
		_marker.position.x = (_indicator.size.x - _marker.size.x) * -_rows.position.x / overflow

func _reveal_selected() -> void:
	var row := _rows.get_node_or_null("CatRow%d" % _current) as Button
	if row:
		var lower := row.get_rect().end.x + SHELF_MARGIN - _shelf.size.x
		var upper := row.position.x - SHELF_MARGIN
		_slide_shelf(clampf(-_rows.position.x, lower, upper))

func _build_detail() -> void:
	_portrait = _button(_list, "OpenProfile", Rect2(130, 126, 460, 430), _open_current)
	_portrait_art = Control.new()
	_put(_portrait, _portrait_art, Rect2(Vector2.ZERO, _portrait.size))
	_record = _button(_list, "ViewRecord", Rect2(529, 592, 166, 86), _open_current)
	_plate(_record, Rect2(8, 13, 144, 60), "fae9bf", 30)
	_icon(_record, "note", 40, 42, 44)
	_text(_record, "档案", Rect2(65, 17, 72, 50), 27)
	_detail = Control.new()
	_put(_list, _detail, Rect2(0, CONTENT_Y, 720, 429))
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
	_extra = Control.new()
	_put(_profile, _extra, Rect2(0, 588, 720, 590))

func show_list() -> void:
	_current = -1 if GameState.cats.is_empty() else int(GameState.cats[0].id)
	show()
	_show_page(false)
	_slide_shelf(0)

func _show_page(viewing: bool) -> void:
	_cancel_gesture()
	_profile.visible = viewing
	_list.visible = not viewing
	_feedback.hide()
	_feedback.position.y = 72 if viewing else 111
	var parent := _profile if viewing else _list
	if _portrait.get_parent() != parent:
		_portrait.reparent(parent, false)
		_detail.reparent(parent, false)
	_portrait.position = Vector2(228, 188) if viewing else Vector2(130, 126)
	_portrait.scale = Vector2.ONE * .58 if viewing else Vector2.ONE
	_portrait.disabled = viewing
	_portrait.mouse_default_cursor_shape = CURSOR_ARROW if viewing else CURSOR_POINTING_HAND
	for arrow in _arrows:
		var direction := -1 if arrow.name == "PrevCat" else 1
		arrow.position.x = 312 + direction * (237 if viewing else 292)
		arrow.get_child(0).add_theme_stylebox_override("panel", UI.box(UI.SOFT if viewing else UI.PAPER, 30))
	refresh()

func _open_current() -> void:
	show_profile(_current)

func show_profile(id: int) -> void:
	if GameState.get_cat(id).is_empty():
		return
	if _current != id:
		_select_cat(id)
	_show_page(true)

func _select_cat(id: int) -> void:
	var cat := GameState.get_cat(id)
	if cat.is_empty():
		return
	_current = id
	_feedback.hide()
	refresh()
	_reveal_selected()

func _cycle(direction: int) -> void:
	var cats := GameState.cats
	if cats.size() < 2:
		return
	var index := cats.find(GameState.get_cat(_current))
	_select_cat(int(cats[posmod(index + direction, cats.size())].id))

func _back() -> void:
	if _profile.visible:
		_show_page(false)
	else:
		hide()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()
		return
	# Godot also sends an emulated mouse event for a real touch.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	if not touch and not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		return
	var pointer: int = event.index if touch else POINTER_MOUSE
	var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	var button := event is InputEventScreenTouch or event is InputEventMouseButton
	if button and event.pressed and _pointer == POINTER_NONE:
		_pointer = pointer
		_start = point
		_sliding_shelf = _list.visible and _indicator.visible and _shelf.get_rect().has_point(point)
		_start_offset = -_rows.position.x
	elif pointer == _pointer:
		if button and event.canceled:
			_cancel_gesture()
			return
		_move_gesture(point - _start, button and not event.pressed)

func _move_gesture(delta: Vector2, released: bool) -> void:
	if not _dragging and delta.length() >= DRAG_THRESHOLD:
		# Cancel the button press even if the finger comes back to the same button.
		propagate_notification(NOTIFICATION_SCROLL_BEGIN)
		_dragging = true
		if _return_tween:
			_return_tween.kill()
	var can_cycle := _start.y >= 116 and _start.y < SHELF_Y + SHELF_HEIGHT and GameState.cats.size() > 1
	var horizontal := absf(delta.x) > absf(delta.y)
	if _dragging and horizontal:
		if _sliding_shelf:
			_slide_shelf(_start_offset - delta.x)
		elif can_cycle:
			_portrait_art.position.x = clampf(delta.x * .45, -82, 82)
	if not released:
		return
	_pointer = POINTER_NONE
	if _dragging:
		propagate_notification(NOTIFICATION_SCROLL_END)
		_dragging = false
		if not _sliding_shelf and can_cycle and horizontal and absf(delta.x) >= SWIPE_DISTANCE:
			_cycle(1 if delta.x < 0 else -1)
			_portrait_art.position.x = -_portrait_art.position.x
		if _portrait_art.position.x != 0:
			_return_tween = create_tween()
			_return_tween.tween_property(_portrait_art, "position:x", 0.0, .16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _cancel_gesture() -> void:
	_pointer = POINTER_NONE
	if _dragging:
		propagate_notification(NOTIFICATION_SCROLL_END)
		_dragging = false
	if _return_tween:
		_return_tween.kill()
	_portrait_art.position.x = 0

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		_cancel_gesture()

func _tell(message: String) -> void:
	_feedback.text = message
	_feedback.show()
	_message_timer.start(1.7)

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

static func coat_for(cat: Dictionary) -> String:
	var breed := GameState.canonical_breed(str(cat.get("breed", "")))
	if COATS.has(breed):
		return COATS[breed]
	return ["calico", "tux", "brit", "orange"][posmod(int(cat.get("id", 0)), 4)]

static func tint_for(cat: Dictionary) -> Color:
	return TINTS.get(cat.get("breed", ""), Color.WHITE)

static func tint_button_icon(button: Button, cat: Dictionary) -> void:
	var tint := tint_for(cat)
	if tint == Color.WHITE:
		return
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var key := "icon_%s_color" % state
		button.add_theme_color_override(key, button.get_theme_color(key) * tint)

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
	var width := cats.size() * AVATAR_SIZE.x
	_rows.size.x = maxf(_shelf.size.x, width + 2 * SHELF_MARGIN)
	_indicator.visible = _rows.size.x > _shelf.size.x
	_marker.size.x = _indicator.size.x * _shelf.size.x / _rows.size.x
	for i in cats.size():
		var id := int(cats[i].id)
		var x := (_rows.size.x - width) * .5 + i * AVATAR_SIZE.x
		_button(_rows, "CatRow%d" % id, Rect2(Vector2(x, 0), AVATAR_SIZE), _select_cat.bind(id))
		_snapshot.append([])
	_reveal_selected()

func refresh() -> void:
	if not visible:
		return
	var cats := GameState.cats
	var count := cats.size()
	_capacity.text = "%d / %d" % [count, GameState.house_capacity()]
	if count > 0 and not GameState.get_cat(_current).is_empty():
		_header_attraction.text = "吸引力  %s" % CafeEconomy.attraction_text(GameState.get_cat(_current))
	else:
		_header_attraction.text = "吸引力  —"
	_stock.text = "猫粮   %d 份" % GameState.food_stock
	_toys.text = "玩具   %d 次" % GameState.toy_uses
	_empty.visible = count == 0
	_detail.visible = count > 0
	_portrait.visible = count > 0
	_record.visible = count > 0
	for arrow in _arrows:
		arrow.visible = count > 1
	if GameState.get_cat(_current).is_empty():
		_current = int(cats[0].id) if count else -1
		if _profile.visible:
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
				cat.mood, cat.bond, cat.get("traits", []), cat.get("trait_ranks", {}), cat.get("attraction_roll", 1.0),
				cat.get("upgrade_spent", 0), _profile.visible, GameState.food_stock, GameState.toy_uses, CafeEconomy.level(cat)]
			if _profile.visible:
				details.append_array([GameState.coins])
			if _detail.get_meta("fields", []) != details:
				_draw_selected(cat, states)
				_detail.set_meta("fields", details)

func _draw_row(row: Button, cat: Dictionary, current: bool, state: Array) -> void:
	if current:
		_put(row, Marker.new(), Rect2(Vector2.ZERO, AVATAR_SIZE))
	else:
		_plate(row, Rect2(16, 29, 100, 100), UI.PAPER, 50)
	_art(row, _tex(coat_for(cat)), Rect2(17, 26, 98, 99)).self_modulate = tint_for(cat)
	var label := str(cat.name)
	if UI.font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x > 124:
		label = label.left(4) + "…"
	_text(row, label, Rect2(2, 138, 128, 36), 22, UI.INK if current else UI.MUTED).name = "CatName"
	if state[0] != "moon" or int(cat.satiety) < 60:
		var hungry: bool = state[0] == "moon"
		_plate(row, Rect2(90, 25, 38, 38), UI.YELLOW if hungry else UI.MINT, 19)
		_icon(row, "bowl" if hungry else state[0], 109, 44, 31)

func _draw_selected(cat: Dictionary, states: Array) -> void:
	_clear(_portrait_art)
	_clear(_stats)
	var coat := coat_for(cat)
	_art(_portrait_art, _tex(coat), Rect2(7, 27, 418, 423)).self_modulate = tint_for(cat)
	_icon(_portrait_art, "shine", 50, 94, 39)
	_icon(_portrait_art, "heart_note", 385, 61, 116).name = "HeartNote"
	var title := str(cat.name)
	var viewing := _profile.visible
	if viewing:
		title += " · " + str(cat.breed)
	var pts := 40 if viewing else 51
	var limit := 594 if viewing else 325
	while pts > 22 and _display.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pts).x > limit:
		pts -= 1
	var nameplate := _text(_stats, title, Rect2(360 - limit * .5, (465 if viewing else 601) - CONTENT_Y, limit, 69), pts)
	nameplate.add_theme_font_override("font", _display)
	if not viewing:
		var badge := Rect2(45, 608 - CONTENT_Y, 114, 54)
		_plate(_stats, badge, "d9efe5", 27)
		_text(_stats, "Lv.%d" % CafeEconomy.level(cat), badge, 26, "28594b").name = "WindowLevel"
	if not viewing and title.length() <= 4:
		var half := _display.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pts).x * .5
		for sign_x in [-1, 1]:
			var mark := _icon(_stats, "paw", 360 + sign_x * (half + 38), 638 - CONTENT_Y, 33)
			mark.self_modulate = Color("cbcbcb80")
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
	if viewing:
		_draw_extra(cat, states)

func _draw_meta(cat: Dictionary, state: Array) -> void:
	var meta := "%d 阶  ·  %s" % [cat.tier, cat.quality]
	if not _profile.visible:
		meta = str(cat.breed) + "  ·  " + meta
	var text_width := ceili(UI.font().get_string_size(meta, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x) + 5
	var stars := maxi(1, QUALITIES.find(cat.quality) + 1)
	var badge_width := 258 if _profile.visible else 58 + str(state[1]).length() * 23
	var x := 360 - (text_width + 12 + stars * 26 + badge_width) / 2
	var y := (554 if _profile.visible else 700) - CONTENT_Y
	_text(_stats, meta, Rect2(x, y - 20, text_width, 40), 23, UI.MUTED)
	x += text_width + 12
	for i in stars:
		_icon(_stats, "star", x + 12, y, 26)
		x += 26
	if _profile.visible:
		var badge := Rect2(x + 18, y - 23, badge_width - 18, 46)
		_plate(_stats, badge, "d9efe5", 23)
		var attraction := _text(_stats, "猫咖吸引力  %s" % CafeEconomy.attraction_text(cat), badge, 25, "28594b")
		attraction.name = "CafeAttraction"
		attraction.mouse_filter = Control.MOUSE_FILTER_STOP
		attraction.tooltip_text = "初始吸引力范围：%s" % CafeEconomy.attraction_range_text(cat)
		attraction.gui_input.connect(func(event: InputEvent) -> void:
			if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
				_tell("同品质同品阶初始范围：%s" % CafeEconomy.attraction_range_text(cat)))
	else:
		_icon(_stats, state[0], x + 31, y, 37)
		_text(_stats, state[1], Rect2(x + 55, y - 20, badge_width - 54, 40), 23, state[2])

func _draw_extra(cat: Dictionary, states: Array) -> void:
	_clear(_extra)
	_plate(_extra, Rect2(65, 0, 590, 128), "f7f0e1", 35)
	var tags: Array = cat.get("traits", [cat.get("trait", "亲人")])
	var tag_parts := PackedStringArray()
	var ranks: Dictionary = cat.get("trait_ranks", {})
	for item in tags:
		var tag := String(item)
		var rank := clampi(int(ranks.get(tag, 1)), 1, 5)
		tag_parts.append("%s %s" % [tag, "★".repeat(rank)])
	# Keep a tag and its stars together, including six five-star traits.
	var columns := 2 if tag_parts.size() == 4 else 3
	var rows := PackedStringArray()
	for start in range(0, tag_parts.size(), columns):
		rows.append("  ·  ".join(tag_parts.slice(start, start + columns)))
	var tag_text := "\n".join(rows)
	var pts := 19
	while pts > 14 and UI.font().get_multiline_string_size(tag_text, HORIZONTAL_ALIGNMENT_CENTER, -1, pts).x > 506:
		pts -= 1
	var tag_label := _text(_extra, tag_text, Rect2(102, 2, 516, 66), pts)
	tag_label.name = "PersonalityTags"
	tag_label.add_theme_constant_override("line_spacing", 0)
	_icon(_extra, "leaf", 87, 36, 39).flip_h = true
	_icon(_extra, "leaf", 633, 36, 39)
	for i in states.size():
		var x := 360 - states.size() * 74 + i * 148
		var state: Array = states[i]
		_icon(_extra, state[0], x+29, 89, 41)
		_text(_extra, state[1], Rect2(x + 50, 67, 97, 44), 23, state[2])
	_draw_upgrade(cat)
	_icon(_extra, "food", 123, 564, 57)
	_text(_extra, "猫粮  %d 份" % GameState.food_stock, Rect2(157, 536, 165, 56), 24)
	_icon(_extra, "wand", 394, 564, 53)
	_text(_extra, "玩具剩余  %d 次" % GameState.toy_uses, Rect2(431, 536, 214, 56), 24)

func _sell_current() -> void:
	var cat := GameState.get_cat(_current)
	if cat.is_empty():
		return
	var price := GameState.sell_cat(_current)
	if price <= 0:
		_tell("当前猫咪正在繁育、治疗或派遣中，暂时不能出售")
		return
	_tell("已出售 %s，获得 %d 金币" % [cat.name, price])
	_current = -1 if GameState.cats.is_empty() else int(GameState.cats[0].id)
	_show_page(false)
	care_changed.emit()

func _draw_upgrade(cat: Dictionary) -> void:
	var level := CafeEconomy.level(cat)
	var cost := CafeEconomy.upgrade_cost(cat)
	if _sell_label:
		_sell_label.text = "出售  %d" % CafeEconomy.sell_price(cat)
	_plate(_extra, Rect2(65, 416, 590, 108), "f7f0e1", 32)
	_text(_extra, "Lv.%d" % level, Rect2(80, 425, 100, 43), 29).name = "CatLevel"
	_icon(_extra, "coin", 207, 446, 37)
	_text(_extra, str(GameState.coins), Rect2(235, 425, 135, 43), 24, UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var fee := CafeEconomy.interaction_fee(cat)
	if cost == 0:
		_text(_extra, "互动  %d 金币/次" % fee, Rect2(76, 467, 294, 43), 23, UI.MUTED)
		_text(_extra, "已满级", Rect2(380, 432, 257, 76), 28, "28594b").name = "MaxLevel"
		return
	_text(_extra, "下级吸引力  %s" % CafeEconomy.attraction_text(cat, 1), Rect2(76, 467, 294, 43), 24, "28594b").name = "NextAttraction"
	var upgrade := _button(_extra, "UpgradeCat", Rect2(380, 432, 257, 76), _upgrade.bind(int(cat.id), level))
	_plate(upgrade, Rect2(0, 0, 257, 76), UI.YELLOW if GameState.coins >= cost else "e7dfcf", 38)
	_text(upgrade, "升级  ·  %d 金币" % cost, Rect2(4, 4, 249, 36), 23)
	var next_fee := CafeEconomy.interaction_fee(cat, 1)
	_text(upgrade, "互动 %d → %d 金币/次" % [fee, next_fee], Rect2(4, 39, 249, 30), 18, UI.MUTED).name = "NextFee"

func _upgrade(id: int, level: int) -> void:
	if not _profile.visible or _current != id:
		return
	var cat := GameState.get_cat(id)
	if cat.is_empty() or CafeEconomy.level(cat) != level:
		return
	if GameState.upgrade_cat(id, level):
		care_changed.emit()
		_tell("升级成功    猫咖吸引力  %s" % CafeEconomy.attraction_text(cat))
	else:
		_tell("金币不足，暂时无法升级")
	refresh()

func _feed_one() -> void:
	var cat := GameState.get_cat(_current)
	if cat.is_empty():
		return
	var before := cat.duplicate()
	if int(cat.satiety) >= 100:
		_tell("%s 已经吃饱啦" % cat.name)
	elif GameState.feed(_current):
		_after_care("剩余猫粮 %d 份" % GameState.food_stock, before)
	else:
		_tell("猫粮不足，请前往商店补充")

func _play() -> void:
	var before := GameState.get_cat(_current).duplicate()
	if GameState.play(_current):
		_after_care("玩具剩余 %d 次" % GameState.toy_uses, before)
	else:
		_tell("玩具次数不足，请前往商店补充")

func _after_care(message: String, before := {}) -> void:
	care_changed.emit()
	# Use real differences after caps, e.g. a meal at 95 satiety grants only 5.
	if not before.is_empty():
		var cat := GameState.get_cat(_current)
		var changes := PackedStringArray()
		for stat in STATS:
			var gain := int(cat[stat[0]]) - int(before[stat[0]])
			if gain > 0:
				changes.append("%s +%d" % [stat[1], gain])
		if changes.size() <= 2:
			changes.append(message)
		message = "    ".join(changes)
	var note := _portrait_art.get_node_or_null("HeartNote") as TextureRect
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
