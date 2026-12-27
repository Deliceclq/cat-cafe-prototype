extends RefCounted
## Exercise actual saved placements against the panorama's floor and actors.
## Called last by the isolated HUD acceptance scene, with both clocks paused.

const DT := 1.0 / 30.0
const POSES := {"coffee_table": "groom", "cat_tree": "look", "window": "look", "bed": "doze"}

static func run(main, check: Callable) -> void:
	var service = main.cafe_service
	var clock: float = service.clock
	var pending := GameState.cafe_pending
	service.customers.clear()
	service.cat_actors.clear()
	GameState.cats.assign([GameState.make_cat(1, "奶糖", "英短", "普通", 1, "好喂养"),
		GameState.make_cat(2, "团子", "布偶", "良好", 2, "擅长猫咖"),
		GameState.make_cat(3, "小白", "三花", "普通", 1, "亲人")])
	GameState.cafe_slots.assign([2, -1, -1])
	GameState.furniture_counts.cat_tree = 1
	GameState.furniture.cat_tree = 1
	GameState.room_layouts.house = {"cat_tree": [10, 6]}
	GameState.room_layouts.cafe = {"coffee_table#2": [8, 6]}
	GameState.furniture_counts.coffee_table = 2
	service.refresh_configuration()
	main.room_cats._rng.seed = 480
	main.switch_scene("house")
	_home(main, check)
	main.switch_scene("cafe")
	_cafe(main, check)
	service.customers.clear()
	service.cat_actors.clear()
	# The frontmost row has only 42 pixels of navigable floor left.
	GameState.room_layouts.house = {"bed": [9, 9]}
	GameState.room_layouts.cafe = {"window": [11, 5]}
	GameState.furniture_counts.bed = 1
	GameState.furniture_counts.window = 1
	service.refresh_configuration()
	main.switch_scene("house")
	_reach(main, check, Vector2(128, 147))
	main.switch_scene("cafe")
	_reach(main, check, Vector2(104, 111))
	check.call(service.clock == clock and GameState.cafe_pending == pending,
		"Perching never advances the cafe clock or pays for a visit")

# Run the same update path as the game. Refresh saved placements once a
# second to catch a jump restarted or silently cancelled by a HUD refresh.
static func _reach(main, check: Callable, mat: Vector2, approach_seconds := 45) -> Dictionary:
	var view = main.room_cats
	if not check.call(view._items.size() == 1, "Load the saved sprite from the room editor"):
		return {}
	var item: Dictionary = view._items[0]
	var center: Vector2 = item.rect.position + item.rect.size * mat / 256.0
	var jumps := {}
	var high_points := {}
	var stepped := {}
	var poses := {}
	var previous := {}
	var smooth := true
	var exclusive := true
	for frame in 30 * (approach_seconds + 10):
		if frame % 30 == 0:
			view.refresh(main.scene_mode, main.editor.furnishings())
		view.advance(DT)
		var reserved: int = view._visible_cats.filter(func(cat): return not cat.perch.is_empty()).size()
		exclusive = exclusive and reserved <= 1
		for cat in view._visible_cats:
			var point: Vector2 = cat.pos
			if cat.action == "jump":
				jumps[cat.id] = int(jumps.get(cat.id, 0)) + 1
				if cat.perch.has("step") and point.is_equal_approx(cat.perch.step):
					stepped[cat.id] = true
				high_points[cat.id] = minf(float(high_points.get(cat.id, INF)), point.y)
			if previous.has(cat.id):
				smooth = smooth and point.distance_to(previous[cat.id]) < 56.0
			previous[cat.id] = point
			if cat.perch.get("stage", "") != "rest":
				continue
			if cat.action == POSES[item.kind]:
				poses[cat.id] = true
			if cat.perch.elapsed < 10.0:
				continue
			check.call(cat.action == "doze", "Settle into a nap after the first moments on " + item.key)
			check.call(poses.has(cat.id) and point.distance_to(center) < 8.0 and cat.perch.key == item.key
				and cat.perch.depth > item.footprint.end.y, "Use the intended pose and art anchor above " + item.key)
			check.call(smooth and int(jumps.get(cat.id, 0)) >= 6 and float(high_points.get(cat.id, INF)) < center.y - 15,
				"Jump in an arc above the landing point on " + item.key)
			if cat.perch.has("step"):
				check.call(stepped.has(cat.id), "Use the intermediate ledge on a two-hop climb")
			check.call(exclusive, "Reserve " + item.key + " for only one cat at a time")
			return cat
	check.call(false, "An idle cat discovers and rests on the " + main.scene_mode + " perch")
	return {}

