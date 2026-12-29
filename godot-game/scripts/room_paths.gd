extends RefCounted
## Walkable foot positions in the 2275.56 x 1280 room panoramas.
## Rebuild only when the room or saved furniture changes.

const Layout = preload("res://scripts/cafe_layout.gd")
const WIDTH := 2275.556
const STEP := 20.0
const ORIGIN := Vector2(140, 310)
const REGION := Rect2i(0, 0, 101, 40)
const ACTOR_SCALE := .84
# Keep the visitor's hand above the cat without covering its face.
const PAIR_OFFSET := 86.0

var _grid := AStarGrid2D.new()
var _floor_y := 320.0
var _obstacles: Array[AABB] = []
var _floor := PackedVector2Array()
var _cafe := false

func setup(room: String, footprints: Array[Rect2]) -> void:
	_cafe = room == "cafe"
	_floor_y = 360.0 if _cafe else 320.0
	_obstacles.clear()
	var areas: Array[Rect2] = footprints.duplicate()
	if _cafe:
		areas.append(Layout.COUNTER)
	var pad := Vector2(46, 13) * ACTOR_SCALE
	for area: Rect2 in areas:
		# Expand by half a scaled actor footprint. AABB provides a segment
		# test for shortcuts, even when a corner lies between grid points.
		var box := area.grow_individual(pad.x, pad.y, pad.x, pad.y).grow(0.1)
		_obstacles.append(AABB(Vector3(box.position.x, box.position.y, -1),
			Vector3(box.size.x, box.size.y, 2)))
	_grid.region = REGION
	_grid.cell_size = Vector2.ONE * STEP
	_grid.offset = ORIGIN
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	# A row of furniture against a wall can enclose an unreachable pocket.
	# Use the entrance's connected floor in the cafe, the largest in the house.
	var open := {}
	for y in REGION.size.y:
		for x in REGION.size.x:
			var cell := Vector2i(x, y)
			if _on_floor(_grid.get_point_position(cell)):
				open[cell] = true
	_grid.fill_solid_region(REGION)
	var largest: Array[Vector2i] = []
	for start: Vector2i in open.keys():
		if not open.erase(start):
			continue
		var group: Array[Vector2i] = [start]
		var index := 0
		while index < group.size():
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var next := group[index] + side
				if open.erase(next):
					group.append(next)
			index += 1
		if _cafe and group.has(_cell(Layout.MAT)):
			largest = group
			break
		if not _cafe and group.size() > largest.size():
			largest = group
	_floor.clear()
	for cell in largest:
		_grid.set_point_solid(cell, false)
		_floor.append(_grid.get_point_position(cell))

func _on_floor(point: Vector2) -> bool:
	var margin := maxf(140.0, 510.0 - (point.y - 320.0) * .78)
	if point.y < _floor_y or point.y > 1090.0 or point.x < margin or point.x > WIDTH - margin:
		return false
	for box in _obstacles:
		if box.has_point(Vector3(point.x, point.y, 0)):
			return false
	return true

func _straight(a: Vector2, b: Vector2) -> bool:
	for box in _obstacles:
		if box.intersects_segment(Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0)) != null:
			return false
	return true

func _cell(point: Vector2) -> Vector2i:
	return Vector2i(((point - ORIGIN) / STEP).round())

func _anchor(point: Vector2) -> Vector2:
	var cell := _cell(point)
	if REGION.has_point(cell) and not _grid.is_point_solid(cell):
		var snapped := _grid.get_point_position(cell)
		if _straight(point, snapped):
			return snapped
	# A valid position just past a corner may round onto the other side.
	# Prefer a reachable grid point; snap out of solid or enclosed space.
	var best := Vector2.ZERO
	var distance := INF
	var clear := _on_floor(point)
	var visible := Vector2.ZERO
	var visible_distance := STEP * STEP * 4
	for candidate in _floor:
		var d := point.distance_squared_to(candidate)
		if d < distance:
			best = candidate
			distance = d
		if clear and d < visible_distance and _straight(point, candidate):
			visible = candidate
			visible_distance = d
	return visible if visible != Vector2.ZERO else best

func clear_at(point: Vector2) -> bool:
	return _on_floor(point) and not _floor.is_empty() and _straight(point, _anchor(point))

func service_accessible() -> bool:
	# Guests cross the wall to the mat by animation. Only the mat and the
	# destinations beyond it belong to the indoor navigation grid.
	for point: Vector2 in [Layout.MAT, Layout.PAY_AT, Layout.PAY_RIGHT] + Layout.QUEUE:
		if not clear_at(point):
			return false
	return _straight(Layout.DOOR, Layout.MAT)

func cafe_pairs(count: int) -> Array[PackedVector2Array]:
	var booked: Array[Vector2] = []
	var pairs: Array[PackedVector2Array] = []
	for index in count:
		var preferred: Vector2 = Layout.SEATS[index % Layout.SEATS.size()]
		var pair := pair_near(preferred, -1 if index < 2 or index % 2 == 0 else 1, booked)
		if pair.is_empty():
			break
		booked.append_array(pair)
		pairs.append(pair)
	return pairs

func nearest(point: Vector2) -> Vector2:
	var anchor := _anchor(point)
	return point if _on_floor(point) and _straight(point, anchor) else anchor

func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array()
	if _floor.is_empty():
		return path
	var start := nearest(from)
	var goal := nearest(to)
	if start != from:
		path.append(start)
	if start == goal:
		return path
	if _straight(start, goal):
		path.append(goal)
		return path
	var steps := _grid.get_point_path(_cell(_anchor(start)), _cell(_anchor(goal)))
	if steps.is_empty():
		return path
	steps.append(goal)
	# Walk to the farthest visible waypoint instead of following a staircase.
	var cursor := 0
	while cursor < steps.size():
		var end := steps.size() - 1
		while end > cursor and not _straight(start, steps[end]):
			end -= 1
		start = steps[end]
		path.append(start)
		cursor = end + 1
	return path

func pair_near(preferred: Vector2, facing: float, taken: Array[Vector2]) -> PackedVector2Array:
	var offset := Vector2(-PAIR_OFFSET if facing < 0 else PAIR_OFFSET, 0)
	var best := PackedVector2Array()
	var distance := INF
	var candidates := PackedVector2Array([preferred])
	candidates.append_array(_floor)
	for guest in candidates:
		var d := guest.distance_squared_to(preferred)
		if d >= distance or not clear_at(guest):
			continue
		for cat: Vector2 in [guest + offset, guest - offset]:
			if _cafe and Layout.reserved(Rect2(guest, cat - guest).abs().grow(8)):
				continue
			if clear_at(cat) and _straight(guest, cat) and _separated(guest, cat, taken):
				best = PackedVector2Array([guest, cat])
				if d == 0:
					return best
				distance = d
				break
	return best

func _separated(guest: Vector2, cat: Vector2, taken: Array[Vector2]) -> bool:
	for point in taken:
		if absf(point.y - guest.y) < 80 and minf(absf(point.x - guest.x), absf(point.x - cat.x)) < 115:
			return false
	return true
