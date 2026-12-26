extends Control

signal cat_selected(cat_id: int)
signal guest_selected(customer_id: int)

const Room = preload("res://scripts/cafe_room.gd")
const Customer = preload("res://scripts/cafe_customer.gd")
var service
var elapsed: float = 0.0
var scene_scale: float = 1.0
var origin := Vector2.ZERO
var drawn_positions: Dictionary = {}
var receipts: Array[Dictionary] = []
var box_styles: Dictionary = {}
var font: Font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	font = preload("res://assets/fonts/CatCafeSC.ttf") if OS.has_feature("web") else ThemeDB.fallback_font
	service.payment_received.connect(_payment)
	visibility_changed.connect(func() -> void:
		drawn_positions.clear()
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
		var actor: Dictionary = service.cat_actors[id]
		var position: Vector2 = drawn_positions.get(key, actor["position"])
		var speed := 64.0 if actor.state == "walking" else 135.0
		drawn_positions[key] = position.move_toward(actor["position"], delta * speed)
	for key in drawn_positions.keys():
		if not active.has(key):
			drawn_positions.erase(key)
	for receipt in receipts.duplicate():
		receipt["age"] = float(receipt["age"]) + delta
		if float(receipt["age"]) > 2.5:
			receipts.erase(receipt)
	queue_redraw()

func _payment(amount: int, tip: int, position: Vector2) -> void:
	if not is_visible_in_tree():
		return
	receipts.append({"amount": amount, "tips": tip, "position": position, "age": 0.0})

func _box(rect: Rect2, color: String, radius: int = 12, border: String = "") -> void:
	var key := color + ":" + str(radius) + border
	if not box_styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = Color(color)
		style.set_corner_radius_all(radius)
		if not border.is_empty():
			style.border_color = Color(border)
			style.set_border_width_all(2)
		box_styles[key] = style
	draw_style_box(box_styles[key], rect)

func _text(text: String, position: Vector2, font_size: int = 19, color: String = "#6c6251") -> void:
	draw_string(font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color))

func _world_transform() -> void:
	draw_set_transform(origin, 0, Vector2.ONE * scene_scale)

func _sprite_transform(position: Vector2, scale_factor: float, facing: float = 1.0) -> void:
	draw_set_transform(origin + position * scene_scale, 0, Vector2(facing, 1) * scene_scale * scale_factor)

func _caption(text: String, position: Vector2, color: String = "#5c4839") -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	_box(Rect2(position.x - width * .5 - 10, position.y + 9, width + 20, 31), "#fffbef", 13)
	_text(text, position + Vector2(-width * .5, 31), 19, color)

func _heart(center: Vector2, radius: float, tint: Color) -> void:
	draw_circle(center + Vector2(-.45, -.25) * radius, radius * .55, tint)
	draw_circle(center + Vector2(.45, -.25) * radius, radius * .55, tint)
	draw_colored_polygon(PackedVector2Array([center + Vector2(-.97, -.1) * radius,
		center + Vector2(.97, -.1) * radius, center + Vector2(0, .95) * radius]), tint)

func _draw() -> void:
	if service == null or font == null:
		return
	scene_scale = minf(size.x / Room.SIZE.x, size.y / Room.SIZE.y)
	origin = (size - Room.SIZE * scene_scale) * .5
	_world_transform()
	_box(Rect2(Vector2.ZERO, Room.SIZE), "#f4ebdc", 22)
	draw_rect(Rect2(0, 200, 680, 400), Color("#ead7ba"))
	for row in 8:
		draw_line(Vector2(0, 202 + row * 54), Vector2(680, 202 + row * 54), Color("#dcc5a5"), 1.5)
		for col in 5:
			var x: float = col * 145 + (70 if row % 2 else 0)
			draw_line(Vector2(x, 202 + row * 54), Vector2(x, 256 + row * 54), Color("#e0c9a9"), 1.5)
	_box(Rect2(37, 34, 159, 166), "#b9b99c", 35)
	_box(Rect2(46, 43, 141, 148), "#c7dfd8", 30)
	draw_circle(Vector2(148, 75), 18, Color("#fff4c8"))
	draw_line(Vector2(116, 46), Vector2(116, 187), Color("#fff5e3"), 8)
	draw_line(Vector2(48, 122), Vector2(186, 122), Color("#fff5e3"), 7)
	_box(Rect2(31, 190, 172, 15), "#be9e79", 5)
	_box(Rect2(254, 44, 296, 92), "#fff9ec", 10, "#d9c4a1")
	_text("THE LITTLE CAT CAFÉ", Vector2(274, 82), 23, "#7c8468")
	_text("来坐坐，今天也有猫陪你。", Vector2(279, 113), 18)
	_box(Rect2(180, 160, 150, 46), "#c8a080", 10)
	_box(Rect2(174, 153, 161, 20), "#f0d4ac", 7)
	_box(Rect2(224, 136, 47, 24), "#91a48d", 5)
	_text("收银", Vector2(214, 198), 17, "#fff9ef")
	_draw_tower()
	_draw_bed()
	if service.seat_capacity() == 2:
		_box(Rect2(194, 262, 452, 149), "#d6b996", 56)
		_box(Rect2(194, 258, 452, 149), "#f7ecd4", 56, "#e1b894")
		_box(Rect2(203, 267, 434, 131), "#f6e4cc", 48, "#fffbeb")
	for index in service.seat_capacity():
		_draw_table(index)
	_box(Rect2(29, 536, 116, 70), "#a9b499", 16)
	_box(Rect2(35, 542, 104, 62), "#91a485", 12, "#dae0c3")
	_text("入口", Vector2(66, 580), 21, "#fffbeb")
	var waiting: int = int(service.summary().get("waiting", 0))
	if waiting > 0:
		_text("等位 %d 人" % waiting, Vector2(160, 592), 19, "#a77368")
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
		_box(Rect2(position + Vector2(-12, -26), Vector2(191, 40)), "#fff6d5", 12, "#e4c487")
		_text("+%d 金币 · 含小费 %d" % [int(receipt["amount"]), int(receipt["tips"])], position, 20, "#966326")
	draw_set_transform(Vector2.ZERO)

