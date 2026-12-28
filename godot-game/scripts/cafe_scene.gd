extends Control

signal cat_selected(cat_id: int)
signal guest_selected(customer_id: int)

const Room = preload("res://scripts/cafe_room.gd")
const Customer = preload("res://scripts/cafe_customer.gd")
const Cat = preload("res://scripts/cat_sprite.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const Flat = preload("res://scripts/flat_ui.gd")
const WINDOW = preload("res://assets/ui/flat_hud/window.png")
var service
var elapsed: float = 0.0
var scene_scale: float = 1.0
var origin := Vector2.ZERO
var drawn_positions: Dictionary = {}
var cat_motion: Dictionary = {}
var receipts: Array[Dictionary] = []
var box_styles: Dictionary = {}
var font: Font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	clip_contents = true
	font = Flat.font()
	service.payment_received.connect(_payment)
	visibility_changed.connect(func() -> void:
		drawn_positions.clear()
		cat_motion.clear()
		receipts.clear())

func _process(delta: float) -> void:
	if not is_visible_in_tree() or service == null:
		return
	elapsed += delta
	var active := {}
	for guest in service.customers:
		var key := "guest-%d" % int(guest["id"])
		active[key] = true
		var position: Vector2 = drawn_positions.get(key, guest["position"])
		drawn_positions[key] = position.move_toward(guest["position"], delta * 115.0)
	for id in service.cat_actors:
		var key := "cat-%d" % int(id)
		active[key] = true
		_animate_cat(key, service.cat_actors[id], delta)
	for key in drawn_positions.keys():
		if not active.has(key):
			drawn_positions.erase(key)
			cat_motion.erase(key)
	for receipt in receipts.duplicate():
		receipt["age"] = float(receipt["age"]) + delta
		if float(receipt["age"]) > 2.5:
			receipts.erase(receipt)
	queue_redraw()

func _cat_scale() -> float:
	return .78 if service.seat_capacity() == 2 else .66

func _animate_cat(key: String, actor: Dictionary, dt: float) -> void:
	var target: Vector2 = actor.position
	var pos: Vector2 = drawn_positions.get(key, target)
	if not cat_motion.has(key):
		cat_motion[key] = {"action": "sit", "phase": 0.0, "facing": actor.facing}
	var motion: Dictionary = cat_motion[key]
	# The simulation updates its target every quarter second. Hold the pose
	# between ticks and catch up to the last target before sitting down.
	if pos != target or actor.state in ["walking", "approaching"]:
		var next: Vector2 = actor.path[0] if pos == target and not actor.path.is_empty() else target
		var available := Cat.prepare_walk(motion, dt, next.x - pos.x)
		if available > 0:
			var speed := 64.0 if actor.state == "walking" else 135.0
			var moved := pos.move_toward(target, available * speed)
			Cat.step(motion, pos.distance_to(moved), _cat_scale())
			pos = moved
	else:
		Cat.rest(motion, "pet" if actor.state == "interacting" else "sit", dt, actor.facing)
	drawn_positions[key] = pos

func _payment(amount: int, tip: int, position: Vector2) -> void:
	if not is_visible_in_tree():
		return
	receipts.append({"amount": amount, "tips": tip, "position": position, "age": 0.0})

func _box(rect: Rect2, color: String, radius: int = 12, border: String = "") -> void:
	var key := color + ":" + str(radius) + border
	if not box_styles.has(key):
		box_styles[key] = Flat.box(color, radius, border, 0 if border.is_empty() else 2)
	draw_style_box(box_styles[key], rect)

func _text(text: String, position: Vector2, font_size: int = 19, color: String = Flat.INK) -> void:
	draw_string(font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color))

func _world_transform() -> void:
	draw_set_transform(origin, 0, Vector2.ONE * scene_scale)

func _caption(text: String, position: Vector2, color: String = Flat.INK) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var x := clampf(position.x - width * .5, 14, Room.SIZE.x - width - 14)
	var y := minf(position.y + 8, Room.SIZE.y - 34)
	_box(Rect2(x - 9, y, width + 18, 30), Flat.PAPER, 15)
	_text(text, Vector2(x, y + 21), 18, color)

func _icon(key: String, area: Rect2) -> void:
	draw_texture_rect_region(Flat.SHEET, area, Flat.IconMap.region(key))

