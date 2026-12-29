extends Control
## The panorama is a view of CafeService. Only that service can select a cat,
## book a seat, complete a visit, or award coins. This layer owns visual paths.
const Roster = preload("res://scripts/cat_roster.gd")
const Flat = preload("res://scripts/flat_ui.gd")
const Cat = preload("res://scripts/cat_sprite.gd")
const Lift = preload("res://scripts/cat_lift.gd")
const Guest = preload("res://scripts/guest_sprite.gd")
const Customer = preload("res://scripts/cafe_customer.gd")
const Paths = preload("res://scripts/room_paths.gd")
const Layout = preload("res://scripts/cafe_layout.gd")
const Perch = preload("res://scripts/perch.gd")
const WebArt := preload("res://scripts/web_art.gd")
const ICONS = preload("res://assets/ui/flat_hud/icons.png")
const IconMap = preload("res://assets/ui/flat_hud/regions.gd")
const CENTER := 1138.0
const HOME_SPOTS := [Vector2(1024, 712), Vector2(1218, 908), Vector2(972, 970),
	Vector2(1290, 505), Vector2(852, 566), Vector2(1441, 786)]
const REST := ["sit", "groom", "stretch", "look", "chase", "doze"]
const FORTUNE_POS := Vector2(1320, 254)
const FORTUNE_HITBOX := Rect2(-62, -52, 124, 150)

signal fortune_tapped(result: Dictionary)

var service
var _room := ""
var _nav := Paths.new()
var _items: Array[Dictionary] = []
var _visible_cats: Array[Dictionary] = []
var _guests := {}
var _pairs: Array[PackedVector2Array] = []
var _coins: Array[Dictionary] = []
var _door_open := 0.0
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _join_visit := false
var _motion_sheets: Dictionary[int, Texture2D] = {}
# Only keep compressed WebPs when switching rooms. A decoded texture is
# roughly 13 MB, so retaining both rooms' textures would penalize phones.
const RECENT_BYTES_LIMIT := 4 * 1024 * 1024
var _recent_motion: Dictionary[int, PackedByteArray] = {}
var _recent_bytes := 0
var _motion_requests := {}
var _motion_attempts := {}
var _motion_retry_at := {}
var _press_cat_id := -1
var _drag_cat_id := -1
var _drag_offset := Vector2.ZERO
var _drag_target := Vector2.ZERO
var _press_point := Vector2.ZERO
var _drag_point := Vector2.ZERO
var _hover_perch := {}
var _hold_time := 0.0
var _lift: Lift
var _lift_height := 0.0
var _lowering := false
const HOLD_SECONDS := 0.34
const DRAG_SPEED := 1320.0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.randomize()
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_cancel_cat_drag()
			_coins.clear()
			_door_open = 0.0
			_guests.clear()
			_join_visit = true)

func refresh(room: String, furniture: Array[Dictionary]) -> void:
	if _room != room or _items != furniture:
		_cancel_cat_drag()
		var changed := _room != room
		_room = room
		_items = furniture
		var obstacles: Array[Rect2] = []
		for item in _items:
			obstacles.append(item.footprint)
		_nav.setup(room, obstacles)
		_pairs.clear()
		_guests.clear()
		_coins.clear()
		_door_open = 0.0
		_join_visit = true
		if changed:
			_visible_cats.clear()
			_motion_attempts.clear()
			_motion_retry_at.clear()
		else:
			for cat in _visible_cats:
				# Only the saved layout owns landing points. A moved or
				# removed platform must never leave a cat floating in midair.
				if not cat.perch.is_empty():
					Perch.cancel(cat)
				cat.pos = _nav.nearest(cat.pos)
				_stop(cat)
				cat.partner = -1
	if room == "cafe" and _pairs.size() != service.seat_capacity():
		_pairs = _nav.cafe_pairs(service.seat_capacity())
	var previous := {}
	for actor in _visible_cats:
		previous[actor.id] = actor
	_visible_cats.clear()
	var greeting := previous.is_empty()
	for data in GameState.cats:
		if bool(data.at_cafe) != (room == "cafe") or data.get("treatment", false):
			continue
		var id := int(data.id)
		var cat: Dictionary = previous.get(id, {})
		if cat.is_empty():
			var index := _visible_cats.size()
			var spots := Layout.REST if room == "cafe" else HOME_SPOTS
			var start: Vector2 = spots[index] if index < spots.size() else Vector2(350 + 121 * index, 928)
			# Most cats are already settled when the player enters either room.
			var pose := "sit" if index % 4 == 2 else "doze"
			if greeting and not data.sick:
				pose = "standing"
				greeting = false
			cat = _new_actor(id, _vacant(start), pose)
			cat.rest_pool = []
			cat.resting = pose
			cat.pose_left = _rng.randf_range(4.0, 6.0) if pose == "standing" else _rng.randf_range(7.0, 22.0)
			cat.pause = 19.0 + fmod(index * 13.0, 38.0) + _rng.randf_range(0.0, 6.0)
			cat.turn = id * 2
			cat.partner = -1
			cat.perch = {}
			cat.perch_after = _time
			cat.last_perch = ""
			# A single early chance to explore furniture. Without a free
			# platform, stay here instead of immediately crossing the room.
			if index == 0 and not _items.is_empty():
				cat.pause = _rng.randf_range(7.0, 10.0) if room == "cafe" else _rng.randf_range(3.0, 6.0)
				cat.explore = true
		cat.coat = int(Roster.coat_for(data))
		cat.rare = Roster.variant_for(data)
		cat.eyes = Roster.eye_layer_for(data)
		cat.unwell = bool(data.sick)
		_visible_cats.append(cat)
	_sync_motion()
	if _press_cat_id >= 0 or _drag_cat_id >= 0:
		var selected := _actor(maxi(_press_cat_id, _drag_cat_id))
		if selected.is_empty() or selected.unwell or selected.waiting:
			_cancel_cat_drag()
	queue_redraw()

