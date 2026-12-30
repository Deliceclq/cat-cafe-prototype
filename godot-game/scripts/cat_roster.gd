extends Control
## A window portrait with a scrollable shelf of owned cats and a separate record card.

signal care_changed
signal rename_requested(cat_id: int)
signal guide_chosen(step: Dictionary)
# Emitted when the profile's own back button closes the record.  The caller
# can restore the page that opened the profile instead of always landing on
# the general cat list.
signal profile_closed
const Guide = preload("res://scripts/first_steps.gd")

const Portrait := preload("res://scripts/cat_portrait.gd")
const QUALITIES := ["普通", "良好", "稀有", "臻品", "传说"]
const FALLBACK_BREEDS := ["三花", "奶牛猫", "英短", "橘猫"]
# Keep stars readable even when the five rank colours look alike.
const TRAIT_COLORS := preload("res://scripts/flat_ui.gd").QUALITY_COLORS
const CafeEconomy := preload("res://scripts/cafe_economy.gd")
const Bond := preload("res://scripts/bond.gd")
const Genetics := preload("res://scripts/breeding.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Regulars := preload("res://scripts/cafe_regulars.gd")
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
var _refund_label: Label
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
var _rename: Button
var _stats: Control
var _extra: Control
var _feedback: Label
var _tip: Button
var _message_timer: Timer
var _snapshot: Array = []
var _guide: Button
var _guide_step := {}
var _guided := false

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
	_guide = _button(_list, "CareGuide", Rect2(151, 153, 418, 66), _guide_pressed)
	_plate(_guide, Rect2(0, 0, 418, 66), "fffaf0fa", 33)
	_icon(_guide, "paw", 35, 33, 44)
	_text(_guide, "", Rect2(61, 5, 346, 56), 23, "276454").name = "Prompt"
	_guide.hide()
	_tip = _button(self, "CloseTraitTip", Rect2(Vector2.ZERO, VIEW), _hide_tip)
	_tip.hide()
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
	# Selling a cat is irreversible, so the profile button always opens a
	# secondary confirmation sheet instead of removing it immediately.
	_sell_button = _button(_profile, "SellCat", Rect2(502, 154, 176, 68), _ask_sell_current)
	_plate(_sell_button, Rect2(0, 0, 176, 68), "f3c7b6", 24)
	_sell_label = _text(_sell_button, "出售", Rect2(6, 0, 164, 68), 22, "7d3429")
	_sell_label.name = "SaleTotal"
	_refund_label = _text(_sell_button, "", Rect2(6, 34, 164, 29), 18, "7d3429")
	_refund_label.name = "UpgradeRefund"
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
	# Keep this touch target alive when the one-second refresh rebuilds the stats.
	_rename = _button(_detail, "RenameCat", Rect2(), _request_rename)
	_art(_rename, UI.FEATHER, Rect2(0, 0, 34, 34)).name = "Feather"
	var feed := _button(_detail, "FeedCat", Rect2(57, 906 - CONTENT_Y, 293, 78), _feed_one)
	_plate(feed, Rect2(0, 0, 293, 78), UI.YELLOW, 39)
	_icon(feed, "bowl", 103, 39, 58)
	_text(feed, "喂食", Rect2(139, 4, 84, 70), 31)
	var play := _button(_detail, "PlayCat", Rect2(370, 906 - CONTENT_Y, 293, 78), _play)
	_plate(play, Rect2(0, 0, 293, 78), UI.MINT, 39)
	_icon(play, "wand", 100, 39, 59)
	_text(play, "陪玩", Rect2(137, 4, 84, 70), 31)
	for button in [feed, play]:
		var stock := _text(button, "", Rect2(216, 16, 66, 46), 19, "574932")
		stock.name = "Stock"
		stock.add_theme_stylebox_override("normal", UI.box("fffaf0aa", 23))
		stock.hide()
	_extra = Control.new()
	_put(_profile, _extra, Rect2(0, 588, 720, 590))

func show_list() -> void:
	_guided = false
	var first := -1 if GameState.cats.is_empty() else int(GameState.cats[0].id)
	_current = int(GameState.care_wish().get("id", first))
	show()
	_show_page(false)
	_slide_shelf(0)
	_reveal_selected()

func follow_guide(id: int) -> void:
	_guided = true
	_select_cat(id)

func _guide_pressed() -> void:
	if _guide_step.is_empty():
		return
	if _guide_step.action in ["feed", "play"]:
		if _current != _guide_step.id:
			_select_cat(_guide_step.id)
		else:
			_tell("点下方黄色的「喂食」" if _guide_step.action == "feed" else "点下方绿色的「陪玩」")
		return
	var step := _guide_step
	hide()
	guide_chosen.emit(step)

func _update_guide() -> void:
	_guide.visible = _guided and GameState.guide_active() and _list.visible
	if not _guide.visible:
		return
	_guide_step = Guide.next("cafe")
	if _guide_step.is_empty():
		_guide.hide()
		return
	var line := str(_guide_step.title) + "  ›"
	if _guide_step.action in ["feed", "play"]:
		if _current == _guide_step.id:
			line = "点下方「喂食」  ·  +5 经验" if _guide_step.action == "feed" else "点下方「陪玩」  ·  +5 经验"
		else:
			line = "下一只  ·  " + str(GameState.get_cat(_guide_step.id).name).left(6) + "  ›"
	_guide.get_node("Prompt").text = line

func _show_page(viewing: bool) -> void:
	_hide_tip()
	_cancel_gesture()
	_profile.visible = viewing
	_list.visible = not viewing
	_detail.get_node("FeedCat/Stock").visible = viewing
	_detail.get_node("PlayCat/Stock").visible = viewing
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

func _request_rename() -> void:
	_cancel_gesture()
	_feedback.hide()
	rename_requested.emit(_current)

func show_profile(id: int, show_bond := false) -> void:
	if GameState.get_cat(id).is_empty():
		return
	if _current != id:
		_select_cat(id)
	_show_page(true)
	if show_bond:
		_care_info(3)

func _select_cat(id: int) -> void:
	_hide_tip()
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
	if _tip.visible:
		_hide_tip()
		return
	if _profile.visible:
		_show_page(false)
		profile_closed.emit()
	else:
		hide()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()
		return
	if _tip.visible:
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

func _tell(message: String, seconds := 1.7) -> void:
	_feedback.text = message
	_feedback.show()
	_message_timer.start(seconds)

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

static func coat_for(cat: Dictionary) -> String:
	var breed := GameState.canonical_breed(str(cat.get("breed", "")))
	var index := GameState.BREEDS.find(breed)
	if index == -1:
		var slot := posmod(int(cat.get("id", 0)), FALLBACK_BREEDS.size())
		index = GameState.BREEDS.find(FALLBACK_BREEDS[slot])
	# Saved cats use names, market offers use ranks (floats after a JSON round-trip).
	var quality := str(cat.get("quality", "普通"))
	var rank := int(quality.to_float()) if quality.is_valid_float() else GameState.quality_rank(quality)
	if rank < 1 or rank > QUALITIES.size():
		rank = 1
	return str(index * QUALITIES.size() + rank - 1)

static func variant_for(cat: Dictionary) -> Color:
	if cat.get("coat_variant", "") == "":
		return Color.TRANSPARENT
	return Genetics.rare_color(GameState.canonical_breed(str(cat.get("breed", ""))))

static func eye_layer_for(cat: Dictionary) -> int:
	return 0 if cat.get("odd_eyes", false) else -1

static func portrait_for(cat: Dictionary, hd := false) -> Texture2D:
	return portrait_id(int(coat_for(cat)), variant_for(cat), eye_layer_for(cat), hd)

static func portrait_id(id: int, rare := Color.TRANSPARENT, eyes := -1, hd := false) -> Texture2D:
	return Portrait.portrait(id, rare, eyes, hd)

static func prepare_roster() -> void:
	if not OS.has_feature("web") or GameState.cats.is_empty():
		return
	var wish := GameState.care_wish()
	if not wish.is_empty():
		Portrait.prepare(int(coat_for(GameState.get_cat(wish.id))))
	for cat in GameState.cats.slice(0, 8):
		Portrait.prepare(int(coat_for(cat)))

func _stand(parent: Control, cat: Dictionary, area: Rect2, avatar := false) -> void:
	var art := Portrait.new()
	art.name = "StandingCat"
	art.setup(int(coat_for(cat)), variant_for(cat), eye_layer_for(cat), avatar)
	_put(parent, art, area)

static func tint_button_icon(button: Button, cat: Dictionary) -> void:
	button.icon = portrait_for(cat)

func _states(cat: Dictionary) -> Array:
	var states := []
	if cat.get("treatment", false):
		states.append(["health", "治疗中", "357966"])
	elif cat.sick:
		states.append(["health", "生病待治", "b34033"])
	if cat.breeding:
		states.append(["note", "繁育中", "a34f6c"])
	if cat.at_cafe:
		states.append(["to_cafe", "营业中", "376654"])
	if cat.dispatching:
		states.append(["dispatch", "派遣中", "396877"])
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
	_update_guide()
	var cats := GameState.cats
	var count := cats.size()
	_capacity.text = "%d / %d" % [count, GameState.house_capacity()]
	if count > 0 and not GameState.get_cat(_current).is_empty():
		_header_attraction.text = "吸引力  %s" % CafeEconomy.attraction_text(GameState.get_cat(_current))
	else:
		_header_attraction.text = "吸引力  —"
	_stock.text = "猫粮   %d 份" % (GameState.food_stock + GameState.premium_food)
	_toys.text = "玩具   %d 次" % (GameState.toy_uses + GameState.premium_toys)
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
	var request := GameState.care_wish()
	for i in count:
		var cat: Dictionary = cats[i]
		var current := int(cat.id) == _current
		var states := _states(cat)
		var wish := request if int(request.get("id", -1)) == int(cat.id) else {}
		var fields := [cat.id, cat.name, cat.breed, cat.quality, states, int(cat.satiety) < 60, current,
			cat.get("coat_variant", ""), cat.get("odd_eyes", false), wish]
		if _snapshot[i] != fields:
			var row := _rows.get_child(i) as Button
			_clear(row)
			_draw_row(row, cat, current, states[0])
			if not wish.is_empty():
				_plate(row, Rect2(4, 26, 40, 40), "ffe0d8", 20)
				_icon(row, "bond", 24, 46, 32).name = "WishHeart"
			_snapshot[i] = fields
		if current:
			var details := fields + [cat.tier, cat.trait, cat.satiety, cat.health,
				cat.mood, cat.bond, cat.get("traits", []), cat.get("trait_ranks", {}).duplicate(), cat.get("attraction_roll", 1.0),
				cat.get("trained_tag", ""), cat.get("specialty", ""),
				cat.get("upgrade_spent", 0), _profile.visible, GameState.food_stock, GameState.toy_uses,
				GameState.premium_food, GameState.premium_toys, CafeEconomy.level(cat)]
			if _profile.visible:
				details.append_array([GameState.coins, Regulars.profile(cat), GameState.unlocked("market"), count])
			if _detail.get_meta("fields", []) != details:
				_draw_selected(cat, states, wish)
				_detail.set_meta("fields", details)

func _draw_row(row: Button, cat: Dictionary, current: bool, state: Array) -> void:
	if current:
		_put(row, Marker.new(), Rect2(Vector2.ZERO, AVATAR_SIZE))
	else:
		_plate(row, Rect2(16, 29, 100, 100), UI.PAPER, 50)
	_stand(row, cat, Rect2(17, 27, 98, 98), true)
	var label := str(cat.name)
	var pts := 20 if label.length() == GameState.Names.LIMIT else 22
	if UI.font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pts).x > 124:
		label = label.left(4) + "…"
	_text(row, label, Rect2(2, 138, 128, 36), pts, UI.INK if current else UI.MUTED).name = "CatName"
	if state[0] != "moon" or int(cat.satiety) < 60:
		var hungry: bool = state[0] == "moon"
		_plate(row, Rect2(90, 25, 38, 38), UI.YELLOW if hungry else UI.MINT, 19)
		_icon(row, "bowl" if hungry else state[0], 109, 44, 31)