func _draw_room() -> void:
	# The floor and seating all use the same Room coordinates as pathfinding.
	_box(Rect2(Vector2.ZERO, Room.SIZE), "fbe4bf", 30)
	_box(Rect2(0, 0, 680, 214), "f8eecf", 30)
	draw_rect(Rect2(0, 176, 680, 34), Color("f8eecf"))
	draw_rect(Rect2(0, 197, 680, 16), Color("d5a477"))
	for row in 7:
		var y := 213 + row * 55
		draw_line(Vector2(0, y), Vector2(680, y), Color("e9caa0"), 1.5)
		for col in 4:
			var x := col * 175 + (50 if row % 2 else 125)
			draw_line(Vector2(x, y), Vector2(x, y + 55), Color("e9caa0"), 1.5)
	for x in [36, 137]:
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, 214), Vector2(x+88, 214), Vector2(x+203, 456), Vector2(x+115, 456)
		]), Color("fffbdc60"))
	_box(Rect2(18, 12, 295, 183), Flat.PAPER, 12)
	draw_texture_rect_region(WINDOW, Rect2(25, 18, 281, 168), Rect2(0, 0, 1440, 895))
	_box(Rect2(14, 186, 305, 12), "cc9869", 6)
	# Striped awning, counter and till.
	for i in 9:
		var color := Flat.CORAL if i % 2 == 0 else Flat.PAPER
		_box(Rect2(341 + 31 * i, 12, 31, 47), color, 14)
		draw_rect(Rect2(341 + 31 * i, 12, 31, 25), Color(color))
	_icon("to_cafe", Rect2(442, 63, 79, 79))
	_text("来坐坐，今天也有猫陪你。", Vector2(351, 156), 18, Flat.MUTED)
	_box(Rect2(157, 156, 169, 55), "c38a5b", 10)
	_box(Rect2(150, 148, 183, 18), "f5c692", 8, "976446")
	_icon("cafe", Rect2(188, 80, 78, 78))
	_text("收银", Vector2(206, 197), 19, Flat.PAPER)
	_draw_tower()
	_draw_bed()
	if service.seat_capacity() == 2:
		_box(Rect2(194, 253, 452, 166), "89baab", 68)
		_box(Rect2(202, 261, 436, 150), "c9e4d5", 60, Flat.PAPER)
	for index in service.seat_capacity():
		_draw_table(index)
	_box(Rect2(29, 536, 116, 57), "448272", 23)
	_text("入口", Vector2(65, 572), 21, Flat.PAPER)
	var waiting: int = int(service.summary().get("waiting", 0))
	if waiting > 0:
		_text("等位 %d 人" % waiting, Vector2(160, 587), 19, "914630")

func _draw() -> void:
	if service == null or font == null:
		return
	scene_scale = minf(size.x / Room.SIZE.x, size.y / Room.SIZE.y)
	origin = (size - Room.SIZE * scene_scale) * .5
	_world_transform()
	_draw_room()
	var actors: Array[Dictionary] = []
	for guest in service.customers:
		var position: Vector2 = drawn_positions.get("guest-%d" % int(guest["id"]), guest["position"])
		actors.append({"kind": "guest", "position": position, "data": guest})
	for id in service.cat_actors:
		var actor: Dictionary = service.cat_actors[id]
		var position: Vector2 = drawn_positions.get("cat-%d" % int(id), actor["position"])
		actors.append({"kind": "cat", "position": position, "data": actor})
	actors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["position"].y < b["position"].y)
	for actor in actors:
		if actor["kind"] == "guest":
			_draw_guest(actor["position"], actor["data"])
		else:
			_draw_cat(actor["position"], actor["data"])
	for receipt in receipts:
		var position: Vector2 = receipt["position"] + Vector2(-70, -116 - float(receipt["age"]) * 15)
		var message := "+%d 金币 · 含小费 %d" % [int(receipt["amount"]), int(receipt["tips"])]
		var width := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		_box(Rect2(position + Vector2(-12, -26), Vector2(width + 24, 40)), Flat.YELLOW, 20)
		_text(message, position, 20)
	draw_set_transform(Vector2.ZERO)

func _draw_tower() -> void:
	_box(Rect2(590, 239, 61, 12), "c98654", 6)
	draw_line(Vector2(610, 242), Vector2(610, 169), Color("d4a16f"), 12)
	draw_line(Vector2(633, 242), Vector2(633, 195), Color("d4a16f"), 9)
	_box(Rect2(574, 157, 74, 18), Flat.MINT, 9, "5f8e7e")
	_box(Rect2(612, 189, 48, 13), Flat.MINT, 6, "5f8e7e")
	draw_line(Vector2(586, 175), Vector2(586, 197), Color("845e46"), 2)
	_icon("yarn", Rect2(573, 194, 27, 27))

func _draw_bed() -> void:
	_ellipse(Rect2(49, 384, 103, 40), Color("cb8357"))
	_ellipse(Rect2(54, 377, 93, 38), Color(Flat.PAPER))
	_ellipse(Rect2(62, 380, 77, 29), Color("ffab90"))
	_icon("paw", Rect2(85, 379, 29, 29))