func cat_at(point: Vector2) -> Dictionary:
	var best := {}
	var distance := INF
	for cat in _visible_cats:
		if cat.waiting or cat.unwell or not cat.route.is_empty() or not cat.perch.is_empty():
			continue
		# Positions are at the feet. Include the visible head, but not the
		# patch of empty floor in front of a sleeping cat.
		var scale_at := _zoom_at(cat.pos)
		var height := (60.0 if cat.action == "doze" else 118.0) * scale_at
		var delta: Vector2 = point - cat.pos + Vector2.DOWN * height * .45
		var d := (delta / Vector2(84 * scale_at, height * .73)).length_squared()
		if d <= 1.0 and d < distance:
			distance = d
			best = cat
	return best

func press_cat(point: Vector2) -> bool:
	if not is_visible_in_tree() or _press_cat_id >= 0 or is_cat_dragging():
		return false
	if _lowering:
		_cancel_cat_drag()
	var cat := cat_at(point)
	if cat.is_empty():
		return false
	_press_cat_id = int(cat.id)
	_drag_offset = point - cat.pos
	_press_point = point
	_drag_point = point
	_drag_target = cat.pos
	_hold_time = 0.0
	return true

func press_fortune(point: Vector2) -> bool:
	if _room != "cafe" or not is_visible_in_tree():
		return false
	if not FORTUNE_HITBOX.has_point(point - FORTUNE_POS):
		return false
	fortune_tapped.emit(GameState.tap_cafe_for_coins())
	queue_redraw()
	return true

func hold_cat(delta: float) -> void:
	if _press_cat_id < 0 or _drag_cat_id >= 0:
		return
	_hold_time += delta
	if _hold_time < HOLD_SECONDS:
		return
	var cat := _actor(_press_cat_id)
	if cat.is_empty() or cat.waiting or cat.unwell or not cat.route.is_empty() or not cat.perch.is_empty():
		_cancel_cat_drag()
		return
	_drag_cat_id = _press_cat_id
	_press_cat_id = -1
	_stop(cat)
	cat.perch = {}
	cat.partner = -1
	cat.action = "grab"
	cat.phase = 0.0
	cat.pause = 0.0
	_lift = Lift.new(_motion_sheets[cat.coat], cat.coat, cat.rare)
	queue_redraw()

func _update_drop(cat: Dictionary) -> void:
	# Test the pointer before navigation pushes it out of a solid footprint.
	# The floor target remains available if the perch is taken or we cancel.
	_hover_perch = {}
	# Holding still should not pick a table behind the cat's head.
	if _drag_point.distance_squared_to(_press_point) > 4.0 * 4.0 and _can_perch(cat):
		var item := Perch.under_pointer(_drag_point, _items)
		if not item.is_empty():
			_hover_perch = Perch.choose(cat, [item], _nav, _visible_cats, _guests)
	cat.goal = _hover_perch.get("top", _drag_target)

func drag_cat(point: Vector2) -> bool:
	# Remember motion during the press without advancing the hold timer.
	_drag_point = point
	if _press_cat_id >= 0:
		_drag_target = _nav.nearest(point - _drag_offset)
		return false
	if not is_cat_dragging():
		return false
	var cat := _actor(_drag_cat_id)
	if cat.is_empty():
		_cancel_cat_drag()
		return false
	# Keep the pointer as a destination. The actor advances toward it in
	# advance(), giving the player a visible hand-held follow instead of a
	# teleport on every touch/mouse event.
	_drag_target = _nav.nearest(point - _drag_offset)
	_update_drop(cat)
	queue_redraw()
	return true

func release_cat(point: Vector2 = Vector2.ZERO) -> bool:
	if not is_cat_dragging():
		if is_cat_pressing():
			_cancel_cat_drag()
		return false
	if not drag_cat(point):
		return false
	if not _hover_perch.is_empty():
		# Reserve this exact instance through the descent, not while hovering.
		_reserve_perch(_actor(_drag_cat_id), _hover_perch)
		_hover_perch = {}
	_lowering = true
	return true

func cancel_cat_press() -> void:
	_cancel_cat_drag()

func is_cat_dragging() -> bool:
	return _drag_cat_id >= 0 and not _lowering

