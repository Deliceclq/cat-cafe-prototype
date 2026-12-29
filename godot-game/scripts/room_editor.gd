extends Control

signal hint(message: String)
signal focus_requested(center: Vector2)
signal placement_changed(kind: String)

# All coordinates are local to the panorama. The HUD and the camera stay in main.
const CELL := Vector2(92, 58)
const ORIGIN := Vector2(125.778, 410)
const COLS := 22
const ROWS := 11
const ROOMS := {
	"house": ["litter_box", "cat_tree", "bed"],
	"cafe": ["coffee_table", "window", "plant"]
}
const FOOTPRINT := {
	"litter_box": Vector2i(2, 1), "cat_tree": Vector2i(2, 2), "bed": Vector2i(3, 2),
	"coffee_table": Vector2i(3, 2), "window": Vector2i(3, 1), "plant": Vector2i(1, 1)
}
# The stored cell and its lower edge stay fixed when the artwork changes.
# Only the physical base needs to block cats and determine take-off points.
const FURNITURE_SCALE := .64
const WIDTH := {
	"litter_box": 208, "cat_tree": 296, "bed": 292,
	"coffee_table": 308, "window": 310, "plant": 166
}
const NO_POINTER := -2
const MOUSE_POINTER := -1
const WebArt := preload("res://scripts/web_art.gd")
const Layout = preload("res://scripts/cafe_layout.gd")
const Paths = preload("res://scripts/room_paths.gd")

var _room := ""
var _saved: Dictionary = {}
var _draft: Dictionary = {}
var _textures: Dictionary = {}
var _masks: Dictionary = {}
var _surfaces: Dictionary = {}
var _bounds: Dictionary = {}
var _upgrading := {}
var _editing := false
var _selected := ""
var _pointer := NO_POINTER
var _grab_offset := Vector2.ZERO
var _candidate := Vector2i.ZERO
var adjusted := false

# Keep existing saves intact: the first table is "coffee_table", then
# "coffee_table#2", "coffee_table#3", ... . Only their positions are unique.
func _kind(key: String) -> String:
	return key.get_slice("#", 0)

func _instance_key(kind: String, number: int) -> String:
	return kind if number == 1 else "%s#%d" % [kind, number]

func _valid_instance(key: String) -> bool:
	var kind := _kind(key)
	if kind not in ROOMS.get(_room, []):
		return false
	var number := 1 if key == kind else key.get_slice("#", 1).to_int()
	return number >= 1 and number <= int(GameState.furniture_counts.get(kind, 0)) and key == _instance_key(kind, number)

func setup(scene: String, placements: Dictionary) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_room = scene
	_editing = false
	_selected = ""
	_pointer = NO_POINTER
	_draft = {}
	adjusted = false
	var files = JavaScriptBridge.get_interface("catFurniture") if scene == "house" and OS.has_feature("web") else null
	for key: String in ROOMS.get(scene, []):
		var path := "res://assets/ui/room_furniture/%s.png" % key
		if not _textures.has(key) and ResourceLoader.exists(path):
			var texture := load(path) as Texture2D
			if texture:
				_textures[key] = ImageTexture.create_from_image(texture.get_image()) if files != null else texture
				_update_mask(key)
		if files != null and _textures.has(key) and not _upgrading.has(key):
			_upgrade_furniture(key, str(files[key]))
	var displaced := {}
	for key in placements:
		if not key is String or not _valid_instance(key):
			continue
		var raw: Variant = placements[key]
		if not raw is Array or raw.size() != 2:
			continue
		if not (raw[0] is float or raw[0] is int) or not (raw[1] is float or raw[1] is int):
			continue
		var cell := Vector2i(int(raw[0]), int(raw[1]))
		if _fits(key, cell):
			_draft[key] = [cell.x, cell.y]
		elif _room == "cafe":
			displaced[key] = cell
	# Place undisturbed items first. Only the preview changes until Save;
	# anything without a free location remains in the player's inventory.
	for key: String in displaced:
		var nearby := _best_cell(key, _base_rect(key, displaced[key]).get_center())
		if nearby.x >= 0:
			_draft[key] = [nearby.x, nearby.y]
		adjusted = true
	if _room == "cafe":
		# Reserve room for future expansions as well as today's seats.
		while not _draft.is_empty() and not service_accessible():
			_draft.erase(_draft.keys()[-1])
			adjusted = true
	_saved = _draft.duplicate(true)
	queue_redraw()

