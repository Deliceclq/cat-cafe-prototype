extends Control
## Screen-space controls only. The room panorama and its gestures stay below this layer.
signal chosen(key: String)

const LEFT := ["event", "bag", "album", "adoption", "competition"]
const MANAGEMENT := {"cafe": ["menu", "promo", "report"], "house": ["clean", "decor"]}
const RIGHT := {"cafe": ["shift", "cafe", "decor"],
	"house": ["clinic", "dispatch", "market", "house"]}
const QUICK_Y := 993
const QUICK_HEIGHT := 108
const BOTTOM := ["cats", "breed", "task", "shop"]
const LABELS := {
	"event":"事件", "bag":"物品", "album":"图鉴", "decor":"家具布局", "adoption":"领养委托",
	"shift":"阵容", "menu":"菜单", "promo":"宣传", "report":"报告", "cafe":"管理",
	"clinic":"治疗室", "dispatch":"派遣", "market":"宠物市场", "clean":"清洁", "house":"管理",
	"cats":"我的猫咪", "breed":"繁育", "task":"任务", "shop":"商店",
	"competition":"猫咪大赛",
	"manager":"店长设置", "care":"照护", "income":"收取",
}
const Flat = preload("res://scripts/flat_ui.gd")
const Preferences = preload("res://scripts/cafe_preferences.gd")
const Guide = preload("res://scripts/first_steps.gd")
const Progression = preload("res://scripts/progression.gd")
signal guide_chosen(step: Dictionary)
const PAPER_STRIP := preload("res://assets/ui/flat_hud/nav.png")
const COMPETITION_ICON := preload("res://assets/ui/flat_hud/competition.svg")
const INK := Flat.INK
const PAPER := Flat.PAPER
const YELLOW := Flat.YELLOW
const MINT := Flat.MINT
var bottom_nav: Control
var font: Font = Flat.font()
var buttons := {}
var _hints := {}
var _recommendations := {}
var _preference_group := {}
var _switch: Button
var _room := ""
var _basket: Tween
var _level: Label
var _money: Label
var _attraction: Label
var _attraction_plate: Panel
var _xp: Panel
var _manager_level: Label
var _manager_bar: Panel
var _card: Button
var _step := {}
var _rank := -1
var _folds := {}
var _action_info: Label
var _care_info: Label
var _preference: Button
var _visitors: Label
var _remaining: Label
var _upgrade_dots := {}
var _fold_upgrade_dots := {}

func _ready() -> void:
	name = "PortraitTopHud"
	size = Vector2(720, 1280)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top()
	for i in LEFT.size():
		_shortcut(LEFT[i], Vector2(9, 207 + i * 129))
	for side in RIGHT:
		for i in RIGHT[side].size():
			_shortcut(RIGHT[side][i], Vector2(595, 207 + i * 129))
	for side in ["left", "right"]:
		var x := 27 if side == "left" else 613
		var fold := button(self, "fold_" + side, Rect2(x, 128, 80, 77), _fold.bind(side))
		plate(fold, Rect2(13, 18, 54, 41), PAPER, 21)
		var arrow := image(fold, Flat.icon("fold"), Rect2(16, 14, 48, 48))
		arrow.pivot_offset = arrow.size * .5
		_folds[side] = arrow
		var dot := plate(fold, Rect2(57, 8, 22, 22), Flat.CORAL, 11)
		dot.name = "UpgradeDot"
		dot.hide()
		_fold_upgrade_dots[side] = dot
	_build_switch()
	_build_quick("income", YELLOW)
	_build_quick("care", MINT)
	_build_bottom()
	_build_guide()

func plate(parent: Control, area: Rect2, fill: String, radius: int) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", Flat.box(fill, radius))
	place(parent, panel, area)
	return panel

func place(parent: Node, node: Control, rect: Rect2) -> void:
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(node)

func image(parent: Node, texture: Texture2D, rect: Rect2) -> TextureRect:
	var node := TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	place(parent, node, rect)
	return node