func is_cat_pressing() -> bool:
	return _press_cat_id >= 0

func _actor(id: int) -> Dictionary:
	for cat in _visible_cats:
		if int(cat.id) == id:
			return cat
	return {}

func _cancel_cat_drag() -> void:
	if _drag_cat_id >= 0:
		var cat := _actor(_drag_cat_id)
		if not cat.is_empty():
			cat.perch = {}
			cat.pos = _drag_target if _lowering else _nav.nearest(cat.pos)
			_stop(cat)
			cat.action = "standing"
			cat.phase = 0.0
			cat.resting = "standing"
			cat.pose_left = _rng.randf_range(2.0, 3.5)
			cat.pause = _rng.randf_range(28.0, 52.0)
	_clear_drag()

func _clear_drag() -> void:
	_hover_perch = {}
	_press_cat_id = -1
	_drag_cat_id = -1
	_lowering = false
	_lift = null
	_lift_height = 0.0
	_hold_time = 0.0
	_drag_offset = Vector2.ZERO
	_drag_target = Vector2.ZERO
	_drag_point = Vector2.ZERO
	_press_point = Vector2.ZERO
	queue_redraw()

func _advance_drag(cat: Dictionary, dt: float) -> void:
	if not _lowering:
		# A guest may call the cat or another cat may claim the furniture
		# without any new pointer event.
		_update_drop(cat)
	cat.pos = cat.pos.move_toward(cat.goal, DRAG_SPEED * dt)
	cat.phase = fposmod(cat.phase + dt, 1.0)
	if not _lowering:
		_lift_height = move_toward(_lift_height, 1.0, dt / Lift.RISE_TIME)
		return
	if cat.pos != cat.goal:
		return
	_lift_height = move_toward(_lift_height, 0.0, dt / Lift.DROP_TIME)
	if _lift_height == 0.0:
		if cat.perch.is_empty():
			_cancel_cat_drag()
		else:
			Perch.land(cat)
			_clear_drag()

# Actors with the same breed and quality share a single texture. Keep only
# visible pages in memory, including when a cat is sold or transferred.
func _sync_motion() -> void:
	var needed := {}
	for cat in _visible_cats:
		needed[cat.coat] = true
	for page in _motion_sheets.keys():
		if not needed.has(page):
			_motion_sheets.erase(page)
	for page in _motion_attempts.keys():
		if not needed.has(page):
			_motion_attempts.erase(page)
			_motion_retry_at.erase(page)
	for page in _motion_requests.keys():
		if not needed.has(page):
			var request: HTTPRequest = _motion_requests[page]
			request.cancel_request()
			request.queue_free()
			_motion_requests.erase(page)
	for page in needed:
		if _motion_sheets.has(page):
			continue
		if Cat.motion_files == null:
			_motion_sheets[page] = Cat.local_sheet(page)
		elif _recent_motion.has(page):
			var data := _recent_motion[page]
			_recent_motion.erase(page)
			_recent_bytes -= data.size()
			if not _accept_motion(page, HTTPRequest.RESULT_SUCCESS, 200, data):
				_request_motion(page)
		else:
			_request_motion(page)
	for cat in _visible_cats:
		cat.waiting = not _motion_sheets.has(cat.coat)
		# Reuse the sharp roster portrait until the heavier room page arrives.
		cat.preview = Roster.portrait_id(cat.coat, cat.rare, cat.eyes, true) if cat.waiting else null

# refresh() runs once per second as well as on roster changes. Retry only
# sheets still needed in this room, with at most three attempts per visit.
func _request_motion(page: int) -> void:
	var attempts := int(_motion_attempts.get(page, 0))
	if _motion_requests.has(page) or attempts >= 3 or _time < _motion_retry_at.get(page, 0.0):
		return
	var url = Cat.motion_files["m%d" % page]
	if not url is String or url.is_empty():
		return
	_motion_attempts[page] = attempts + 1
	var request := HTTPRequest.new()
	request.timeout = 40.0
	request.body_size_limit = 2 * 1024 * 1024
	add_child(request)
	_motion_requests[page] = request
	request.request_completed.connect(_on_motion.bind(page, request))
	if request.request(url) != OK:
		_on_motion(-1, 0, [], PackedByteArray(), page, request)

func _on_motion(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray,
		page: int, request: HTTPRequest) -> void:
	if _motion_requests.get(page) != request:
		return
	request.queue_free()
	_motion_requests.erase(page)
	if _accept_motion(page, result, code, bytes):
		for cat in _visible_cats:
			if cat.coat == page:
				cat.waiting = false
				cat.preview = null
		queue_redraw()
	else:
		_motion_retry_at[page] = _time + (2.0 if _motion_attempts.get(page, 0) <= 1 else 8.0)