func _draw_tower() -> void:
	_box(Rect2(590, 239, 61, 12), "#b99b7b", 6)
	draw_line(Vector2(610, 242), Vector2(610, 169), Color("#c4a581"), 12)
	draw_line(Vector2(633, 242), Vector2(633, 195), Color("#c4a581"), 9)
	_box(Rect2(574, 157, 74, 18), "#a8b99a", 9)
	_box(Rect2(612, 189, 48, 13), "#d0bc9c", 5)
	draw_line(Vector2(586, 175), Vector2(586, 199), Color("#a38773"), 2)
	draw_circle(Vector2(586, 206), 8, Color("#cf8374"))

func _draw_bed() -> void:
	_ellipse(Rect2(53, 385, 95, 33), Color("#bc947b"))
	_ellipse(Rect2(62, 384, 77, 23), Color("#efcfb7"))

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
	_box(rect, "#d3ad7f", 19)
	_box(Rect2(rect.position, Vector2(rect.size.x, rect.size.y - 6)), "#f0d9b4", 18)
	_box(Rect2(position + Vector2(-24, -9), Vector2(48, 22)), "#91a68d" if not guest.is_empty() else "#c8baa0", 8)
	if guest.is_empty():
		_text("空座 %d" % (index + 1), rect.position + Vector2(32, 30), 18, "#8a6846")
	elif guest["state"] == "consuming" or guest["state"] == "interacting":
		draw_circle(rect.get_center() + Vector2(-44, -2), 12, Color("#fffaf0"))
		draw_circle(rect.get_center() + Vector2(-44, -4), 7, Color("#ae7e59"))
		_box(Rect2(rect.get_center() + Vector2(33, -10), Vector2(21, 15)), "#ca8268", 4)
		_box(Rect2(rect.get_center() + Vector2(33, -13), Vector2(21, 6)), "#fff6e4", 3)
		draw_circle(rect.get_center() + Vector2(44, -15), 4, Color("#d95358"))