func _update_mask(key: String) -> void:
	var pixels: Image = _textures[key].get_image()
	var mask := BitMap.new()
	mask.create_from_image_alpha(pixels, 0.15)
	_masks[key] = mask
	var bounds := Rect2(pixels.get_used_rect())
	var ratio := float(WIDTH[key]) * FURNITURE_SCALE / pixels.get_width()
	_bounds[key] = Rect2(bounds.position * ratio, bounds.size * ratio)
	# A drop must hit the furniture itself, excluding its translucent floor
	# shadow. Keep the same shared object when the Web texture gains detail.
	var surface: Dictionary = _surfaces.get_or_add(key, {})
	var solid := BitMap.new()
	solid.create_from_image_alpha(pixels, .5)
	surface.mask = solid
	surface.edges = []
	var local := Transform2D.IDENTITY.scaled(Vector2.ONE * ratio)
	for edge: PackedVector2Array in solid.opaque_to_polygons(Rect2i(Vector2i.ZERO, pixels.get_size()), .8 / ratio):
		# Round the rim outside corners and table legs before stroking it.
		for rim in Geometry2D.offset_polygon(local * edge, 5.0, Geometry2D.JOIN_ROUND):
			rim.append(rim[0])
			surface.edges.append(rim)

func _upgrade_furniture(key: String, url: String) -> void:
	_upgrading[key] = true
	if await WebArt.upgrade(url, _textures[key], Vector2i(512, 512)):
		_update_mask(key)
		queue_redraw()
	else:
		_upgrading.erase(key)

func begin_edit() -> void:
	_editing = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()

func remaining(kind: String) -> int:
	var count := int(GameState.furniture_counts.get(kind, 0))
	for key: String in _draft:
		if _kind(key) == kind:
			count -= 1
	return maxi(0, count)

func select_item(kind: String) -> void:
	if not _editing or active_drag() or kind not in ROOMS[_room]:
		return
	var count := int(GameState.furniture_counts.get(kind, 0))
	if count <= 0:
		return
	if not _textures.has(kind):
		hint.emit("暂时无法载入这件家具")
		return
	# Reuse holes left by put-away items. When all are placed, cycle between
	# copies so that even a partly hidden one can be selected and moved.
	var next := kind
	for number in range(1, count + 1):
		var key := _instance_key(kind, number)
		if not _draft.has(key):
			_place_new(key)
			return
		if key == _selected and number < count:
			next = _instance_key(kind, number + 1)
	_selected = next
	focus_requested.emit(_base_rect(next, _cell(next)).get_center())
	queue_redraw()

func _place_new(key: String) -> void:
	var center := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect().get_center()
	var best := _best_cell(key, center, true)
	if best.x < 0:
		hint.emit("没有足够的空位，请先收起其他家具")
		return
	_draft[key] = [best.x, best.y]
	_selected = key
	placement_changed.emit(_kind(key))
	focus_requested.emit(_base_rect(key, best).get_center())
	queue_redraw()

func _best_cell(key: String, center: Vector2, suggest := false) -> Vector2i:
	var best_score := INF
	var best := Vector2i(-1, -1)
	for y in ROWS:
		for x in COLS:
			var cell := Vector2i(x, y)
			if _fits(key, cell):
				var score := _placement_score(key, cell, center)
				if suggest and _room == "cafe":
					var area := _base_rect(key, cell)
					match _kind(key):
						"plant":
							score += mini(x, COLS - 1 - x) * 40000.0
						"coffee_table":
							var proximity := INF
							for seat: Vector2 in Layout.SEATS:
								proximity = minf(proximity, area.get_center().distance_squared_to(seat - Vector2(0, 138)))
							score += proximity
				if score < best_score:
					best_score = score
					best = cell
	return best

func remove_selected() -> void:
	if not _editing or active_drag():
		return
	if _selected.is_empty():
		hint.emit("请先选中要收起的家具")
		return
	_draft.erase(_selected)
	placement_changed.emit(_kind(_selected))
	_selected = ""
	queue_redraw()

func finish_edit(save: bool) -> Dictionary:
	if save and _editing:
		_saved = _draft.duplicate(true)
		adjusted = false
	_draft = _saved.duplicate(true)
	_editing = false
	_selected = ""
	_pointer = NO_POINTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()
	return _saved.duplicate(true)

func active_drag() -> bool:
	return _pointer != NO_POINTER