func _accept_motion(page: int, result: int, code: int, bytes: PackedByteArray) -> bool:
	var image := WebArt.decode(result, code, bytes, [Cat.PAGE_SIZE])
	if not image:
		return false
	_motion_sheets[page] = ImageTexture.create_from_image(image)
	# The exported WebP is already validated, lossless and alpha-corrected.
	if bytes.size() > RECENT_BYTES_LIMIT:
		return true
	if _recent_motion.has(page):
		_recent_bytes -= _recent_motion[page].size()
		_recent_motion.erase(page)
	while _recent_bytes + bytes.size() > RECENT_BYTES_LIMIT:
		var oldest: int = _recent_motion.keys()[0]
		_recent_bytes -= _recent_motion[oldest].size()
		_recent_motion.erase(oldest)
	_recent_motion[page] = bytes
	_recent_bytes += bytes.size()
	return true

func _new_actor(id: int, point: Vector2, action: String) -> Dictionary:
	return {"id": id, "pos": point, "goal": point, "route": PackedVector2Array(),
		"action": action, "phase": id * .71, "facing": 1.0, "mode": "", "pause": 0.0}

func _vacant(preferred: Vector2) -> Vector2:
	var result := _nav.nearest(preferred)
	for tries in 16:
		var occupied := _room == "cafe" and Layout.reserved(Rect2(result - Vector2(15, 15), Vector2(30, 30)))
		for other in _visible_cats:
			if _near(other.goal, result) or _near(other.pos, result):
				occupied = true
				break
		if not occupied:
			for guest in _guests.values():
				if _near(guest.goal, result) or _near(guest.pos, result):
					occupied = true
					break
		if not occupied:
			break
		result = _nav.nearest(preferred + Vector2(_rng.randf_range(-335,335),_rng.randf_range(-196,196)))
	return result

func _near(a: Vector2, b: Vector2) -> bool:
	return absf(a.x - b.x) < 145 and absf(a.y - b.y) < 105

func _stop(actor: Dictionary) -> void:
	actor.route = PackedVector2Array()
	actor.goal = actor.pos
	actor.mode = ""

func _target(actor: Dictionary, point: Vector2, mode: String) -> void:
	if actor.mode == mode:
		return
	actor.mode = mode
	actor.route = _nav.route(actor.pos, point)
	actor.goal = actor.pos if actor.route.is_empty() else actor.route[-1]

func _pose(actor: Dictionary, action: String, dt: float) -> void:
	if actor.action != action:
		actor.action = action
		actor.phase = 0.0
	actor.phase += dt

func _zoom_at(pos: Vector2) -> float:
	return Paths.ACTOR_SCALE * clampf(.86 + (pos.y - 430) * .00026, .85, 1.03)

func _move(actor: Dictionary, dt: float, speed: float) -> bool:
	var path: PackedVector2Array = actor.route
	if path.is_empty():
		return false
	var feline := actor.has("coat")
	if feline:
		dt = Cat.prepare_walk(actor, dt, path[0].x - actor.pos.x)
		if dt <= 0.0:
			return true
	var distance := speed * dt
	while not path.is_empty() and distance > 0:
		var pos: Vector2 = actor.pos
		var target := path[0]
		if absf(target.x - pos.x) > 1.0:
			actor.facing = signf(target.x - pos.x)
		actor.pos = pos.move_toward(target, distance)
		distance -= pos.distance_to(target)
		if actor.pos == target:
			path.remove_at(0)
		else:
			break
	actor.route = path
	var travelled := speed * dt - maxf(0, distance)
	if feline:
		Cat.step(actor, travelled, _zoom_at(actor.pos))
	else:
		_pose(actor, "walk", travelled / 149.0)
	return true

# Shuffle brief in-place activities independently for each cat. Drawing
# doze again lets a cat sleep through one opportunity to stir.
func _next_rest(cat: Dictionary) -> String:
	if cat.rest_pool.is_empty():
		cat.rest_pool = REST.duplicate()
	var choices: Array = cat.rest_pool.duplicate()
	if choices.size() > 1:
		choices.erase(cat.resting)
	for other in _visible_cats:
		if choices.size() > 1 and other.id != cat.id and other.route.is_empty():
			choices.erase(other.resting)
	var action: String = choices[_rng.randi_range(0, choices.size()-1)]
	cat.rest_pool.erase(action)
	return action

# Posture and position have separate clocks. Looking up or washing paws
# is a brief interruption of a nap, not the start of a new walk.
func _settle(cat: Dictionary, after_visit := false) -> void:
	# Count idle time across visits. Otherwise a solo host with steady
	# customers can never spend enough consecutive seconds to find a mat.
	if after_visit and cat.pause > 0.0:
		cat.pause = maxf(cat.pause, _rng.randf_range(3.0, 5.0))
	else:
		cat.pause = _rng.randf_range(33.0, 68.0)
	# Pause on all fours after walking or landing. A cat being petted is
	# already seated and should not get up just because a guest leaves.
	cat.resting = "standing" if cat.action == "walk" else "sit"
	cat.pose_left = _rng.randf_range(.6, 1.2) if after_visit and cat.resting == "sit" else _rng.randf_range(2.0, 3.5)