func text(parent: Node, value: String, rect: Rect2, pts: int, ink := INK) -> Label:
	var node := Label.new()
	node.text = value
	node.clip_text = true
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", pts)
	node.add_theme_color_override("font_color", Color(ink))
	place(parent, node, rect)
	return node

func button(parent: Node, key: String, rect: Rect2, callback: Callable) -> Button:
	var node := Button.new()
	node.name = key
	node.focus_mode = FOCUS_NONE
	node.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		node.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	node.pressed.connect(callback)
	node.button_down.connect(func(): node.modulate = Color("ffdda9"))
	node.button_up.connect(func(): node.modulate = Color.WHITE)
	node.mouse_exited.connect(func(): node.modulate = Color.WHITE)
	place(parent, node, rect)
	node.mouse_filter = MOUSE_FILTER_STOP
	return node

func _shortcut(key: String, pos: Vector2) -> void:
	var node := _action_button(self, key, Rect2(pos, Vector2(116, 119)))
	image(node, COMPETITION_ICON if key == "competition" else Flat.icon("heart_note" if key == "adoption" else key), Rect2(14, -1, 88, 88)).name = "Icon"
	var caption := text(node, LABELS[key], Rect2(0, 78, 116, 37), 23, INK)
	caption.add_theme_color_override("font_outline_color", Color(PAPER))
	caption.add_theme_constant_override("outline_size", 7)
	if key in ["event", "shift", "clinic", "house", "market", "dispatch", "cafe", "adoption", "competition"]:
		_badge(node, key, Vector2(114, -13) if key == "market" else Vector2(111, -8))
	if key in ["event", "menu", "promo", "cafe", "adoption", "dispatch", "market", "competition", "shift", "clinic", "breed", "task", "care"]:
		_recommend_badge(node, key)

func _action_button(parent: Node, key: String, area: Rect2) -> Button:
	var node := button(parent, key, area, chosen.emit.bind(key))
	buttons[key] = node
	node.tooltip_text = LABELS[key]
	return node

func _badge(node: Button, key: String, corner: Vector2) -> void:
	var alert := text(node, "", Rect2(corner - Vector2(34, 0), Vector2(34, 31 if key == "market" else 34)), 18 if key == "market" else 19, "fffdf6")
	alert.name = "Hint"
	var fill := "387a69" if key in ["cats", "market", "shift"] else "e95740"
	alert.add_theme_stylebox_override("normal", Flat.box(fill, 17, PAPER, 3))
	alert.hide()
	_hints[key] = alert

func _recommend_badge(node: Button, key: String) -> void:
	# This badge is separate from red status badges and stays attached to the
	# fixed HUD while the room panorama moves underneath.
	var badge := Panel.new()
	badge.name = "Recommend"
	badge.add_theme_stylebox_override("panel", Flat.box("4f9278", 14, PAPER, 2))
	var badge_width := 35.0
	# Keep 荐 in the upper-right while leaving a row for status counts above it.
	place(node, badge, Rect2(maxf(0.0, node.size.x - badge_width - 3.0), 28, badge_width, 30))
	var caption := text(badge, "荐", Rect2(0, 0, badge_width, 30), 17, "fffdf6")
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.hide()
	_recommendations[key] = badge

func panel_icon(parent: Node, key: String, area: Rect2) -> void:
	image(parent, buttons[key].get_node("Icon").texture, area)

