extends Control
## Screen-space controls only. The room panorama and its gestures stay below this layer.
signal chosen(key: String)

const LEFT := ["event", "bag", "album"]
const RIGHT := {"cafe": ["shift", "menu", "promo", "report", "cafe"],
	"house": ["clinic", "dispatch", "market", "clean", "house"]}
const BOTTOM := ["cats", "breed", "task", "shop"]
const LABELS := {
	"event":"事件", "bag":"物品", "album":"图鉴", "decor":"家具布局",
	"shift":"阵容", "menu":"菜单", "promo":"宣传", "report":"报告", "cafe":"管理",
	"clinic":"治疗室", "dispatch":"派遣", "market":"宠物市场", "clean":"清洁", "house":"管理",
	"cats":"我的猫咪", "breed":"繁育", "task":"任务", "shop":"商店",
	"manager":"店长设置", "care":"照护", "income":"收取",
}
const ORIGINAL := {
	"manager":"01_manager", "task":"02_task", "event":"03_event", "dispatch":"04_dispatch",
	"breed":"05_breeding", "cats":"06_my_cats", "market":"07_market", "clinic":"08_clinic", "decor":"09_decor"
}
# Some original cutouts include a strip of the neighbouring illustration.
# Crop the display region only, keeping the source artwork intact.
const CROPS := {
	"task": Rect2(58, 0, 474, 492),
	"market": Rect2(76, 0, 494, 550),
	"decor": Rect2(0, 0, 490, 528),
}
const ATLAS := preload("res://assets/ui/cat_roster/roster.png")
const REGIONS := preload("res://assets/ui/cat_roster/regions.gd").REGIONS
var bottom_nav: Control
var font: Font = preload("res://scripts/cat_roster.gd").interface_font()
var buttons := {}
var _hints := {}
var _switch: Button
var _room := ""
var _level: Label
var _money: Label
var _xp: ColorRect
var _folds := {}
var _action_info: Label

func _ready() -> void:
	name = "PortraitTopHud"
	size = Vector2(720, 1280)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top()
	for i in LEFT.size():
		_badge(self, LEFT[i], Rect2(14, 215 + i * 137, 121, 121))
	for side in RIGHT:
		for i in RIGHT[side].size():
			_badge(self, RIGHT[side][i], Rect2(585, 215 + i * 137, 121, 121))
	for side in ["left", "right"]:
		var x := 34 if side == "left" else 606
		var fold := button(self, "fold_" + side, Rect2(x, 135, 80, 75), _fold.bind(side))
		image(fold, piece("tier"), Rect2(5, 16, 70, 44))
		_folds[side] = text(fold, "", Rect2(3, 7, 74, 55), 34)
	_badge(self, "decor", Rect2(15, 970, 135, 135))
	for key in ["care", "income"]:
		var quick := _badge(self, key, Rect2(519, 924, 190, 140))
		quick.size.y = 198
		quick.tooltip_text = "今日照护" if key == "care" else "收取收益"
	_action_info = text(self, "", Rect2(519, 1068, 190, 50), 22, "fff2be")
	_action_info.add_theme_stylebox_override("normal", box("824322", 24, "ffdda2", 3))
	_build_bottom()

func piece(key: String) -> AtlasTexture:
	var part := AtlasTexture.new()
	part.atlas = ATLAS
	part.region = REGIONS[key]
	part.filter_clip = true
	return part