func _rest_in_place(cat: Dictionary, dt: float) -> void:
	cat.pose_left -= dt
	if cat.pose_left <= 0.0:
		if cat.resting == "standing":
			cat.resting = "sit"
		elif cat.resting == "doze" and cat.pause > 5.0:
			cat.resting = _next_rest(cat)
		else:
			cat.resting = "doze"
		cat.pose_left = _rng.randf_range(14.0, 27.0) if cat.resting == "doze" else _rng.randf_range(2.0, 3.8)
	Cat.rest(cat, cat.resting, dt)

func _busy_floor() -> bool:
	var moving := 0
	for other in _visible_cats:
		if not other.route.is_empty() or other.perch.get("stage", "") in ["up", "turn", "down"]:
			moving += 1
	return moving >= (2 if _visible_cats.size() >= 6 else 1)

func _can_perch(cat: Dictionary) -> bool:
	if cat.unwell or cat.partner >= 0 or not cat.perch.is_empty() or not cat.route.is_empty():
		return false
	return _room != "cafe" or service.cat_actors.get(cat.id, {}).get("customer_id", -1) < 0

func _reserve_perch(cat: Dictionary, choice: Dictionary) -> void:
	var stay: Vector2 = Perch.STAYS[choice.kind]
	choice.stay = _rng.randf_range(stay.x, stay.y)
	cat.perch = choice

func _try_perch(cat: Dictionary) -> bool:
	if not _can_perch(cat):
		return false
	var choice := Perch.choose(cat, _items, _nav, _visible_cats, _guests)
	if choice.is_empty():
		return false
	_reserve_perch(cat, choice)
	_target(cat, choice.launch, "perch:" + str(choice.key))
	return true

func _pace(cat: Dictionary) -> float:
	# Match the eight drawn poses to a relaxed 12–14 fps walk at every depth.
	return (12.0 + int(cat.id) % 3) * Cat.STRIDE / Cat.WALK_FRAMES * _zoom_at(cat.pos)

func _use_furniture(cat: Dictionary, dt: float) -> bool:
	var p: Dictionary = cat.perch
	var called: bool = _room == "cafe" and service.cat_actors.get(cat.id, {}).get("customer_id", -1) >= 0
	if p.stage == "approach":
		if called or cat.unwell:
			_stop(cat)
			cat.perch = {}
			return false
		if _move(cat, dt, _pace(cat)):
			return true
		if cat.pos.distance_to(p.launch) > 1.0:
			_stop(cat)
			cat.perch = {}
			cat.perch_after = _time + 4.0
			return false
		Perch.ascend(cat)
	if Perch.advance(cat, dt, called or cat.unwell):
		return true
	cat.last_perch = p.key
	cat.perch = {}
	cat.perch_after = _time + _rng.randf_range(46.0, 75.0)
	_stop(cat)
	_settle(cat)
	return false

func _wander(cat: Dictionary, dt: float) -> void:
	if cat.unwell:
		if not cat.route.is_empty():
			_stop(cat)
		Cat.rest(cat, "doze", dt)
		return
	if _move(cat, dt, _pace(cat)):
		if cat.route.is_empty():
			cat.turn += 1
			_settle(cat)
		return
	cat.pause -= dt
	if cat.pause <= 0.0 and _busy_floor():
		cat.pause = _rng.randf_range(4.0, 9.0)
	if cat.pause > 0.0:
		_rest_in_place(cat, dt)
		return
	var exploring := cat.erase("explore")
	if _time >= cat.perch_after and _try_perch(cat):
		return
	if exploring:
		cat.pause = _rng.randf_range(18.0, 28.0)
		_rest_in_place(cat, dt)
		return
	# Small groups gravitate toward the middle of the initial viewport.
	# A full room spreads out to use the whole floor.
	var spread := 177.0 + maxi(0, _visible_cats.size() - 2) * 50
	var target: Vector2 = cat.pos
	for attempt in 7:
		var y := _rng.randf_range(565, 992) if _room == "cafe" else _rng.randf_range(398, 992)
		target = _vacant(Vector2(CENTER + _rng.randf_range(-spread, spread), y))
		if cat.pos.distance_to(target) > 145:
			break
	_target(cat, target, "roam%d" % cat.turn)
	if cat.route.is_empty():
		cat.turn += 1
		_settle(cat)

func _leave(guest: Dictionary, dt: float) -> void:
	if guest.mode != "exit":
		# Only the short crossing through the frame is outside the indoor grid.
		# A cancelled visit may turn back while it is still on the threshold.
		if guest.mode == "entrance":
			_stop(guest)
		else:
			_target(guest, Layout.MAT, "exit")
		guest.route.append(Layout.DOOR)
		guest.route.append(Layout.OUTSIDE)
		guest.goal = Layout.OUTSIDE
		guest.mode = "exit"
	_move(guest, dt, 242.0)

func _checkout_speed(guest: Dictionary, customer: Dictionary) -> float:
	# Service owns the bill and its timing. Allow for a longer walk in a
	# decorated panorama without delaying the order or changing offline sales.
	var distance := 0.0
	var last: Vector2 = guest.pos
	for point: Vector2 in guest.route:
		distance += last.distance_to(point)
		last = point
	var remaining := 0.0
	last = customer.position
	if customer.state == "checkout":
		for point: Vector2 in customer.path:
			remaining += last.distance_to(point)
			last = point
	return maxf(240.0, distance / maxf(.5, remaining / Customer.WALK_SPEED))