func _build_top() -> void:
	var manager := _action_button(self, "manager", Rect2(10, 14, 242, 108))
	plate(manager, Rect2(32, 2, 210, 102), PAPER, 34)
	image(manager, Flat.icon("manager"), Rect2(-3, -1, 108, 108)).name = "Icon"
	_manager_level = text(manager, "", Rect2(95, 3, 136, 36), 23, INK)
	_manager_level.name = "ManagerLevel"
	plate(manager, Rect2(99, 40, 125, 9), "ece3d2", 5)
	_manager_bar = plate(manager, Rect2(99, 40, 1, 9), "58b696", 5)
	_level = text(manager, "", Rect2(96, 49, 132, 34), 21, "765238")
	_level.name = "RoomLevel"
	plate(manager, Rect2(99, 84, 125, 7), "ece3d2", 4)
	_xp = plate(manager, Rect2(99, 84, 1, 7), "e9ac31", 4)

	plate(self, Rect2(513, 17, 187, 64), PAPER, 32).name = "CoinPlate"
	image(self, Flat.icon("coin"), Rect2(514, 18, 62, 62)).name = "CoinIcon"
	_money = text(self, "", Rect2(575, 28, 109, 42), 27, INK)
	_money.name = "CoinValue"
	_attraction_plate = plate(self, Rect2(513, 89, 187, 38), "d9efe5", 19)
	_attraction_plate.name = "CafeTotalAttractionPlate"
	_attraction = text(self, "", Rect2(520, 89, 173, 38), 21, "305f53")
	_attraction.name = "CafeTotalAttraction"
	_preference = button(self, "GuestGroup", Rect2(263, 15, 239, 95), chosen.emit.bind("cafe"))
	plate(_preference, Rect2(4, 6, 231, 80), "fff1d4", 31)
	_visitors = text(_preference, "", Rect2(11, 7, 217, 39), 23, "784327")
	_remaining = text(_preference, "", Rect2(11, 44, 217, 35), 20, "805238")

func set_preference(group: Dictionary, clock: float, room: String) -> void:
	_preference_group = group.duplicate(true)
	_preference.visible = room == "cafe" and not group.is_empty() and GameState.manager_level() >= 3
	if not _preference.visible:
		return
	_visitors.text = "%s  ·  %d分" % [group.name, Preferences.minutes_left(clock)]
	_fit_number(_remaining, "%s %s" % [group.target, Preferences.bonus_label(group)], 20)

func _build_switch() -> void:
	_switch = button(self, "switch", Rect2(18, QUICK_Y, 244, QUICK_HEIGHT), chosen.emit.bind("switch"))
	buttons["switch"] = _switch
	plate(_switch, Rect2(4, 6, 236, 96), PAPER, 48)
	image(_switch, null, Rect2(10, 12, 84, 84)).name = "Destination"
	text(_switch, "", Rect2(90, 20, 96, 68), 29, INK).name = "Go"
	image(_switch, Flat.icon("arrow"), Rect2(181, 27, 54, 54))
	var dot := plate(_switch, Rect2(213, 0, 25, 25), Flat.CORAL, 13)
	dot.name = "UpgradeDot"
	dot.hide()
	_upgrade_dots["switch"] = dot

func _build_bottom() -> void:
	image(self, PAPER_STRIP, Rect2(0, 1120, 720, 160))
	bottom_nav = Control.new()
	bottom_nav.name = "PortraitBottomNav"
	place(self, bottom_nav, Rect2(0, 1135, 720, 145))
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 0)
	place(bottom_nav, nav, Rect2(0, 0, 720, 145))
	for key in BOTTOM:
		var item := _action_button(nav, key, Rect2(0, 0, 180, 145))
		item.custom_minimum_size = Vector2(180, 145)
		image(item, Flat.icon(key), Rect2(41, 1, 98, 98)).name = "Icon"
		text(item, LABELS[key], Rect2(4, 88, 172, 42), 25, INK).name = "Caption"
		if key in ["cats", "breed", "task"]:
			_badge(item, key, Vector2(174, -10) if key == "breed" else Vector2(155, 5))

func _build_guide() -> void:
	_card = button(self, "FirstSteps", Rect2(112, 133, 496, 94), _follow_guide)
	plate(_card, Rect2(0, 2, 496, 90), "fffaf0fa", 34)
	plate(_card, Rect2(10, 12, 70, 70), "ffe49a", 35)
	image(_card, Flat.icon("paw"), Rect2(14, 16, 62, 62)).name = "Action"
	var title := text(_card, "", Rect2(92, 5, 306, 46), 26, "294c41")
	title.name = "Goal"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var note := text(_card, "", Rect2(92, 46, 309, 36), 20, "735e46")
	note.name = "Note"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	image(_card, Flat.icon("next"), Rect2(388, 30, 34, 34))
	var skip := button(_card, "Skip", Rect2(424, 4, 72, 86), _skip)
	text(skip, "跳过", Rect2(2, 6, 61, 74), 19, "796b5d")
	_card.hide()