func _feet(key: String, cell: Vector2i) -> Rect2:
	var base := _base_rect(key, cell)
	var size_on_floor := base.size * FURNITURE_SCALE
	return Rect2(Vector2(base.get_center().x - size_on_floor.x * .5, base.end.y - size_on_floor.y), size_on_floor)

func service_accessible() -> bool:
	if _room != "cafe":
		return true
	var obstacles: Array[Rect2] = []
	for key: String in _draft:
		var cell := _cell(key)
		if not _fits(key, cell):
			return false
		obstacles.append(_feet(key, cell))
	var paths := Paths.new()
	paths.setup(_room, obstacles)
	return paths.service_accessible() and paths.cafe_pairs(Layout.SEATS.size()).size() == Layout.SEATS.size()

func furnishings() -> Array[Dictionary]:
	# The sprite, preview and collision base share a bottom-centre anchor.
	var items: Array[Dictionary] = []
	for key: String in _saved:
		var kind := _kind(key)
		if _textures.has(kind):
			var cell := Vector2i(_saved[key][0], _saved[key][1])
			items.append({"key": key, "kind": kind, "texture": _textures[kind], "rect": _sprite_rect(key, cell),
				"footprint": _feet(key, cell), "surface": _surfaces[kind]})
	return items

func _cell(key: String) -> Vector2i:
	if key == _selected and active_drag():
		return _candidate
	return Vector2i(_draft[key][0], _draft[key][1])

func _base_rect(key: String, cell: Vector2i) -> Rect2:
	return Rect2(ORIGIN + Vector2(cell) * CELL, Vector2(FOOTPRINT[_kind(key)]) * CELL)

func _sprite_rect(key: String, cell: Vector2i) -> Rect2:
	var base := _base_rect(key, cell)
	var side := float(WIDTH[_kind(key)]) * FURNITURE_SCALE
	return Rect2(Vector2(base.get_center().x - side * 0.5, base.end.y - side * 0.90), Vector2.ONE * side)

# Prefer an unobscured first preview near the visible center. Manual drags
# still allow objects to overlap in perspective when their feet don't collide.
func _placement_score(key: String, cell: Vector2i, center: Vector2) -> float:
	var box: Rect2 = _bounds[_kind(key)]
	box.position += _sprite_rect(key, cell).position
	var score := _base_rect(key, cell).get_center().distance_squared_to(center)
	for other: String in _draft:
		var kind := _kind(other)
		if _bounds.has(kind):
			var occupied: Rect2 = _bounds[kind]
			occupied.position += _sprite_rect(other, _cell(other)).position
			score += box.intersection(occupied).get_area() * 4.0
	return score

# Narrow the back rows to stay inside the sloping walls. The cafe starts
# further forward so the counter and its working area remain unobstructed.
func _floor_cell(cell: Vector2i) -> bool:
	if cell.y < (2 if _room == "cafe" else 0) or cell.y >= ROWS:
		return false
	var margin := maxi(0, ceili((350.0 - cell.y * 34.0) / CELL.x))
	return cell.x >= margin and cell.x < COLS - margin

func _fits(key: String, cell: Vector2i) -> bool:
	var footprint := Rect2i(cell, FOOTPRINT[_kind(key)])
	if not _floor_cell(cell) or not _floor_cell(footprint.end - Vector2i.ONE):
		return false
	if not _floor_cell(Vector2i(footprint.end.x - 1, cell.y)):
		return false
	if _room == "cafe":
		if Layout.reserved(_feet(key, cell)):
			return false
		# Existing freestanding window benches may stay where the player
		# put them. New ones follow the back or sloping side walls.
		if _kind(key) == "window" and cell.y > 3 and cell.x > 3 and footprint.end.x < COLS - 3:
			if _editing and _saved.get(key, []) != [cell.x, cell.y]:
				return false
	for other: String in _draft:
		if other != key and footprint.intersects(Rect2i(_cell(other), FOOTPRINT[_kind(other)])):
			return false
	return true

func _draw_order() -> Array:
	var keys := _draft.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		return _base_rect(a, _cell(a)).end.y < _base_rect(b, _cell(b)).end.y
	)
	if _editing and not _selected.is_empty():
		keys.erase(_selected)
		keys.append(_selected)
	return keys