func _visible_visits() -> Dictionary:
	# The service can settle multiple bills on the same tick. Finish the
	# short payment gesture in the room before starting each exit. Never
	# replay receipts for guests already leaving when we re-enter the cafe.
	var visits := {}
	for customer in service.customers:
		visits[customer.id] = customer
		if customer.state == "leaving" and customer.get("paid", false):
			var guest: Dictionary = _guests.get(customer.id, {})
			if not guest.is_empty() and guest.mode != "exit":
				guest.bill = customer
	for guest in _guests.values():
		if not guest.has("bill"):
			continue
		visits[guest.id] = guest.bill
		if guest.action == "pay" and guest.phase >= .35:
			_coins.append({"start": _time, "pos": Layout.REGISTER, "amount": guest.bill.spend})
			guest.erase("bill")
	return visits

func _sync_guests(dt: float) -> void:
	var visits := _visible_visits()
	var wait := 0
	var till_wait := 0
	var free_tills := Layout.TILL_PLACES.duplicate()
	for id in visits:
		var previous: Dictionary = _guests.get(id, {})
		if previous.has("till") and (visits[id].state in ["checkout", "paying"] or previous.has("bill")):
			free_tills.erase(previous.till)
	for id in visits:
		var customer: Dictionary = visits[id]
		var guest: Dictionary = _guests.get(id, {})
		var state: String = "paying" if guest.has("bill") else customer.state
		var created := guest.is_empty()
		if created:
			guest = _new_actor(id, Layout.MAT, "idle")
			guest.kind = customer.type
			guest.regular = str(customer.get("regular_name", ""))
			if state == "entering":
				guest.pos = Layout.OUTSIDE
				guest.mode = "entrance"
				guest.route = PackedVector2Array([Layout.DOOR, Layout.MAT])
			elif state == "leaving" and customer.get("paid", false):
				guest.pos = Layout.PAY_AT
			_guests[id] = guest
		guest.state = state
		guest.cat_id = int(customer.cat_id)
		if state == "leaving":
			_leave(guest, dt)
			continue
		if guest.mode == "entrance" and _move(guest, dt, 192.0):
			continue
		var target := Layout.MAT
		var action := "idle"
		var speed := 196.0
		var mode := state
		if int(customer.seat) >= 0:
			var pair := _pairs[int(customer.seat)]
			target = pair[0]
			guest.cat_spot = pair[1]
			mode = "seat%d" % customer.seat
			if state == "consuming":
				action = "drink"
			if state == "watching" or state == "interacting":
				speed = 260
		elif state == "waiting":
			target = Layout.QUEUE[mini(wait, Layout.QUEUE.size() - 1)]
			mode = "queue%d" % wait
			wait += 1
		elif state in ["checkout", "paying"]:
			# Two customers may finish together. Approach the same register
			# from either side without switching places when one leaves.
			if not guest.has("till") and not free_tills.is_empty():
				guest.till = free_tills.pop_front()
			if guest.has("till"):
				target = guest.till
				mode = "counter"
				action = "pay" if state == "paying" else "idle"
			else:
				target = Layout.checkout_wait(till_wait)
				mode = "till_wait%d" % till_wait
				till_wait += 1
				speed = 240.0
		var new_route: bool = guest.mode != mode
		_target(guest, target, mode)
		if created and _join_visit and state != "entering":
			guest.pos = guest.goal
			guest.route = PackedVector2Array()
		if mode == "counter" and not guest.route.is_empty():
			if new_route:
				guest.counter_speed = _checkout_speed(guest, customer)
			speed = guest.counter_speed
		if not _move(guest, dt, speed):
			if int(customer.seat) >= 0:
				guest.facing = signf(guest.cat_spot.x - guest.pos.x)
			elif state in ["checkout", "paying"]:
				guest.facing = signf(Layout.REGISTER.x - guest.pos.x)
			# A petting pose continues across frames until the pair separates.
			if state != "interacting" or guest.action != "pet":
				_pose(guest, action, dt)
	var opening := false
	for key in _guests.keys():
		var guest: Dictionary = _guests[key]
		if not visits.has(key):
			# Finish the last few visual steps even if the shorter simulation
			# route has ended. This actor can never take a seat or pay again.
			if guest.mode != "exit" or guest.route.is_empty():
				_guests.erase(key)
				continue
			_leave(guest, dt)
		if guest.mode in ["entrance", "exit"] and not guest.route.is_empty() and guest.pos.distance_to(Layout.DOOR) < 109.0:
			opening = true
	_door_open = move_toward(_door_open, 1.0 if opening else 0.0, dt * 4.0)