func _follow_guide() -> void:
	if GameState.guide_active() and not _step.is_empty():
		guide_chosen.emit(_step)

func _skip() -> void:
	GameState.set_guide(false)
	_card.hide()
	_step.clear()
	guide_chosen.emit({"action": "skip"})

func _refresh_guide() -> void:
	var step := Guide.next(_room)
	_card.visible = not step.is_empty()
	if step == _step:
		return
	_step = step
	if _card.visible:
		_card.get_node("Action").texture = Flat.icon(step.icon)
		_fit_number(_card.get_node("Goal"), step.title, 26)
		_fit_number(_card.get_node("Note"), step.note, 20)

func _build_quick(key: String, color: String) -> void:
	var node := _action_button(self, key, Rect2(481, QUICK_Y, 217, QUICK_HEIGHT))
	node.tooltip_text = "今日照护" if key == "care" else "收取收益"
	plate(node, Rect2(0, 6, 217, 96), color, 48)
	image(node, Flat.icon(key), Rect2(5, 9, 88, 88)).name = "Icon"
	if key == "care":
		text(node, "今日照护", Rect2(75, 12, 130, 42), 25, INK)
	else:
		text(node, LABELS[key], Rect2(83, 12, 112, 42), 28, INK)
	var line := text(node, "", Rect2(75, 51, 130, 38), 22, INK)
	if key == "income":
		_action_info = line
	else:
		_care_info = line
		_badge(node, key, Vector2(209, 0))
		_recommend_badge(node, key)

func _fold(side: String) -> void:
	GameState.settings[side] = not GameState.settings[side]
	GameState.save_game()
	_update_sides()

func _update_sides() -> void:
	var index := 0
	for key in LEFT:
		buttons[key].visible = GameState.settings.left and GameState.unlocked(key) and (key != "competition" or _room == "house")
		if buttons[key].visible:
			buttons[key].position.y = 207 + index * 129
			index += 1
	for side in RIGHT:
		index = 0
		for key in RIGHT[side]:
			buttons[key].visible = side == _room and GameState.settings.right and GameState.unlocked(key)
			if buttons[key].visible:
				buttons[key].position.y = 207 + index * 129
				index += 1
	for key in ["breed", "task"]:
		var active := GameState.unlocked(key)
		var item: Button = buttons[key]
		item.disabled = not active
		item.get_node("Icon").modulate = Color.WHITE if active else Color("a89c90a0")
		var caption: Label = item.get_node("Caption")
		caption.text = LABELS[key] if active else "%s · %d级" % [LABELS[key], GameState.Manager.required(key)]
		caption.add_theme_font_size_override("font_size", 25 if active else 21)
		caption.add_theme_color_override("font_color", Color(INK if active else "867768"))
	for side in _folds:
		var opened: bool = GameState.settings[side]
		var arrow: TextureRect = _folds[side]
		# The atlas chevron points left. Both menus open vertically.
		arrow.rotation_degrees = 90.0 if opened else -90.0
		arrow.get_parent().tooltip_text = ("收起" if opened else "展开") + ("左侧" if side == "left" else "右侧")
		_fold_upgrade_dots[side].visible = _upgrade_notice_for_side(side)

func _upgrade_notice_for_side(side: String) -> bool:
	if side == "right":
		return (_room == "cafe" and _upgrade_ready("cafe")) or (_room == "house" and _upgrade_ready("house"))
	return false