func box(fill: String, radius: int, border := "", line := 0, depth := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(fill)
	style.set_corner_radius_all(radius)
	if line:
		style.border_color = Color(border)
		style.set_border_width_all(line)
	if depth:
		style.shadow_color = Color("652b12b8")
		style.shadow_size = 2
		style.shadow_offset = Vector2(0, depth)
	return style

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

func text(parent: Node, value: String, rect: Rect2, pts: int, ink := "582610") -> Label:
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

func _badge(parent: Node, key: String, area: Rect2) -> Button:
	var node := button(parent, key, area, chosen.emit.bind(key))
	buttons[key] = node
	node.tooltip_text = LABELS[key]
	var side := minf(area.size.x, area.size.y)
	var x := (area.size.x - side) / 2.0
	var path := "res://assets/ui/scene_badges/%s.png" % key
	if ORIGINAL.has(key):
		path = "res://assets/ui/badge_%s.png" % ORIGINAL[key]
	var texture: Texture2D = load(path)
	if key in CROPS:
		var cropped := AtlasTexture.new()
		cropped.atlas = texture
		cropped.region = CROPS[key]
		cropped.filter_clip = true
		texture = cropped
	image(node, texture, Rect2(x, 0, side, side)).name = "Icon"
	if not ORIGINAL.has(key):
		var caption := text(node, LABELS[key], Rect2(x, side * .66, side, side * .30), roundi(side * .17))
		caption.add_theme_color_override("font_outline_color", Color("fff1bf"))
		caption.add_theme_constant_override("outline_size", 2)
	var alert := text(node, "", Rect2(0, -4, 38, 38), 21, "fffbee")
	alert.name = "Hint"
	alert.add_theme_stylebox_override("normal", box("e64932", 19, "ffebc1", 3, 2))
	alert.hide()
	_hints[key] = alert
	return node

func panel_icon(parent: Node, key: String, area: Rect2) -> void:
	var original: Button = buttons[key]
	var picture := image(parent, original.get_node("Icon").texture, area)
	if key not in ORIGINAL:
		text(picture, LABELS[key], Rect2(0, area.size.y * .66, area.size.x, area.size.y * .30), roundi(area.size.y * .17))

func _build_top() -> void:
	var manager := _badge(self, "manager", Rect2(12, 10, 118, 124))
	manager.size.x = 221
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", box("ffedc6", 32, "9d562c", 3, 4))
	place(manager, panel, Rect2(52, 21, 169, 71))
	manager.move_child(panel, 0)
	_level = text(manager, "", Rect2(115, 25, 97, 38), 25)
	var meter := Panel.new()
	meter.add_theme_stylebox_override("panel", box("9d5c31", 8))
	place(manager, meter, Rect2(119, 64, 88, 14))
	_xp = ColorRect.new()
	_xp.color = Color("ffbd3f")
	place(meter, _xp, Rect2(3, 3, 1, 8))
	_switch = button(self, "switch", Rect2(251, 8, 218, 113), chosen.emit.bind("switch"))
	buttons["switch"] = _switch
	image(_switch, piece("small"), Rect2(3, 24, 212, 74))
	var icon := image(_switch, null, Rect2(-2, 0, 109, 109))
	icon.name = "Destination"
	text(_switch, "", Rect2(101, 26, 103, 61), 26).name = "Go"
	_money = text(self, "", Rect2(507, 32, 199, 65), 30)
	_money.name = "CoinValue"
	var wallet := box("fff0c9", 33, "95502c", 3, 4)
	wallet.content_margin_left = 31
	_money.add_theme_stylebox_override("normal", wallet)
	_money.add_theme_constant_override("outline_size", 2)
	_money.add_theme_color_override("font_outline_color", Color("fff6d6"))
	image(self, preload("res://assets/ui/scene_badges/coin.png"), Rect2(469, 23, 83, 83))

func _build_bottom() -> void:
	bottom_nav = PanelContainer.new()
	bottom_nav.name = "PortraitBottomNav"
	place(self, bottom_nav, Rect2(-4, 1135, 728, 152))
	var nav_style := box("ffebbf", 30, "a65b2a", 4)
	nav_style.content_margin_top = 5
	bottom_nav.add_theme_stylebox_override("panel", nav_style)
	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.mouse_filter = MOUSE_FILTER_IGNORE
	nav.add_theme_constant_override("separation", 6)
	bottom_nav.add_child(nav)
	for key in BOTTOM:
		var rect := Rect2(0, 0, 170, 133)
		var item := _badge(nav, key, rect)
		item.custom_minimum_size = rect.size

func _fold(side: String) -> void:
	GameState.settings[side] = not GameState.settings[side]
	GameState.save_game()
	_update_sides()

func _update_sides() -> void:
	for key in LEFT:
		buttons[key].visible = GameState.settings.left
	for side in RIGHT:
		for key in RIGHT[side]:
			buttons[key].visible = side == _room and GameState.settings.right
	for side in _folds:
		var opened: bool = GameState.settings[side]
		var arrow: Label = _folds[side]
		arrow.text = "‹" if (side == "left") == opened else "›"
		arrow.get_parent().tooltip_text = ("收起" if opened else "展开") + ("左侧" if side == "left" else "右侧")

func _hint(key: String, value: String, golden := false) -> void:
	var alert: Label = _hints[key]
	alert.visible = GameState.settings.badges and not value.is_empty()
	if not alert.visible or alert.text == value:
		return
	alert.text = value
	var width := maxf(37.0, font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x + 20.0)
	alert.size.x = width
	alert.position.x = alert.get_parent().size.x - width - 2.0
	if golden:
		alert.add_theme_stylebox_override("normal", box("4f942e", 18, "ffefb3", 3, 2))

func update_income() -> void:
	_action_info.text = "%d 金币" % GameState.cafe_pending

func refresh(room: String, care: int, free_market: bool, reward: bool, notices: Dictionary) -> void:
	if _room != room:
		_room = room
		_switch.get_node("Destination").texture = load("res://assets/ui/switch_01_cattery_512.png" if room == "cafe" else "res://assets/ui/switch_02_cafe_512.png")
		_switch.get_node("Go").text = "去猫舍" if room == "cafe" else "去猫咖"
		_update_sides()
	_money.text = str(GameState.coins)
	_money.add_theme_font_size_override("font_size", 30 if _money.text.length() < 8 else 22)
	_level.text = "Lv.%d" % (1 + floori(GameState.reputation / 25.0))
	_xp.size.x = 82 * (GameState.reputation % 25) / 25.0
	buttons.care.visible = room == "house"
	buttons.income.visible = room == "cafe"
	if room == "cafe":
		update_income()
	else:
		_action_info.text = "待照护 %d 只" % care if care else "今日照护"
	var jobs := GameState.events.filter(func(e): return e.get("status") == "待处理").size()
	_hint("event", str(jobs) if jobs else "")
	_hint("task", "领" if reward else "")
	_hint("shift", "+" if GameState.cafe_slots.has(-1) else "", true)
	_hint("market", "免费" if free_market else "", true)
	_hint("clean", "!" if GameState.room_cleanliness < 20 else "")
	var sick := GameState.cats.filter(func(cat): return cat.sick and not cat.get("treatment",false)).size()
	_hint("clinic", str(sick) if sick else "")
	_hint("care", str(care) if care else "")
	_hint("report", "!" if GameState.cafe_operation.get("report_unread", false) else "")
	_hint("dispatch", "完成" if notices.dispatch else "")
	var breed := "♥" if notices.breed else ""
	if not GameState.breeding.is_empty():
		var left := maxi(0, ceili(float(GameState.breeding.finish) - Time.get_unix_time_from_system()))
		breed = "%d:%02d" % [left / 60, left % 60]
	_hint("breed", breed)