func _visit(cat: Dictionary, dt: float) -> bool:
	var actor: Dictionary = service.cat_actors.get(cat.id, {})
	var guest: Dictionary = _guests.get(actor.get("customer_id", -1), {})
	if guest.is_empty() or guest.cat_id != cat.id or guest.state not in ["watching", "interacting"]:
		return false
	if cat.partner != guest.id or _join_visit:
		cat.partner = guest.id
		_target(cat, guest.cat_spot, "visit%d" % guest.id)
		# A previous host may still be napping at this seat. Only the
		# displaced cat needs to move, and only when another host arrives.
		for other in _visible_cats:
			if other.id in [cat.id, _drag_cat_id, _press_cat_id] or other.partner >= 0 or other.unwell or not other.perch.is_empty():
				continue
			if other.goal.distance_squared_to(cat.goal) < 100 * 100:
				other.turn += 1
				_target(other, _vacant(other.pos), "roam%d" % other.turn)
		if _join_visit and guest.state == "interacting":
			cat.pos = cat.goal
			cat.route = PackedVector2Array()
			# The guest and cat are already together on returning to the cafe.
			_pose(cat, "pet", 0.0)
	var speed := 159.0 if guest.state == "watching" else 227.0
	if not _move(cat, dt, speed):
		var together: bool = guest.state == "interacting" and guest.route.is_empty() and cat.pos.distance_to(guest.pos) < 108
		Cat.rest(cat, "pet" if together else "standing", dt, signf(guest.goal.x - cat.pos.x))
		if cat.action == "pet":
			guest.facing = -cat.facing
			_pose(guest, "pet", dt)
	return true

func _process(delta: float) -> void:
	if is_visible_in_tree():
		advance(minf(delta, .15))

func advance(dt: float) -> void:
	_time += dt
	hold_cat(dt)
	if _room == "cafe":
		_sync_guests(dt)
	for cat in _visible_cats:
		if int(cat.id) == _press_cat_id:
			continue
		if int(cat.id) == _drag_cat_id:
			_advance_drag(cat, dt)
			continue
		if cat.waiting:
			continue
		if not cat.perch.is_empty() and _use_furniture(cat, dt):
			continue
		if _room == "cafe" and _visit(cat, dt):
			continue
		if cat.partner >= 0:
			_stop(cat)
			cat.partner = -1
			_settle(cat, true)
		_wander(cat, dt)
	_join_visit = false
	while not _coins.is_empty() and _time - float(_coins.front().start) > 1.65:
		_coins.pop_front()
	queue_redraw()

func _draw() -> void:
	if _room == "cafe":
		Layout.draw_door(self, _door_open)
		_draw_fortune_cat()
		var amount := "0" if _coins.is_empty() else str(_coins[-1].amount)
		draw_string(Flat.font(), Layout.DISPLAY + Vector2(-23, 6), amount,
			HORIZONTAL_ALIGNMENT_CENTER, 46, 18, Color("d8ffad"))
	var queue: Array[Dictionary] = []
	for item in _items:
		queue.append({"depth": item.footprint.end.y, "object": item})
	for guest in _guests.values():
		if guest.mode == "exit" and guest.route.is_empty():
			continue
		queue.append({"depth": guest.pos.y + 1.0, "object": guest})
	for cat in _visible_cats:
		if int(cat.id) == _drag_cat_id:
			# Only the shadow stays on the floor. Draw the hand and all
			# suspended parts together above guests and furniture.
			_shadow(cat.pos, (53 - 12 * _lift_height) * _zoom_at(cat.pos), 1.0 - .4 * _lift_height)
			continue
		# Height above the floor must not put the cat behind its support.
		var depth: float = cat.pos.y
		if not cat.perch.is_empty() and cat.perch.stage != "approach":
			depth = maxf(cat.perch.depth, cat.pos.y)
		queue.append({"depth": depth, "object": cat})
	queue.sort_custom(func(a,b): return a.depth < b.depth)
	for entry in queue:
		var obj: Dictionary = entry.object
		if obj.has("texture"):
			if obj.key == _hover_perch.get("key", ""):
				_highlight_furniture(obj)
			draw_texture_rect(obj.texture, obj.rect, false)
			continue
		var pos: Vector2 = obj.pos
		var zoom := _zoom_at(pos)
		var feline := obj.has("coat")
		var opacity := 1.0
		if not feline and (obj.mode == "entrance" or (obj.mode == "exit" and obj.route.size() == 1)):
			# Fade the guest and their shadow together on the outdoor side of the sill.
			opacity = smoothstep(0.0, Layout.OUTSIDE.distance_to(Layout.DOOR), Layout.OUTSIDE.distance_to(pos))
		var elevated: bool = feline and not obj.perch.is_empty() and obj.perch.stage != "approach"
		if elevated:
			zoom = _zoom_at(obj.perch.launch)
			var lift: float = obj.perch.lift
			if lift < 1.0:
				_shadow(pos + Vector2.DOWN * lift * 10.0, (48.0 - 22.0 * lift) * zoom, 1.0 - lift)
		else:
			_shadow(pos, (53 if feline else 42) * zoom, opacity)
		if feline:
			if obj.waiting:
				Cat.paint_preview(self, pos, obj.preview, obj.facing, zoom)
				continue
			Cat.paint(self, pos, _motion_sheets[obj.coat], obj.coat, obj.action, obj.facing, obj.phase, zoom, obj.rare, obj.eyes)
			if obj.action == "pet":
				var t := fposmod(obj.phase, 1.16) / 1.16
				var center := pos + Vector2(-obj.facing * 18, -146 * zoom - 32 * t)
				var r := 15 * sin(PI * t)
				draw_texture_rect_region(ICONS, Rect2(center - Vector2.ONE * r, Vector2.ONE * r * 2),
					IconMap.region("love"))
		else:
			Guest.paint(self, pos, obj.kind, obj.action, obj.facing, obj.phase, zoom, opacity)
	for guest in _guests.values():
		if not guest.regular.is_empty() and guest.state in ["seating", "watching", "interacting", "consuming"]:
			var anchor: Vector2 = guest.pos - Vector2(64, 240 * _zoom_at(guest.pos))
			draw_style_box(_regular_badge, Rect2(anchor, Vector2(128, 38)))
			draw_string(Flat.font(), anchor + Vector2(0, 27), "常客 " + guest.regular,
				HORIZONTAL_ALIGNMENT_CENTER, 128, 22, Color("7b4636"))
	for i in _coins.size():
		var reward := _coins[i]
		var age: float = _time - reward.start
		var tint := Color(1, 1, 1, clampf((1.65 - age) * 2, 0, 1))
		var origin: Vector2 = reward.pos - Vector2(55, 32 + age * 37 + (_coins.size() - i - 1) * 42)
		draw_texture_rect_region(ICONS, Rect2(origin, Vector2(44,44)), IconMap.region("coin"), tint)
		var value := "+%d" % reward.amount
		var baseline := origin + Vector2(44, 33)
		draw_string_outline(ThemeDB.fallback_font, baseline, value, HORIZONTAL_ALIGNMENT_LEFT, -1, 29, 7, Color("6a341b") * tint)
		draw_string(ThemeDB.fallback_font, baseline, value, HORIZONTAL_ALIGNMENT_LEFT, -1, 29, Color("ffef9e") * tint)
	if _drag_cat_id >= 0:
		var held := _actor(_drag_cat_id)
		if not held.is_empty():
			_lift.paint(self, held, _motion_sheets[held.coat], _zoom_at(held.pos), smoothstep(0, 1, _lift_height))

