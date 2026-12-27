extends RefCounted

const SIZE := Vector2(680, 600)
const ENTRANCE := Vector2(88, 565)
const FOYER := Vector2(160, 515)
const CHECKOUT := Vector2(224, 262)
const CAT_OFFSET := Vector2(-92, 0)
# A seat expansion builds a new room. Each room's grid is otherwise static.
# Bound the cache because a waiting guest may depart from a moving queue.
const MAX_PATHS := 1024

var navigation := AStarGrid2D.new()
var _paths: Dictionary = {}
var capacity: int = 2
var rest_spots: Array[Vector2] = [Vector2(100, 292), Vector2(462, 222), Vector2(100, 418)]

func _init(seats: int = 2) -> void:
	capacity = maxi(seats, 2)
	if capacity <= 2:
		rest_spots[1] = Vector2(548, 512)
		rest_spots.append(Vector2(348, 510))
	# Each extra pair of tables extends the same two-column simulation grid.
	var rows := maxi(30, ceili((seat_position(capacity - 1).y + 46.0) / 20.0))
	navigation.region = Rect2i(0, 0, 34, rows)
	navigation.cell_size = Vector2(20, 20)
	navigation.offset = Vector2(10, 10)
	navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	navigation.update()
	for y in rows:
		for x in 34:
			var point := Vector2(x * 20 + 10, y * 20 + 10)
			var blocked := point.y < 216 or point.y > rows * 20 - 24 or point.x < 38 or point.x > 644
			for index in capacity:
				if table_rect(index).grow(12).has_point(point):
					blocked = true
			navigation.set_point_solid(Vector2i(x, y), blocked)

static func seat_position(index: int) -> Vector2:
	return Vector2(338 + (index % 2) * 218, 354 + int(index / 2) * 100)

static func table_rect(index: int) -> Rect2:
	return Rect2(seat_position(index) + Vector2(-60, -75), Vector2(120, 51))

static func queue_position(index: int) -> Vector2:
	return Vector2(168 + (index % 2) * 88, 538 - int(index / 2) * 120)

func path(from: Vector2, to: Vector2) -> Array[Vector2]:
	var key := Vector4(from.x, from.y, to.x, to.y)
	if _paths.has(key):
		# Customer.move consumes waypoints as the guest or cat walks.
		return _paths[key].duplicate()
	var start := _nearest_cell(from)
	var end := _nearest_cell(to)
	var output: Array[Vector2] = []
	for point in navigation.get_point_path(start, end):
		output.append(point)
	if not output.is_empty():
		output.append(to)
		if _paths.size() < MAX_PATHS:
			_paths[key] = output.duplicate()
	return output

func _nearest_cell(point: Vector2) -> Vector2i:
	var nearest := Vector2i(((point - navigation.offset) / navigation.cell_size).round())
	if navigation.region.has_point(nearest) and not navigation.is_point_solid(nearest):
		return nearest
	var best := Vector2i(2, 27)
	var best_distance := INF
	for y in range(11, navigation.region.size.y - 1):
		for x in range(2, 32):
			var cell := Vector2i(x, y)
			if navigation.is_point_solid(cell):
				continue
			var distance := point.distance_squared_to(Vector2(x * 20 + 10, y * 20 + 10))
			if distance < best_distance:
				best_distance = distance
				best = cell
	return best