func _draw() -> void:
	# Outside the editor the room sorts furniture, guests and cats together.
	if not _editing:
		return
	if _room == "cafe":
		Layout.draw_door(self, 0.0)
	for y in ROWS:
		for x in COLS:
			if _floor_cell(Vector2i(x, y)):
				var tile := Rect2(ORIGIN + Vector2(x, y) * CELL, CELL).grow(-2)
				draw_rect(tile, Color("fff3d52d"))
				draw_rect(tile, Color("fffbe2ab"), false, 2)
	if _room == "cafe":
		for zone: Rect2 in Layout.RESERVED:
			draw_rect(zone, Color("a8603028"))
			draw_rect(zone, Color("fff1c2bc"), false, 2)
		for point: Vector2 in Layout.QUEUE:
			draw_arc(point, 24, 0, TAU, 24, Color("fff8dd"), 3, true)
		for i in range(1, Layout.WALKWAY.size()):
			draw_dashed_line(Layout.WALKWAY[i-1], Layout.WALKWAY[i], Color("fffae1"), 5, 14)
	var invalid := not _selected.is_empty() and not _fits(_selected, _cell(_selected))
	var tint := Color("df4c41") if invalid else Color("409e53")
	if not _selected.is_empty():
		var extent: Vector2i = FOOTPRINT[_kind(_selected)]
		for y in extent.y:
			for x in extent.x:
				var cell := _cell(_selected) + Vector2i(x, y)
				var tile := Rect2(ORIGIN + Vector2(cell) * CELL, CELL).grow(-2)
				draw_rect(tile, Color(tint, 0.55))
				draw_rect(tile, tint, false, 4)
	for key: String in _draw_order():
		var kind := _kind(key)
		if _textures.has(kind):
			var color := Color("ffb0a5ce") if key == _selected and invalid else Color.WHITE
			draw_texture_rect(_textures[kind], _sprite_rect(key, _cell(key)), false, color)
	if not _selected.is_empty():
		# The lower rim remains visible even when the object covers the cells.
		var base := _base_rect(_selected, _cell(_selected))
		var corner := Vector2(base.position.x, base.end.y)
		draw_line(corner, base.end, Color("fff8eb"), 10, true)
		draw_line(corner, base.end, tint, 6, true)

func _item_at(point: Vector2) -> String:
	var keys := _draw_order()
	keys.reverse()
	for key: String in keys:
		var kind := _kind(key)
		var rect := _sprite_rect(key, _cell(key))
		if rect.has_point(point) and _masks.has(kind):
			var mask: BitMap = _masks[kind]
			var pixel := Vector2i((point - rect.position) / rect.size * Vector2(mask.get_size()))
			if mask.get_bitv(pixel):
				return key
	return ""

# A miss passes straight to the panorama, including transparent sprite corners.
func _has_point(point: Vector2) -> bool:
	return _editing and not _item_at(point).is_empty()

func _gui_input(event: InputEvent) -> void:
	if not _editing:
		return
	if event is InputEventScreenTouch:
		_pointer_button(event.index, event.position, event.pressed, event.canceled)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pointer_button(MOUSE_POINTER, event.position, event.pressed, event.canceled)
	elif event is InputEventScreenDrag and _pointer == event.index:
		_move_candidate(event.position)
	elif event is InputEventMouseMotion and _pointer == MOUSE_POINTER:
		_move_candidate(event.position)

func _pointer_button(id: int, point: Vector2, pressed: bool, canceled: bool) -> void:
	if pressed and not canceled and not active_drag():
		var key := _item_at(point)
		if key.is_empty():
			return
		_selected = key
		_candidate = _cell(key)
		_grab_offset = point - _base_rect(key, _candidate).position
		_pointer = id
		queue_redraw()
	elif id == _pointer and (not pressed or canceled):
		if not canceled:
			_move_candidate(point)
			if _fits(_selected, _candidate):
				_draft[_selected] = [_candidate.x, _candidate.y]
			elif _room == "cafe" and Layout.reserved(_feet(_selected, _candidate)):
				hint.emit("请留出入口、等位区和收银通道")
			elif _room == "cafe" and _kind(_selected) == "window":
				hint.emit("请把窗台放在后方或两侧的空位")
			else:
				hint.emit("这里放不下，已移回原位")
		_pointer = NO_POINTER
		queue_redraw()

func _move_candidate(point: Vector2) -> void:
	var cell := Vector2i(((point - _grab_offset - ORIGIN) / CELL).round())
	if _candidate != cell:
		_candidate = cell
		queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and active_drag():
		_pointer = NO_POINTER
		queue_redraw()