var _regular_badge := Flat.box("fff7e9f0", 19, "f6c5a3", 2)

func _highlight_furniture(item: Dictionary) -> void:
	draw_set_transform(item.rect.position)
	var glow := 13.0 + 4.0 * sin(_time * 5.0)
	for edge: PackedVector2Array in item.surface.edges:
		draw_polyline(edge, Color("60efb371"), glow, true)
		draw_polyline(edge, Color("20936f"), 6.0, true)
		draw_colored_polygon(edge, Color("efffd1"))
	draw_set_transform(Vector2.ZERO)

func _draw_fortune_cat() -> void:
	var p := FORTUNE_POS
	draw_set_transform(p + Vector2(0, 92), 0.0, Vector2(1.0, 0.24))
	draw_circle(Vector2.ZERO, 48, Color("54261320"))
	draw_set_transform(Vector2.ZERO)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-47, 65), p + Vector2(47, 65), p + Vector2(38, 92), p + Vector2(-38, 92)]), Color("d85e55"))
	draw_circle(p + Vector2(0, 62), 34, Color("f4be3d"))
	draw_circle(p + Vector2(0, 18), 43, Color("fff0c9"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-35, -12), p + Vector2(-30, -53), p + Vector2(-4, -26)]), Color("fff0c9"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(35, -12), p + Vector2(30, -53), p + Vector2(4, -26)]), Color("fff0c9"))
	draw_circle(p + Vector2(-14, 8), 5, Color("493329"))
	draw_circle(p + Vector2(14, 8), 5, Color("493329"))
	draw_circle(p + Vector2(0, 22), 5, Color("d88376"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-22, 44), p + Vector2(22, 44), p + Vector2(16, 68), p + Vector2(-16, 68)]), Color("d85e55"))
	draw_line(p + Vector2(-42, 15), p + Vector2(-61, -17), Color("fff0c9"), 13, true)
	draw_circle(p + Vector2(-61, -17), 15, Color("fff0c9"))
	draw_string(Flat.font(), p + Vector2(-8, 69), "福", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("a86925"))
	if int(GameState.tap_income_intro_count) < 3:
		var tip := p + Vector2(96, -75)
		draw_line(tip, p + Vector2(72, -18), Color("e45d55"), 8, true)
		draw_colored_polygon(PackedVector2Array([p + Vector2(72, -18), p + Vector2(55, -31), p + Vector2(59, -5)]), Color("e45d55"))

func _shadow(pos: Vector2, radius: float, opacity := 1.0) -> void:
	draw_set_transform(pos - Vector2(0, 5), 0.0, Vector2(1,.23))
	var color := Color("54261315")
	color.a *= opacity
	for i in 4:
		draw_circle(Vector2.ZERO, radius - i * 5, color, true, -1, true)
	draw_set_transform(Vector2.ZERO)
