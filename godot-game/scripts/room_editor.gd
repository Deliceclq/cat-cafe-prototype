extends Control

signal hint(message: String)
signal focus_requested(center: Vector2)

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
const WIDTH := {
	"litter_box": 208, "cat_tree": 296, "bed": 292,
	"coffee_table": 308, "window": 310, "plant": 166
}
const NO_POINTER := -2
const MOUSE_POINTER := -1

var _room := ""
var _saved: Dictionary = {}
var _draft: Dictionary = {}
var _textures: Dictionary = {}
var _masks: Dictionary = {}
var _bounds: Dictionary = {}
var _editing := false
var _selected := ""
var _pointer := NO_POINTER
var _grab_offset := Vector2.ZERO
var _candidate := Vector2i.ZERO

func setup(scene: String, placements: Dictionary) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_room = scene
	_editing = false
	_selected = ""
	_pointer = NO_POINTER
	_draft = {}
	for key: String in ROOMS.get(scene, []):
		var path := "res://assets/ui/room_furniture/%s.png" % key
		if not _textures.has(key) and ResourceLoader.exists(path):
			var texture := load(path) as Texture2D
			if texture:
				_textures[key] = texture
				var pixels := texture.get_image()
				var mask := BitMap.new()
				mask.create_from_image_alpha(pixels, 0.15)
				_masks[key] = mask
				var bounds := Rect2(pixels.get_used_rect())
				var ratio := float(WIDTH[key]) / pixels.get_width()
				_bounds[key] = Rect2(bounds.position * ratio, bounds.size * ratio)
		var raw: Variant = placements.get(key)
		if not _owned(key) or not raw is Array or raw.size() != 2:
			continue
		if not (raw[0] is float or raw[0] is int) or not (raw[1] is float or raw[1] is int):
			continue
		var cell := Vector2i(int(raw[0]), int(raw[1]))
		if _fits(key, cell):
			_draft[key] = [cell.x, cell.y]
	_saved = _draft.duplicate(true)
	queue_redraw()

func begin_edit() -> void:
	_editing = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()

func select_item(key: String) -> void:
	if not _editing or active_drag() or not _owned(key):
		return
	if not _textures.has(key):
		hint.emit("暂时无法载入这件家具")
		return
	if _draft.has(key):
		_selected = key
		focus_requested.emit(_base_rect(key, _cell(key)).get_center())
	else:
		var center := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect().get_center()
		var best_score := INF
		var best := Vector2i.ZERO
		for y in ROWS:
			for x in COLS:
				var cell := Vector2i(x, y)
				if _fits(key, cell):
					var score := _placement_score(key, cell, center)
					if score < best_score:
						best_score = score
						best = cell
		if best_score == INF:
			hint.emit("没有足够的空位，请先收起其他家具")
			return
		_draft[key] = [best.x, best.y]
		_selected = key
	queue_redraw()

func remove_selected() -> void:
	if not _editing or active_drag():
		return
	if _selected.is_empty():
		hint.emit("请先选中要收起的家具")
		return
	_draft.erase(_selected)
	_selected = ""
	queue_redraw()

func finish_edit(save: bool) -> Dictionary:
	if save and _editing:
		_saved = _draft.duplicate(true)
	_draft = _saved.duplicate(true)
	_editing = false
	_selected = ""
	_pointer = NO_POINTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()
	return _saved.duplicate(true)

func active_drag() -> bool:
	return _pointer != NO_POINTER

func furnishings() -> Array[Dictionary]:
	# Use only the saved floor tiles for navigation. Characters can pass
	# behind a tall piece, so its full image must not block the floor.
	var items: Array[Dictionary] = []
	for key in _saved:
		if _textures.has(key):
			var cell := Vector2i(_saved[key][0], _saved[key][1])
			items.append({"texture": _textures[key], "rect": _sprite_rect(key, cell),
				"footprint": _base_rect(key, cell)})
	return items

func _owned(key: String) -> bool:
	return key in ROOMS.get(_room, []) and int(GameState.furniture.get(key, 0)) > 0

func _cell(key: String) -> Vector2i:
	if key == _selected and active_drag():
		return _candidate
	return Vector2i(_draft[key][0], _draft[key][1])

func _base_rect(key: String, cell: Vector2i) -> Rect2:
	return Rect2(ORIGIN + Vector2(cell) * CELL, Vector2(FOOTPRINT[key]) * CELL)

func _sprite_rect(key: String, cell: Vector2i) -> Rect2:
	var base := _base_rect(key, cell)
	var side := float(WIDTH[key])
	return Rect2(Vector2(base.get_center().x - side * 0.5, base.end.y - side * 0.90), Vector2.ONE * side)

# Prefer an unobscured first preview near the visible center. Manual drags
# still allow objects to overlap in perspective when their feet don't collide.
func _placement_score(key: String, cell: Vector2i, center: Vector2) -> float:
	var box: Rect2 = _bounds[key]
	box.position += _sprite_rect(key, cell).position
	var score := _base_rect(key, cell).get_center().distance_squared_to(center)
	for other: String in _draft:
		if _bounds.has(other):
			var occupied: Rect2 = _bounds[other]
			occupied.position += _sprite_rect(other, _cell(other)).position
			score += box.intersection(occupied).get_area() * 4.0
	return score

# Narrow the back rows to stay inside the sloping walls. The cafe starts
# further forward so the counter and its working area remain unobstructed.
func _floor_cell(cell: Vector2i) -> bool:
	if cell.y < (4 if _room == "cafe" else 0) or cell.y >= ROWS:
		return false
	var margin := maxi(0, ceili((350.0 - cell.y * 34.0) / CELL.x))
	return cell.x >= margin and cell.x < COLS - margin

func _fits(key: String, cell: Vector2i) -> bool:
	var footprint := Rect2i(cell, FOOTPRINT[key])
	if not _floor_cell(cell) or not _floor_cell(footprint.end - Vector2i.ONE):
		return false
	if not _floor_cell(Vector2i(footprint.end.x - 1, cell.y)):
		return false
	for other: String in _draft:
		if other != key and footprint.intersects(Rect2i(_cell(other), FOOTPRINT[other])):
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
	for y in ROWS:
		for x in COLS:
			if _floor_cell(Vector2i(x, y)):
				var tile := Rect2(ORIGIN + Vector2(x, y) * CELL, CELL).grow(-2)
				draw_rect(tile, Color("fff3d52d"))
				draw_rect(tile, Color("fffbe2ab"), false, 2)
	var invalid := not _selected.is_empty() and not _fits(_selected, _cell(_selected))
	var tint := Color("df4c41") if invalid else Color("409e53")
	if not _selected.is_empty():
		var extent: Vector2i = FOOTPRINT[_selected]
		for y in extent.y:
			for x in extent.x:
				var cell := _cell(_selected) + Vector2i(x, y)
				var tile := Rect2(ORIGIN + Vector2(cell) * CELL, CELL).grow(-2)
				draw_rect(tile, Color(tint, 0.55))
				draw_rect(tile, tint, false, 4)
	for key: String in _draw_order():
		if _textures.has(key):
			var color := Color("ffb0a5ce") if key == _selected and invalid else Color.WHITE
			draw_texture_rect(_textures[key], _sprite_rect(key, _cell(key)), false, color)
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
		var rect := _sprite_rect(key, _cell(key))
		if rect.has_point(point) and _masks.has(key):
			var mask: BitMap = _masks[key]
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