func _upgrade_ready(room: String) -> bool:
	if room == "cafe":
		return GameState.cafe_level < 10 and GameState.coins >= Progression.expansion_price(Progression.CAFE_BASE_COST, GameState.cafe_level)
	return GameState.house_level < 10 and GameState.coins >= GameState.house_upgrade_cost()

func _hint(key: String, value: String) -> void:
	var alert: Label = _hints[key]
	alert.visible = GameState.settings.badges and GameState.unlocked(key) and not value.is_empty()
	if not alert.visible or alert.text == value:
		return
	var edge := alert.position.x + alert.size.x
	alert.text = value
	var width := maxf(34, ceilf(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, alert.get_theme_font_size("font_size")).x) + 16)
	alert.size.x = width
	alert.position.x = edge - width

func _fit_number(label: Label, value: String, maximum: int) -> void:
	var points := maximum
	while points > 13 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > label.size.x - 3:
		points -= 1
	label.add_theme_font_size_override("font_size", points)
	label.text = value

func update_income() -> void:
	_fit_number(_action_info, "%d 金币" % GameState.cafe_pending, 22)

func refresh(room: String, care: int, free_market: bool, reward: bool, notices: Dictionary,
		total_attraction: float, expansion_cost: int) -> void:
	var rank := GameState.manager_level()
	if _room != room or _rank != rank:
		_rank = rank
		_room = room
		_switch.get_node("Destination").texture = Flat.icon("to_house" if room == "cafe" else "to_cafe")
		_switch.get_node("Go").text = "去猫舍" if room == "cafe" else "去猫咖"
		_update_sides()
	_fit_number(_money, str(GameState.coins), 29)
	if room == "cafe":
		var attraction_text := String.num(total_attraction, 2).trim_suffix(".0")
		_fit_number(_attraction, "吸引力 %s" % attraction_text, 21)
		_attraction.visible = true
		_attraction_plate.visible = true
	else:
		_attraction.visible = false
		_attraction_plate.visible = false
	var building_name := "猫咖" if room == "cafe" else "猫舍"
	var building_level := GameState.cafe_level if room == "cafe" else GameState.house_level
	_fit_number(_level, "%s Lv.%d" % [building_name, building_level], 21)
	_fit_number(_manager_level, "店长 Lv.%d" % rank, 23)
	var base := GameState.Manager.threshold(rank)
	var gap := GameState.Manager.threshold(rank + 1) - base
	var current := GameState.manager_xp() - base
	_manager_bar.visible = current > 0
	_manager_bar.size.x = 125.0 * current / gap
	_xp.size.x = 125 * clampf(float(GameState.coins) / expansion_cost, 0.0, 1.0) if expansion_cost > 0 else 125.0
	_xp.visible = _xp.size.x > 0
	var funds := "扩建资金  %d / %d" % [GameState.coins, expansion_cost] if expansion_cost > 0 else "已满级"
	buttons.manager.tooltip_text = "店长经验 %d / %d   ·   %s%s" % [current, gap, building_name, funds]
	buttons.care.visible = room == "house"
	buttons.income.visible = room == "cafe"
	var current_upgrade := _upgrade_ready(room)
	var other_room := "house" if room == "cafe" else "cafe"
	_upgrade_dots["switch"].visible = current_upgrade or _upgrade_ready(other_room)
	# The current room's management shortcut and the outer fold arrow carry the
	# same red reminder, so collapsing the shortcut rail never hides an upgrade.
	if buttons.has(room):
		var hint: Label = buttons[room].get_node_or_null("Hint")
		if hint and current_upgrade:
			hint.visible = true
			hint.text = "!"
	_update_sides()
	if room == "cafe":
		update_income()
	else:
		_fit_number(_care_info, "%d 只待照护" % care if care else "状态良好", 22)
	var jobs := GameState.events.filter(func(e): return e.get("status") == "待处理").size()
	_hint("event", str(jobs) if jobs else "")
	_hint("cats", "" if GameState.care_wish().is_empty() else "心愿")
	_hint("task", "领" if reward else "")
	_hint("shift", "+" if GameState.cafe_slots.has(-1) else "")
	_hint("market", "免费" if free_market else "")
	_hint("house", "!" if GameState.room_cleanliness < 20 else "")
	var sick := GameState.cats.filter(func(cat): return cat.sick and not cat.get("treatment",false)).size()
	_hint("clinic", str(sick) if sick else "")
	_hint("care", str(care) if care else "")
	_hint("cafe", "!" if GameState.cafe_operation.get("report_unread", false) else "")
	_hint("adoption", "新" if GameState.adoptions.get("unread", false) else "")
	_hint("dispatch", "完成" if notices.dispatch else "")
	var breed := "♥" if notices.breed else ""
	if GameState.basket_ready():
		breed = "待安置"
	if not GameState.breeding.is_empty():
		var left := maxi(0, ceili(float(GameState.breeding.finish) - Time.get_unix_time_from_system()))
		breed = "%d时%02d" % [left / 3600, left % 3600 / 60] if left >= 3600 else "%d:%02d" % [left / 60, left % 60]
		if GameState.Breeding.care_ready(GameState.breeding):
			breed = "可照护"
	_hint("breed", breed)
	_update_basket(notices.breed and GameState.unlocked("breed"))
	_update_recommendations(room, notices, free_market, reward, care)
	_refresh_guide()
	# Restore the upgrade reminder after the ordinary status badges are updated.
	# The room shortcut uses the same badge node for cleanliness and reports.
	var upgrade_hint: Label = buttons[room].get_node_or_null("Hint") if buttons.has(room) else null
	if upgrade_hint and _upgrade_ready(room):
		upgrade_hint.visible = true
		upgrade_hint.text = "!"