func _ellipse(rect: Rect2, color: Color) -> void:
	var points := PackedVector2Array()
	for index in 24:
		var angle := index * TAU / 24.0
		points.append(rect.get_center() + Vector2(cos(angle) * rect.size.x * .5, sin(angle) * rect.size.y * .5))
	draw_colored_polygon(points, color)

func _draw_table(index: int) -> void:
	var position: Vector2 = Room.seat_position(index)
	var guest: Dictionary = {}
	for customer in service.customers:
		if int(customer["seat"]) == index:
			guest = customer
			break
	var rect: Rect2 = Room.table_rect(index)
	draw_line(rect.get_center() + Vector2(-35, 12), rect.get_center() + Vector2(-42, 44), Color("#ac8765"), 7)
	draw_line(rect.get_center() + Vector2(35, 12), rect.get_center() + Vector2(42, 44), Color("#ac8765"), 7)
	_box(rect, "b97d50", 22)
	_box(Rect2(rect.position, Vector2(rect.size.x, rect.size.y - 6)), "ffe1a8", 21, "b97d50")
	_box(Rect2(position + Vector2(-24, -9), Vector2(48, 22)), "67aa95" if not guest.is_empty() else "fff4d2", 11, "b97d50")
	if guest.is_empty():
		_text("空座 %d" % (index + 1), rect.position + Vector2(34, 29), 18, "70452b")
	elif guest["state"] == "consuming" or guest["state"] == "interacting":
		draw_circle(rect.get_center() + Vector2(-44, -2), 12, Color("#fffaf0"))
		draw_circle(rect.get_center() + Vector2(-44, -4), 7, Color("#ae7e59"))
		_box(Rect2(rect.get_center() + Vector2(33, -10), Vector2(21, 15)), "#ca8268", 4)
		_box(Rect2(rect.get_center() + Vector2(33, -13), Vector2(21, 6)), "#fff6e4", 3)
		draw_circle(rect.get_center() + Vector2(44, -15), 4, Color("#d95358"))

func _draw_guest(pos: Vector2, customer: Dictionary) -> void:
	var action := "idle"
	match str(customer.state):
		"entering", "seating", "checkout", "leaving": action = "walk"
		"interacting": action = "pet"
		"consuming": action = "drink"
		"paying": action = "pay"
	var facing := -1.0 if action == "pet" else float(customer.facing)
	var zoom := .78 if service.seat_capacity() == 2 else .66
	_ellipse(Rect2(pos - Vector2(29, 6), Vector2(58, 13)), Color("53271522"))
	preload("res://scripts/guest_sprite.gd").paint(self, origin + pos * scene_scale,
		customer.type, action, facing, elapsed, zoom * scene_scale)
	_world_transform()
	_caption(Customer.STATE_LABELS[customer.state], pos)

func _draw_cat(pos: Vector2, actor: Dictionary) -> void:
	var cat: Dictionary = service.store.get_cat(int(actor.id))
	var motion: Dictionary = cat_motion.get("cat-%d" % int(actor.id),
		{"action": "sit", "phase": 0.0, "facing": actor.facing})
	var zoom := _cat_scale()
	var coat := int(Roster.coat_for(cat))
	if motion.get("coat", -1) != coat:
		motion.coat = coat
		motion.sheet = Cat.local_sheet(coat)
	_ellipse(Rect2(pos - Vector2(33, 6), Vector2(66, 13)), Color("53271522"))
	Cat.paint(self, origin + pos * scene_scale,
		motion.sheet, coat, motion.action, motion.facing, motion.phase, zoom * scene_scale,
		Roster.variant_for(cat), Roster.eye_layer_for(cat))
	_world_transform()
	_caption(String(cat.get("name", "猫咪")), pos, "34685c")
	if motion.action == "pet":
		var center := pos + Vector2(16, -145 * zoom - sin(elapsed * 3) * 5)
		_icon("love", Rect2(center - Vector2(13, 13), Vector2(26, 26)))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_pick((event.position - origin) / scene_scale)
	elif event is InputEventScreenTouch and event.pressed:
		_pick((event.position - origin) / scene_scale)

func _pick(position: Vector2) -> void:
	for id in service.cat_actors:
		var actor: Dictionary = service.cat_actors[id]
		var drawn: Vector2 = drawn_positions.get("cat-%d" % int(id), actor["position"])
		if position.distance_to(drawn - Vector2(0, 30)) < 49:
			cat_selected.emit(int(id))
			return
	for customer in service.customers:
		var drawn: Vector2 = drawn_positions.get("guest-%d" % int(customer.id), customer.position)
		if Rect2(drawn - Vector2(40, 115), Vector2(80, 130)).has_point(position):
			guest_selected.emit(int(customer["id"]))
			return