func _draw_guest(position: Vector2, customer: Dictionary) -> void:
	var type := String(customer["type"])
	var state := String(customer["state"])
	var walking: bool = state in ["entering", "seating", "checkout", "leaving"]
	var stride := sin(elapsed * 10 + int(customer["id"])) * (5.0 if walking else 0.0)
	var bob := absf(sin(elapsed * 10)) * (1.5 if walking else 0.0)
	var interacting := state == "interacting"
	var large: bool = service.seat_capacity() == 2
	_sprite_transform(position, 1.38 if large else 1.05)
	_ellipse(Rect2(-20, -5, 40, 12), Color(0.35, .3, .22, .15))
	draw_line(Vector2(-9, -16), Vector2(-12 + stride, -2), Color("#6f6b70"), 8)
	draw_line(Vector2(9, -16), Vector2(12 - stride, -2), Color("#6f6b70"), 8)
	_ellipse(Rect2(-18 + stride, -5, 12, 7), Color("#564940"))
	_ellipse(Rect2(6 - stride, -5, 12, 7), Color("#564940"))
	_box(Rect2(-21, -45 - bob, 42, 32), String(Customer.TYPES[type]["color"]), 12)
	var hand := Vector2(-39, -40 + sin(elapsed * 6) * 4) if interacting else Vector2(-25, -23)
	draw_line(Vector2(-16, -35), hand, Color("#e7b190"), 7)
	draw_circle(hand, 5.0, Color("#f9cdaa"))
	draw_line(Vector2(18, -35), Vector2(23, -23), Color("#e7b190"), 7)
	draw_circle(Vector2(23, -23), 4, Color("#f9cdaa"))
	var hair := Color("#765045") if type == "cat_lover" else Color("#5c4842")
	draw_circle(Vector2(0, -62 - bob), 23, hair)
	draw_circle(Vector2(0, -58 - bob), 20, Color("#ffdbb7"))
	_ellipse(Rect2(-20, -81 - bob, 30, 15), hair)
	_ellipse(Rect2(6, -79 - bob, 13, 14), hair)
	for side in [-1, 1]:
		draw_circle(Vector2(8 * side, -57 - bob), 2.1, Color("#503a36"))
		_ellipse(Rect2(13 * side - 3, -54 - bob, 6, 3), Color("#eea490"))
	draw_arc(Vector2(0, -53 - bob), 4, 0.0, PI, 10, Color("#a47568"), 1.5)
	if type == "photo":
		_box(Rect2(6, -33, 22, 16), "#6b777e", 4)
		draw_circle(Vector2(17, -25), 5, Color("#b4d0d4"))
	elif type == "vip":
		draw_colored_polygon(PackedVector2Array([Vector2(-14, -80), Vector2(-14, -92), Vector2(-6, -86),
			Vector2(0, -98), Vector2(6, -86), Vector2(14, -92), Vector2(14, -80)]), Color("#e8c16b"))
	elif type == "cat_lover":
		_heart(Vector2(0, -27), 6, Color("#fff6e8"))
	elif state == "consuming":
		_box(Rect2(-9, -33, 18, 13), "#fff9e8", 4)
		_ellipse(Rect2(-8, -36, 16, 6), Color("#945d42"))
	_world_transform()
	_caption(Customer.STATE_LABELS[state], position)

func _draw_cat(position: Vector2, actor: Dictionary) -> void:
	var cat: Dictionary = service.store.get_cat(int(actor["id"]))
	var walking := String(actor["state"]) in ["walking", "approaching"]
	var stride := sin(elapsed * 12) * (3.0 if walking else 0.0)
	_sprite_transform(position, 1.48 if service.seat_capacity() == 2 else 1.16, float(actor["facing"]))
	var coat := Color("#e59a4b") if int(actor["id"]) % 2 else Color("#869caa")
	var stripe := coat.darkened(.24)
	_ellipse(Rect2(-25, -4, 52, 12), Color(0.4, .3, .2, .12))
	draw_arc(Vector2(-20, -20), 13, PI * .5, PI * 1.65 + sin(elapsed * 3) * .22, 16, coat, 6)
	_ellipse(Rect2(-23, -29, 42, 27), coat)
	_ellipse(Rect2(-14, -16, 32, 14), Color("#fff5dc"))
	for x in [-10, -3]:
		draw_line(Vector2(x, -27), Vector2(x + 2, -20), stripe, 3)
	draw_line(Vector2(-11, -12), Vector2(-13 + stride, 0), coat, 7)
	draw_line(Vector2(13, -12), Vector2(13 - stride, 0), coat, 7)
	_box(Rect2(7, -19, 18, 6), "#c96856", 3)
	draw_circle(Vector2(19, -13), 3.3, Color("#f7c85e"))
	draw_circle(Vector2(19, -29), 17, coat)
	draw_colored_polygon(PackedVector2Array([Vector2(7, -37), Vector2(8, -51), Vector2(19, -42)]), coat)
	draw_colored_polygon(PackedVector2Array([Vector2(21, -42), Vector2(32, -51), Vector2(33, -34)]), coat)
	draw_line(Vector2(20, -45), Vector2(21, -39), stripe, 3)
	_ellipse(Rect2(12, -31, 22, 15), Color("#fff5df"))
	for x in [15, 29]:
		draw_circle(Vector2(x, -32), 2.6, Color("#44322b"))
		draw_circle(Vector2(x + .5, -33), .9, Color.WHITE)
	draw_circle(Vector2(23, -26), 2.1, Color("#b66d68"))
	draw_arc(Vector2(21, -24), 2, 0, PI, 8, Color("#614839"), 1.0)
	draw_arc(Vector2(25, -24), 2, 0, PI, 8, Color("#614839"), 1.0)
	_world_transform()
	_caption(String(cat.get("name", "猫咪")), position, "#47644e")
	if actor["state"] == "interacting":
		_heart(position + Vector2(20, -93 - sin(elapsed * 3) * 5), 12, Color("#da666a"))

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