func _update_recommendations(room: String, notices: Dictionary, free_market: bool, reward: bool, care: int) -> void:
	# Clear first so a room switch never leaves a badge on a hidden button.
	for badge in _recommendations.values():
		badge.hide()
	if not GameState.settings.badges:
		return
	var candidate := ""
	# Pending events are available from either room and take priority over
	# routine optimization suggestions.
	var pending_events := GameState.events.filter(func(e): return e.get("status") == "待处理").size()
	if pending_events > 0:
		candidate = "event"
	elif bool(GameState.adoptions.get("unread", false)) and _recommendations.has("adoption"):
		candidate = "adoption"
	elif room == "cafe":
		# A rotating guest group is the clearest reason to change the menu.
		if not _preference_group.is_empty() and _preference_group.has("menu") \
			and String(GameState.cafe_operation.get("menu", "standard")) != String(_preference_group.menu):
			candidate = "cafe"
		# Otherwise point to an available promotion while the cafe can use it.
		elif String(GameState.cafe_operation.get("promotion", "")).is_empty() \
			and bool(GameState.cafe_operation.get("is_open", true)) \
			and GameState.cafe_slots.any(func(id): return int(id) >= 0):
			candidate = "cafe"
	else:
		# House activities are prioritized so one clear next action is shown.
		if free_market:
			candidate = "market"
		elif bool(notices.get("dispatch", false)):
			candidate = "dispatch"
		elif care > 0:
			candidate = "care" if _recommendations.has("care") else "clinic"
	if candidate.is_empty() or not _recommendations.has(candidate):
		return
	if buttons.has(candidate) and buttons[candidate].visible and GameState.unlocked(candidate):
		_recommendations[candidate].show()

func _update_basket(ready_to_open: bool) -> void:
	var icon: TextureRect = buttons.breed.get_node("Icon")
	if ready_to_open and not _basket:
		icon.texture = Flat.icon("market")
		icon.pivot_offset = icon.size * .5
		_basket = create_tween().set_loops()
		for angle in [-7, 7, -4, 0]:
			_basket.tween_property(icon, "rotation_degrees", float(angle), .18).set_trans(Tween.TRANS_SINE)
		_basket.tween_interval(2.2)
	elif not ready_to_open and _basket:
		_basket.kill()
		_basket = null
		icon.rotation = 0.0
		icon.texture = Flat.icon("breed")