func _draw_selected(cat: Dictionary, states: Array, wish: Dictionary) -> void:
	_clear(_stats)
	var viewing := _profile.visible
	var two_rows: bool = cat.get("traits", []).size() > 3
	var art := Rect2(7, 32, 418, 418)
	if not viewing and two_rows:
		art = Rect2(26, 27, 380, 380)
	# A wallet update, feeding and opening the record must not restart the loop.
	var appearance_key := [cat.id, coat_for(cat), variant_for(cat), eye_layer_for(cat)]
	if _portrait_art.get_meta("appearance", []) != appearance_key:
		_clear(_portrait_art)
		_stand(_portrait_art, cat, art)
		_icon(_portrait_art, "shine", 50, 94, 39)
		_icon(_portrait_art, "heart_note", 385, 61, 116).name = "HeartNote"
		_portrait_art.set_meta("appearance", appearance_key)
	else:
		var standing := _portrait_art.get_node("StandingCat") as Portrait
		standing.position = art.position
		standing.size = art.size
	_portrait_art.get_node("HeartNote").visible = wish.is_empty()
	if not wish.is_empty():
		var x := 480 if viewing else 485
		var y := (226 if viewing else 155) - CONTENT_Y
		_plate(_stats, Rect2(x, y, 180, 78), "ffeadf", 25)
		_icon(_stats, "bond", x + 28, y + 23, 32)
		_text(_stats, wish.text, Rect2(x + 45, y + 2, 112, 39), 25, "813e36").name = "CareWish"
		_text(_stats, "额外亲密 +%d" % wish.bonus, Rect2(x + 6, y + 39, 168, 32), 21, "99523f")
	var title := str(cat.name)
	var appearance := Genetics.appearance(cat)
	if not appearance.is_empty():
		if viewing:
			appearance += " · 吸引力 +%d%%" % CafeEconomy.appearance_bonus(cat)
		var mark := Rect2(225, 423 - CONTENT_Y, 270, 43) if viewing else Rect2(26, 608 - CONTENT_Y, 168, 54)
		var detail := _text(_stats, appearance, mark, 20 if not viewing else 17, "704377")
		detail.name = "SpecialAppearance"
		detail.add_theme_stylebox_override("normal", UI.box("efe1f4", 24))
	if viewing:
		title += " · " + str(cat.breed)
	var pts := 40 if viewing else 51
	var limit := 550 if viewing else 228
	while pts > 22 and _display.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pts).x > limit:
		pts -= 1
	var name_y := (465 if viewing else 601) - CONTENT_Y
	var nameplate := _text(_stats, title, Rect2(360 - limit * .5, name_y, limit + 2, 69), pts)
	nameplate.name = "SelectedName"
	nameplate.add_theme_font_override("font", _display)
	var half := minf(limit, _display.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pts).x) * .5
	var span := maxf(91, half + 47)
	_rename.position = Vector2(360 - span, name_y - 10)
	_rename.size = Vector2(span * 2, 90)
	_rename.get_node("Feather").position = Vector2(span + half + 10, 28)
	var badge := Rect2(156, (171 if viewing else 101) - CONTENT_Y, 90, 42)
	var level := _text(_stats, "Lv.%d" % CafeEconomy.level(cat), badge, 22, "70502c")
	level.name = "CatLevel" if viewing else "WindowLevel"
	level.add_theme_stylebox_override("normal", UI.box("ffedbd", 21))
	if not viewing:
		_draw_traits(cat)
		var mark := _icon(_stats, "paw", 360 - half - 30, 638 - CONTENT_Y, 33)
		mark.self_modulate = Color("cbcbcb80")
	_draw_meta(cat, states)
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
		var caption := _text(_stats, stat[1], Rect2(x - 64, 844 - CONTENT_Y, 128, 41), 23)
		if stat[0] == "bond" and value >= 80:
			var ready: bool = cat.get("trained_tag", "") == "" or (value >= 100 and cat.get("specialty", "") == "")
			if ready:
				caption.text = "亲密 · 培养"
				caption.add_theme_font_size_override("font_size", 21)
				caption.add_theme_stylebox_override("normal", UI.box(UI.YELLOW, 20))
			elif cat.get("specialty", "") in Bond.SPECIALTIES:
				caption.text = "亲密 · " + str(cat.specialty).right(2)
				caption.add_theme_font_size_override("font_size", 21)
				caption.add_theme_stylebox_override("normal", UI.box("dbefe5", 20))
		_button(_stats, "CareInfo%d" % i, Rect2(x - 66, 730 - CONTENT_Y, 132, 155), _care_info.bind(i))
	if viewing:
		_draw_extra(cat, states)