static func _home(main, check: Callable) -> void:
	var view = main.room_cats
	for cat in GameState.cats:
		if not cat.at_cafe:
			cat.sick = true
	main.refresh_ui()
	for frame in 30 * 10:
		view.advance(DT)
	check.call(view._visible_cats.size() == 2 and view._visible_cats.all(
		func(cat): return cat.action == "doze" and cat.perch.is_empty()), "Sick cats rest on the floor instead of climbing")
	for cat in GameState.cats:
		cat.sick = false
	main.refresh_ui()
	var cat := _reach(main, check, Vector2(141, 38))
	if cat.is_empty():
		return
	var jumped := false
	var landed := false
	for frame in 30 * 30:
		view.advance(DT)
		if cat.action == "jump":
			jumped = true
		elif jumped and cat.perch.is_empty() and view._nav.clear_at(cat.pos):
			landed = true
			break
	check.call(landed, "Jump down onto navigable floor after resting on the cat tree")
	# During another visit, cancel once and save once to exercise the
	# distinction between preview edits and saved furniture.
	cat = _reach(main, check, Vector2(141, 38), 90)
	if cat.is_empty():
		return
	var center: Vector2 = cat.pos
	main.begin_decor()
	main.editor.select_item("cat_tree")
	main.editor.remove_selected()
	main._end_decor(false)
	check.call(not cat.perch.is_empty() and cat.pos.distance_to(center) < 18.0,
		"Cancelling the layout preview keeps the resting cat on its tree")
	main.begin_decor()
	main.editor.select_item("cat_tree")
	main.editor.remove_selected()
	main._end_decor(true)
	var floor_only: bool = view._items.is_empty() and cat.perch.is_empty()
	for frame in 30 * 20:
		view.advance(DT)
		for actor in view._visible_cats:
			floor_only = floor_only and actor.action != "jump" and view._nav.clear_at(actor.pos)
	check.call(floor_only, "A stored tree cannot attract any more jumps")

static func _cafe(main, check: Callable) -> void:
	var view = main.room_cats
	var service = main.cafe_service
	var cat := _reach(main, check, Vector2(125, 108))
	if cat.is_empty():
		return
	service.customers.append({"id": 88, "type": "regular", "seat": 0, "state": "interacting", "cat_id": cat.id})
	service.cat_actors[cat.id].customer_id = 88
	var jumped := false
	for frame in 30 * 10:
		view.advance(DT)
		if cat.action == "jump":
			jumped = true
		if cat.action == "pet":
			break
	check.call(jumped and cat.action == "pet" and view._guests[88].action == "pet" and view._nav.clear_at(cat.pos),
		"An assigned host jumps down from a duplicate table to meet the guest")
	service.customers.clear()
	service.cat_actors[cat.id].customer_id = -1
	var spot: Vector2 = cat.pos
	for frame in 30 * 6:
		view.advance(DT)
	check.call(cat.partner == -1 and cat.pos == spot and cat.route.is_empty() and cat.perch.is_empty(),
		"The cat takes a break at the guest's seat before seeking another spot")
	# The next visit can reuse a seat before the first host finishes its nap.
	GameState.cafe_slots[1] = 3
	service.refresh_configuration()
	main.refresh_ui()
	service.customers.append({"id": 89, "type": "regular", "seat": 0, "state": "interacting", "cat_id": 3})
	service.cat_actors[3].customer_id = 89
	for frame in 30 * 8:
		view.advance(DT)
	var next_host: Dictionary = view._visible_cats[1]
	check.call(next_host.action == "pet" and next_host.pos.is_equal_approx(spot)
		and cat.pos.distance_to(spot) >= 100 and view._nav.clear_at(cat.pos),
		"A resting cat makes room when a new host arrives at the same seat")
	GameState.cafe_slots[1] = -1