func _draw_meta(cat: Dictionary, states: Array) -> void:
	var breed := "" if _profile.visible else str(cat.breed)
	var breed_width := ceili(UI.font().get_string_size(breed, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x) + 12 if not breed.is_empty() else 0
	var stars := maxi(1, QUALITIES.find(cat.quality) + 1)
	var badge_width := 0
	if not _profile.visible:
		for state in states:
			badge_width += 54 + str(state[1]).length() * 23
	var chip_width := 176 if _profile.visible else 158
	var width_needed := breed_width + chip_width + 12 + badge_width
	if width_needed + stars * 26 > 684:
		stars = 0
	var x := 360 - (width_needed + stars * 26) / 2
	var y := (554 if _profile.visible else 700) - CONTENT_Y
	if not breed.is_empty():
		_text(_stats, breed, Rect2(x, y - 20, breed_width - 7, 40), 23, UI.MUTED)
		x += breed_width
	UI.cat_badges(_stats, cat, Rect2(x, y - 18, chip_width, 36), 22)
	x += chip_width + 12
	for i in stars:
		_icon(_stats, "star", x + 12, y, 26)
		x += 26
	if _profile.visible:
		var badge := Rect2(255, 171 - CONTENT_Y, 240, 42)
		var attraction := _text(_stats, "猫咖吸引力  %s" % CafeEconomy.attraction_text(cat), badge, 22, "28594b")
		attraction.add_theme_stylebox_override("normal", UI.box("d9efe5", 21))
		attraction.name = "CafeAttraction"
		attraction.mouse_filter = Control.MOUSE_FILTER_STOP
		var details := "初始 %s（%s）" % [String.num(CafeEconomy.initial_attraction(cat), 2), CafeEconomy.attraction_range_text(cat)]
		var bonus := CafeEconomy.appearance_bonus(cat)
		if bonus:
			details += " · 特殊外观 +%d%%" % bonus
		attraction.tooltip_text = details
		attraction.gui_input.connect(func(event: InputEvent) -> void:
			if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
				_tell(details, 2.8))
	else:
		for state in states:
			var width := str(state[1]).length() * 23 + 5
			_icon(_stats, state[0], x + 26, y, 37)
			_text(_stats, state[1], Rect2(x + 49, y - 20, width, 40), 23, state[2])
			x += 49 + width

func _draw_traits(cat: Dictionary) -> void:
	var tags: Array = cat.get("traits", [cat.get("trait", "亲人")])
	var ranks: Dictionary = cat.get("trait_ranks", {})
	var group := Control.new()
	var viewing := _profile.visible
	group.name = "PersonalityTags" if viewing else "WindowTraits"
	_put(_extra if viewing else _stats, group, Rect2(96, 0 if viewing else 507 - CONTENT_Y, 528, 88))
	var columns := 2 if tags.size() == 4 else 3
	var compact := tags.size() > 3
	var height := 36 if compact else (48 if viewing else 42)
	var step := 180 if viewing else 160
	for start in range(0, tags.size(), columns):
		var count := mini(columns, tags.size() - start)
		var x := (group.size.x - (count * step - 12)) * .5
		var y := (9 if start == 0 else 51) if compact else 19
		if not viewing and not compact:
			y = 42
		for col in count:
			var tag := str(tags[start + col])
			var rank := clampi(int(ranks.get(tag, 1)), 1, 5)
			var colors: Array = TRAIT_COLORS[rank - 1]
			var rect := Rect2(x + col * step, y, step - 12, height)
			var target := _button(group, "Trait%d" % (start + col), rect.grow(3), _trait_tip.bind(tag))
			var chip := _text(target, "%s  %d★" % [tag, rank], Rect2(Vector2(3, 3), rect.size), 22 if compact or not viewing else 23, colors[1])
			chip.name = "Caption"
			chip.add_theme_stylebox_override("normal", UI.box(colors[0], height / 2, UI.PAPER, 0 if viewing else 2))

func _hide_tip() -> void:
	_tip.hide()
	_clear(_tip)

static func trait_effects(cat: Dictionary, tag: String) -> PackedStringArray:
	var lines := PackedStringArray()
	var rank := Dispatch.tag_rank(cat, tag)
	var boost := CafeEconomy.trait_bonus(cat, tag)
	var fee := CafeEconomy.interaction_bonus(cat, tag)
	if boost:
		lines.append("猫咖基础吸引力  +%d%%" % boost)
	if fee:
		lines.append("基础互动收入  +%d%%" % fee)
	var guest := CafeEconomy.preferred_guest(tag)
	if cat.get("trait") == tag and not guest.is_empty():
		lines.append("%s互动评分  +%.2f（上限 1）" % ["拍照客人" if guest == "photo" else "爱猫客人", CafeEconomy.MATCH_SCORE])
	if tag == "擅长繁育":
		lines.append("限定色概率提高 %d 个百分点" % (rank * Genetics.COAT_PER_STAR + Bond.skill(cat, tag)))
	if tag == "擅长派遣":
		lines.append("这只猫在所有派遣路线的金币  +%d%%" % (rank * Dispatch.GENERAL_PER_STAR + Bond.skill(cat, tag)))
	for route in Dispatch.ROUTES:
		if route.tag == tag:
			lines.append("这只猫在%s的金币  +%d%%" % [route.name, rank * Dispatch.SPECIALTY_PER_STAR])
	if Bond.trained(cat, tag):
		lines.append("已培养，以上吸引力含亲密奖励 +%d%%" % Bond.TRAINED_ATTRACTION)
	elif tag == "贪吃":
		lines.append("喜欢零食，暂时没有数值加成")
	elif not boost and lines.is_empty():
		lines.append("当前星级没有数值加成")
		if tag in ["爱干净", "好喂养", "安静", "独立"]:
			lines.append("同名标签达到 3★ 时，基础吸引力 +1%")
	return lines

func _trait_tip(tag: String) -> void:
	var cat := GameState.get_cat(_current)
	var rank := Dispatch.tag_rank(cat, tag)
	if rank <= 0:
		return
	_hide_tip()
	_feedback.hide()
	var colors: Array = TRAIT_COLORS[rank - 1]
	var lines := trait_effects(cat, tag)
	var height := 182 + 50 * lines.size()
	var y := 640 - height * .5
	_plate(_tip, Rect2(Vector2.ZERO, VIEW), "382d286f", 0)
	_plate(_tip, Rect2(78, y, 564, height), UI.PAPER, 39)
	_plate(_tip, Rect2(218, y + 27, 284, 58), colors[0], 29)
	_text(_tip, "%s   %d★" % [tag, rank], Rect2(218, y + 27, 284, 58), 29, colors[1]).name = "TraitTitle"
	_icon(_tip, "close", 592, y + 50, 42)
	for i in lines.size():
		_text(_tip, lines[i], Rect2(90, y + 101 + 50 * i, 540, 50), 25, "305f53")
	_text(_tip, "繁育时可以点选这个标签传给小猫", Rect2(90, y + height - 66, 540, 48), 22, UI.MUTED)
	_tip.show()

func _draw_extra(cat: Dictionary, states: Array) -> void:
	_clear(_extra)
	_detail.get_node("FeedCat/Stock").text = "×%d" % (GameState.food_stock + GameState.premium_food)
	_detail.get_node("PlayCat/Stock").text = "×%d" % (GameState.toy_uses + GameState.premium_toys)
	_plate(_extra, Rect2(65, 0, 590, 132), "f7f0e1", 35)
	_draw_traits(cat)
	var state_y := 106 if cat.get("traits", []).size() > 3 else 96
	_icon(_extra, "leaf", 330 - states.size() * 74, state_y, 32).flip_h = true
	_icon(_extra, "leaf", 390 + states.size() * 74, state_y, 32)
	for i in states.size():
		var x := 360 - states.size() * 74 + i * 148
		var state: Array = states[i]
		_icon(_extra, state[0], x+29, state_y, 39)
		_text(_extra, state[1], Rect2(x + 50, state_y - 18, 97, 36), 23, state[2])
	var story := Regulars.profile(cat)
	var lineage := PackedStringArray()
	for parent in cat.get("parents", []):
		lineage.append("%s传下%s" % [str(parent.name).left(5), parent.tag])
	var lines := PackedStringArray()
	if not lineage.is_empty():
		lines.append("  ·  ".join(lineage))
	if not story.is_empty():
		lines.append(story)
	for i in lines.size():
		var rect := Rect2(68, (530 if lines.size() == 2 else 546) + i * 39, 584, 38)
		var line := _text(_extra, lines[i], rect, 22, "346452")
		line.name = "Keepsake%d" % i
		if i == 0 and not lineage.is_empty():
			line.add_theme_color_override("font_color", Color("80513b"))
	# Health below 60 is a care warning, but the cat is not sick yet and
	# therefore cannot be sent to the clinic. Offer a direct recovery item here
	# so the warning always has an actionable next step.
	if int(cat.get("health", 100)) < 100:
		var health_button := _button(_extra, "HealthCare", Rect2(65, 345, 590, 60), _health_care)
		_plate(health_button, Rect2(0, 0, 590, 60), "f7dfd4", 30)
		_icon(health_button, "health", 35, 30, 38)
		var stock := GameState.health_items
		_text(health_button, "营养护理包  ·  健康 +25   ·   持有 %d" % stock,
			Rect2(65, 0, 500, 60), 22, "8a4639")
	_draw_upgrade(cat)
	if lines.is_empty():
		var tip := "互动效率 %d%%   ·   小费 %+d%%   ·   查看照护加成" % [CafeEconomy.efficiency(cat), CafeEconomy.tip_bonus(cat)]
		var link := _button(_extra, "CareEffects", Rect2(58, 532, 604, 60), _care_info.bind(3))
		_text(link, tip, Rect2(0, 0, 604, 60), 22, "276454")

func _care_info(index: int) -> void:
	var cat := GameState.get_cat(_current)
	if cat.is_empty():
		return
	_hide_tip()
	_feedback.hide()
	_plate(_tip, Rect2(Vector2.ZERO, VIEW), "382d287c", 0)
	_plate(_tip, Rect2(58, 122, 604, 1036), UI.PAPER, 44)
	_text(_tip, "%s的照护加成" % str(cat.name).left(7), Rect2(84, 143, 552, 57), 32)
	_icon(_tip, "close", 610, 171, 48)
	var bond := int(cat.bond)
	var notes := [
		["饱腹 %d   ·   互动效率 %d%%" % [cat.satiety, CafeEconomy.efficiency(cat)], "饱腹 90 以上互动效率 110%，双亲都达到时\n繁育时间缩短 10%。饱腹低于 60 会影响收入。"],
		["健康 %d   ·   吸引力 %d%%" % [cat.health, 80 if cat.health < 50 else 100], "健康低于 50 时，吸引力降低 20%。\n生病后需先治疗才能回到猫咖。"],
		["心情 %d   ·   互动小费 %+d%%" % [cat.mood, CafeEconomy.tip_bonus(cat)], "心情 75 起小费增加 15%，90 起增加 30%。\n双亲都达到 90，限定色概率提高 3 个百分点。"],
		["亲密 %d   ·   基础互动收入 +%d%%" % [bond, CafeEconomy.bond_fee(cat)], ""]
	]
	for i in 4:
		var y := 215 + i * 139
		_plate(_tip, Rect2(85, y, 550, 128 if i < 3 else 405), "dbefe5" if i == index else "f5eddf", 26)
		_icon(_tip, STATS[i][2], 126, y + 34, 47)
		_text(_tip, notes[i][0], Rect2(160, y + 8, 455, 48), 24, "255d50").horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		if i < 3:
			_text(_tip, notes[i][1], Rect2(97, y + 52, 526, 68), 21, UI.MUTED)
	var skills := PackedStringArray()
	if cat.traits.has(Bond.CAFE):
		skills.append("吸引力 +%d%%" % Bond.SKILLS[Bond.CAFE])
	if cat.traits.has(Bond.DISPATCH):
		skills.append("派遣 +%d%%" % Bond.SKILLS[Bond.DISPATCH])
	if cat.traits.has(Bond.BREED):
		skills.append("限定色 +%d 点" % Bond.SKILLS[Bond.BREED])
	var trained := str(cat.get("trained_tag", ""))
	var special := str(cat.get("specialty", ""))
	var training := "选一个标签升星，基础吸引力再加 %d%%" % Bond.TRAINED_ATTRACTION
	if not trained.is_empty():
		training = "已培养「%s」，基础吸引力再加 %d%%" % [trained, Bond.TRAINED_ATTRACTION]
	var gifts := [
		["派遣金币 +5%", ""],
		["双亲达标，繁育时间缩短 5%", "、".join(skills) if skills.size() else "对应擅长标签可再提升猫咖、派遣或繁育收益"],
		["随机继承时，最高星标签权重翻倍", "双亲达标，品质提升概率 +3 个百分点"],
		["基础吸引力 +5%", training],
		[_specialty_text(special) if special in Bond.SPECIALTIES else "自选一项永久专精", "双亲达标，品质 +8、限定色 +3 个百分点"]]
	var y := 694
	for i in gifts.size():
		var level := (i + 1) * 20
		_plate(_tip, Rect2(102, y, 70, 37), "ffd86b" if bond >= level else "ffffffbb", 18)
		_text(_tip, str(level), Rect2(102, y, 70, 37), 21)
		_text(_tip, gifts[i][0], Rect2(187, y, 440, 37), 22, "236950" if bond >= level else UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		if i > 0:
			_text(_tip, gifts[i][1], Rect2(187, y + 35, 440, 31), 19, UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		y += 73 if i else 44
	var train_label := "80 亲密 · 标签培养" if bond < 80 else "选择培养标签"
	var special_label := "100 亲密 · 专精" if bond < 100 else "选择个性专精"
	if not trained.is_empty():
		train_label = trained + " · 已培养"
	if not special.is_empty():
		special_label = special.right(2) + "专精 · 已选"
	_bond_button("TrainTag", 85, train_label, bond >= 80 and trained.is_empty(), _bond_choices.bind(false))
	_bond_button("Specialize", 366, special_label, bond >= 100 and special.is_empty(), _bond_choices.bind(true))
	_tip.show()

func _bond_button(key: String, x: int, title: String, available: bool, action: Callable) -> void:
	var button := _button(_tip, key, Rect2(x, 1054, 269, 74), action)
	button.disabled = not available
	_plate(button, Rect2(0, 0, 269, 74), UI.YELLOW if available else UI.SOFT, 35)
	_text(button, title, Rect2(4, 0, 261, 74), 23, UI.INK if available else UI.MUTED)

func _bond_choices(special: bool, selected := "") -> void:
	var cat := GameState.get_cat(_current)
	if cat.is_empty():
		_hide_tip()
		return
	var options := Bond.SPECIALTIES.keys() if special else Bond.trainable(GameState, cat)
	var height := 324 + 102 * options.size()
	var y := 640 - height / 2
	_hide_tip()
	_plate(_tip, Rect2(Vector2.ZERO, VIEW), "382d287c", 0)
	_plate(_tip, Rect2(58, y, 604, height), UI.PAPER, 44)
	_text(_tip, "个性专精" if special else "标签培养", Rect2(100, y + 20, 520, 56), 32)
	_icon(_tip, "close", 610, y + 49, 48)
	var caption := "选一项永久加成，无需拥有对应标签" if special else "任选一项，额外增加 %d%% 基础吸引力" % Bond.TRAINED_ATTRACTION
	_text(_tip, caption, Rect2(87, y + 77, 546, 45), 23, "236950")
	y += 138
	for i in options.size():
		var tag: String = options[i]
		var chosen := tag == selected
		var item := _button(_tip, "BondChoice%d" % i, Rect2(90, y, 540, 88), _bond_choices.bind(special, tag))
		_plate(item, Rect2(0, 0, 540, 88), UI.MINT if chosen else UI.SOFT, 26)
		var title := tag.right(2) + "专精" if special else tag
		var effect := _specialty_text(tag) if special else _training_text(cat, tag)
		_text(item, title, Rect2(10, 0, 150, 88), 26)
		_text(item, effect, Rect2(157, 0, 369, 88), 23 if special else 21, "245a49")
		y += 102
	_text(_tip, "每只猫仅有一次机会，确认后无法更改", Rect2(80, y, 560, 50), 22, UI.MUTED)
	var back := _button(_tip, "BackToBond", Rect2(90, y + 66, 175, 74), _care_info.bind(3))
	_plate(back, Rect2(0, 0, 175, 74), UI.SOFT, 37)
	_text(back, "返回", Rect2(0, 0, 175, 74), 25)
	var confirm := _button(_tip, "ConfirmBond", Rect2(279, y + 66, 351, 74), _apply_bond.bind(_current, special, selected))
	confirm.disabled = selected.is_empty()
	_plate(confirm, Rect2(0, 0, 351, 74), UI.SOFT if confirm.disabled else UI.YELLOW, 37)
	_text(confirm, "请选择一项" if confirm.disabled else ("确认专精" if special else "确认培养"), Rect2(0, 0, 351, 74), 25)
	_tip.show()

func _specialty_text(tag: String) -> String:
	match tag:
		Bond.CAFE: return "基础吸引力 +%d%%" % Bond.SPECIALTIES[tag]
		Bond.DISPATCH: return "全路线金币 +%d%%" % Bond.SPECIALTIES[tag]
	return "限定色概率 +%d 个百分点" % Bond.SPECIALTIES[tag]

func _training_text(cat: Dictionary, tag: String) -> String:
	var rank := Dispatch.tag_rank(cat, tag)
	if rank >= Bond.rank_cap(GameState, cat):
		return "%d★  已达品质上限" % rank
	var preview := cat.duplicate(true)
	preview.trait_ranks[tag] = rank + 1
	preview.trained_tag = tag
	return "%d★ → %d★  ·  吸引力 %s → %s" % [rank, rank + 1, CafeEconomy.attraction_text(cat), CafeEconomy.attraction_text(preview)]

func _apply_bond(id: int, special: bool, tag: String) -> void:
	if id != _current or tag.is_empty():
		return
	_hide_tip()
	var success := Bond.specialize(GameState, id, tag) if special else Bond.train(GameState, id, tag)
	if not success:
		_tell("当前无法培养，请重新查看档案")
		return
	care_changed.emit()
	refresh()
	_tell(_specialty_text(tag) if special else "已培养「%s」  ·  吸引力 %s" % [tag, CafeEconomy.attraction_text(GameState.get_cat(id))])

func _ask_sell_current() -> void:
	var cat := GameState.get_cat(_current)
	if cat.is_empty():
		return
	var reason := GameState.departure_reason(cat)
	if not reason.is_empty():
		_tell("%s，暂时不能出售" % GameState.departure_reason(cat))
		return
	var price := CafeEconomy.sell_price(cat)
	_hide_tip()
	_plate(_tip, Rect2(Vector2.ZERO, VIEW), "382d287c", 0)
	_plate(_tip, Rect2(58, 346, 604, 588), UI.PAPER, 40)
	_text(_tip, "确认出售猫咪？", Rect2(90, 384, 540, 58), 34)
	var caption := "%s · %s" % [str(cat.name), str(cat.breed)]
	_text(_tip, caption, Rect2(90, 448, 540, 42), 24, "28594b")
	_text(_tip, "出售后将永久离开猫舍，无法撤销", Rect2(90, 510, 540, 42), 22, UI.MUTED)
	_icon(_tip, "coin", 145, 590, 42)
	_text(_tip, "获得 %d 金币" % price, Rect2(180, 563, 390, 54), 27, "236950")
	var cancel := _button(_tip, "CancelSellCat", Rect2(90, 686, 250, 78), _hide_tip)
	_plate(cancel, Rect2(0, 0, 250, 78), UI.SOFT, 39)
	_text(cancel, "再想想", Rect2(0, 0, 250, 78), 26)
	var confirm := _button(_tip, "ConfirmSellCat", Rect2(380, 686, 250, 78), _confirm_sell_current.bind(_current, price))
	_plate(confirm, Rect2(0, 0, 250, 78), "f3c7b6", 39)
	_text(confirm, "确认出售", Rect2(0, 0, 250, 78), 26, "7d3429")
	_tip.show()

func _confirm_sell_current(id: int, expected_price: int) -> void:
	var cat := GameState.get_cat(id)
	if cat.is_empty():
		_hide_tip()
		return
	var reason := GameState.departure_reason(cat)
	var price := CafeEconomy.sell_price(cat)
	if not reason.is_empty() or price != expected_price:
		_hide_tip()
		_tell("%s，暂时不能出售" % (reason if not reason.is_empty() else "猫咪状态已变化"))
		return
	_hide_tip()
	var paid := GameState.sell_cat(id)
	if paid <= 0:
		_tell("暂时不能出售这只猫")
		return
	var refund := CafeEconomy.upgrade_refund(cat)
	_current = -1 if GameState.cats.is_empty() else int(GameState.cats[0].id)
	_show_page(false)
	care_changed.emit()
	if refund > 0:
		_tell("到账 %d 金币  ·  含升级返还 %d（50%%）" % [price, refund], 2.8)
	else:
		_tell("已出售 %s，获得 %d 金币" % [cat.name, price])

func _draw_upgrade(cat: Dictionary) -> void:
	var level := CafeEconomy.level(cat)
	var cost := CafeEconomy.upgrade_cost(cat)
	if _sell_label:
		_sell_button.visible = GameState.unlocked("market") or GameState.cats.size() > 3
		_sell_button.disabled = bool(cat.dispatching)
		_sell_button.get_child(0).add_theme_stylebox_override("panel", UI.box("e7dfcf" if cat.dispatching else "f3c7b6", 24))
		var refund := CafeEconomy.upgrade_refund(cat)
		_refund_label.visible = refund > 0 and not cat.dispatching
		_refund_label.text = "含升级返还 %d" % refund
		_sell_label.size.y = 39 if _refund_label.visible else 68
		_sell_label.text = "派遣中禁售" if cat.dispatching else "出售  %d" % CafeEconomy.sell_price(cat)
		_sell_label.add_theme_color_override("font_color", Color(UI.MUTED if cat.dispatching else "7d3429"))
	_plate(_extra, Rect2(65, 416, 590, 108), "f7f0e1", 32)
	_icon(_extra, "coin", 121, 446, 37)
	_text(_extra, "持有  %d" % GameState.coins, Rect2(148, 425, 220, 43), 24, UI.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var fee := CafeEconomy.interaction_fee(cat)
	if cost == 0:
		_text(_extra, "互动  %d 金币/次" % fee, Rect2(76, 467, 294, 43), 23, UI.MUTED)
		_text(_extra, "已满级", Rect2(380, 432, 257, 76), 28, "28594b").name = "MaxLevel"
		return
	_text(_extra, "下级吸引力  %s" % CafeEconomy.attraction_text(cat, 1), Rect2(76, 467, 294, 43), 24, "28594b").name = "NextAttraction"
	var upgrade := _button(_extra, "UpgradeCat", Rect2(380, 432, 257, 76), _upgrade.bind(int(cat.id), level))
	_plate(upgrade, Rect2(0, 0, 257, 76), UI.YELLOW if GameState.coins >= cost else "e7dfcf", 38)
	var upgrade_ink := "23634f" if GameState.coins >= cost else "a83b35"
	_text(upgrade, "升级  ·  %d 金币" % cost, Rect2(4, 4, 249, 36), 23, upgrade_ink)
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

func _health_care() -> void:
	var cat := GameState.get_cat(_current)
	if cat.is_empty() or int(cat.get("health", 100)) >= 100:
		_tell("健康已经满了")
		return
	if GameState.health_items <= 0:
		var main = get_parent().get_parent()
		if main and main.has_method("open_action"):
			hide()
			main.common_actions.open_shop(main, "health")
		return
	var before := int(cat.get("health", 100))
	if GameState.use_health_item(_current):
		care_changed.emit()
		refresh()
		_tell("健康 +%d   ·   剩余护理包 %d" % [int(cat.health) - before, GameState.health_items])

func _choose_supply(food: bool) -> void:
	var cat := GameState.get_cat(_current)
	_hide_tip()
	_feedback.hide()
	_plate(_tip, Rect2(Vector2.ZERO, VIEW), "382d287c", 0)
	_plate(_tip, Rect2(68, 429, 584, 422), UI.PAPER, 40)
	_icon(_tip, "close", 599, 480, 44)
	var value := int(cat.satiety if food else cat.mood)
	_text(_tip, ("选择猫粮   ·   饱腹 %d" if food else "选择玩具   ·   心情 %d") % value, Rect2(96, 453, 510, 58), 30)
	if food:
		var left := ceili(int(cat.get("premium_seconds", 0)) / 60.0)
		var note := "高级粮可让自然消耗减半 60 分钟" if not left else "消耗减半还剩 %d 分钟，再喂刷新至 60 分钟" % left
		_text(_tip, note, Rect2(82, 503, 556, 29), 19, "386d60")
	for i in 2:
		var stock: int = [GameState.food_stock, GameState.premium_food][i] if food else [GameState.toy_uses, GameState.premium_toys][i]
		var title: String = ["普通猫粮", "高级猫粮"][i] if food else ["普通玩具", "高级玩具"][i]
		var after := mini(100, value + (20 if food else 12) * (1 + i))
		var choice := _button(_tip, "UseSupply%d" % i, Rect2(98, 534 + i * 145, 524, 126), _use_supply.bind(food, i == 1))
		choice.disabled = stock == 0
		_plate(choice, Rect2(0, 0, 524, 126), "efe8d9" if not stock else ("fff0c7" if i == 0 else "dbefe5"), 26)
		_icon(choice, ("bowl" if food else "wand") if not i else ("fish" if food else "yarn"), 58, 61, 78)
		_text(choice, "%s ×%d     %d → %d" % [title, stock, value, after], Rect2(107, 10, 401, 60), 25)
		_plate(choice, Rect2(124, 77, 360, 18), UI.PAPER, 9)
		if after > 0:
			_plate(choice, Rect2(124, 77, 3.6 * after, 18), "54ac8b", 9)
		if value > 0:
			_plate(choice, Rect2(124, 77, 3.6 * value, 18), "f0b854", 9)
	_tip.show()

func _use_supply(food: bool, premium: bool) -> void:
	_hide_tip()
	if food:
		_feed_one(true, premium)
	else:
		_play(true, premium)

func _feed_one(chosen := false, premium := false) -> void:
	var cat := GameState.get_cat(_current)
	if cat.is_empty():
		return
	var before := cat.duplicate()
	if int(cat.satiety) >= 100:
		_tell("%s 已经吃饱啦" % cat.name)
	elif not chosen and GameState.premium_food > 0:
		_choose_supply(true)
	elif GameState.feed(_current, 20, premium):
		_after_care("剩余猫粮 %d 份" % (GameState.food_stock + GameState.premium_food), before, "feed")
	else:
		_tell("猫粮不足，请前往商店补充")

func _play(chosen := false, premium := false) -> void:
	var before := GameState.get_cat(_current).duplicate()
	if before.is_empty() or int(before.mood) >= 100:
		_tell("心情已满，玩具留到下次吧")
		return
	if not chosen and GameState.premium_toys > 0:
		_choose_supply(false)
		return
	if GameState.play(_current, premium):
		_after_care("玩具剩余 %d 次" % (GameState.toy_uses + GameState.premium_toys), before, "play")
	else:
		_tell("玩具次数不足，请前往商店补充")

func _after_care(message: String, before := {}, action := "") -> void:
	care_changed.emit()
	# Use real differences after caps, e.g. a meal at 95 satiety grants only 5.
	if not before.is_empty():
		var cat := GameState.get_cat(_current)
		var changes := PackedStringArray()
		for stat in STATS:
			var gain := int(cat[stat[0]]) - int(before[stat[0]])
			if gain > 0:
				changes.append("%s +%d" % [stat[1], gain])
		if int(cat.bond) - int(before.bond) > int(GameState.Care.BOND_GAINS[action]):
			changes.insert(0, "心愿达成")
		elif changes.size() <= 2:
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
	if GameState.food_stock + GameState.premium_food <= 0:
		return "猫粮不足，请前往商店补充"
	var fed := 0
	for cat in hungry:
		if GameState.food_stock + GameState.premium_food <= 0:
			break
		if GameState.feed(int(cat.id), 20, GameState.food_stock <= 0):
			fed += 1
	if fed < hungry.size():
		return "猫粮不足，已喂食 %d 只，还有 %d 只未喂" % [fed, hungry.size()-fed]
	return "已喂食 %d 只猫咪，剩余猫粮 %d 份" % [fed, GameState.food_stock + GameState.premium_food]
