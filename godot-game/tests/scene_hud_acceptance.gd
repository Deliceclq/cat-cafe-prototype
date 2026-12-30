extends Node

const SHARED := ["manager", "event", "bag", "album", "breed", "task", "shop", "adoption"]
const CAFE := ["shift", "cafe", "decor"]
const HOUSE := ["clinic", "dispatch", "market", "house"]
const MANAGEMENT := {"cafe": ["menu", "promo", "report"], "house": ["clean", "decor"]}
const CafeEconomy := preload("res://scripts/cafe_economy.gd")

var checks := 0
var failures := 0
var main
var buttons: Dictionary


func _ready() -> void:
	var project_name := String(ProjectSettings.get_setting("application/config/name"))
	if not project_name.begins_with("hud-test-") or OS.get_user_data_dir().get_file() != project_name:
		push_error("Use an isolated hud-test- directory for user://")
		get_tree().quit(2)
		return
	await _run()
	print("GODOT_SCENE_HUD_ACCEPTANCE checks=", checks, " failures=", failures)
	get_tree().quit(0 if failures == 0 else 2)


func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL " + message)
	return ok


func _settle() -> void:
	for frame in 3:
		await get_tree().process_frame


func _touch(point: Vector2, down: bool, index := 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = down
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _drag(start: Vector2, offset: Vector2, index := 0) -> void:
	await _touch(start, true, index)
	var drag := InputEventScreenDrag.new()
	drag.index = index
	drag.relative = offset
	drag.position = start + offset
	get_viewport().push_input(drag, true)
	await _touch(drag.position, false, index)


func _tap(button: BaseButton) -> void:
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
		_check(false, "Expected an available button")
		return
	var point := button.get_global_rect().get_center()
	await _touch(point, true)
	await _touch(point, false)
	await _settle()


func _open(key: String) -> bool:
	if key in MANAGEMENT[main.scene_mode]:
		await _tap(buttons[main.scene_mode])
		await _tap(main.feature_actions.get_node("ManagementLinks/" + key))
		return _check(main.feature_panel.visible and main._page == key and main._back_management.is_visible_in_tree()
			and not main.feature_title.text.is_empty(), "Open management detail " + key)
	await _tap(buttons[key])
	var icon := main._feature_icon.get_child(0) as TextureRect if main._feature_icon.get_child_count() else null
	return _check(main.feature_panel.is_visible_in_tree() and main._page == key and not main._back_management.visible and
		not main.feature_title.text.is_empty() and icon != null and icon.texture != null and
		icon.texture == buttons[key].get_node("Icon").texture,
		"Open %s in %s with a title and icon" % [key, main.scene_mode])


func _close() -> void:
	var key: String = main._page
	await _tap(main.feature_panel.find_child("CloseFeature", true, false))
	_check(not main.feature_panel.visible and main._page.is_empty(), "Close " + key)


func _room_ids() -> Array:
	var ids: Array = main.room_cats._visible_cats.map(func(cat): return cat.id)
	ids.sort()
	return ids


func _room(room: String) -> void:
	var cafe := room == "cafe"
	_check(main.scene_mode == room and main.top_hud.is_visible_in_tree(), "Enter " + room)
	var building := "猫咖" if cafe else "猫舍"
	var level := GameState.cafe_level if cafe else GameState.house_level
	var cost: int = main.cafe_service.expansion_cost() if cafe else GameState.house_upgrade_cost()
	_check(buttons.manager.get_node("RoomLevel").text == "%s Lv.%d" % [building, level] and
		buttons.manager.tooltip_text.ends_with("%s扩建资金  %d / %d" % [building, GameState.coins, cost]) and
		is_equal_approx(main.top_hud._xp.size.x, 125 * minf(1.0, float(GameState.coins) / cost)),
		"Show the current building level and expansion funds in " + room)
	_room_bounds(room)
	var preference: Control = main.top_hud.get_node("GuestGroup")
	_check(preference.visible == cafe and not preference.get_global_rect().intersects(buttons.manager.get_global_rect())
		and not preference.get_global_rect().intersects(main.top_hud.get_node("CoinPlate").get_global_rect()),
		"Keep the current guest group between settings and coins in the cafe only")
	if cafe:
		await _tap(preference)
		_check(main._page == "cafe", "Guest group leads to management")
		await _close()
	for key in MANAGEMENT[room]:
		_check(not buttons.has(key) or not buttons[key].is_visible_in_tree(),
			"Hide the duplicate %s shortcut in %s" % [key, room])
		if not await _open(key):
			return
		if key in ["promo", "decor"]:
			var back := InputEventAction.new()
			back.action = "ui_cancel"
			back.pressed = true
			main._unhandled_key_input(back)
			await _settle()
		else:
			await _tap(main._back_management)
		_check(main._page == room and main.feature_actions.has_node("ManagementLinks/" + key) and
			not main._back_management.visible, "Navigate back to %s management from %s" % [room, key])
		if not cafe:
			await _tap(main.feature_actions.get_node("ManagementLinks/" + key))
			_check(main._page == key, "Reopen " + key + " before closing directly to the cattery")
		await _close()
	_check(main.room_cats.is_visible_in_tree() and _room_ids() == ([2] if cafe else [1, 3]),
		"Only show the cats present in " + room)
	_check(buttons.switch.get_node("Go").text == ("去猫舍" if cafe else "去猫咖"), "Show destination in " + room)
	var toggle: Rect2 = buttons.switch.get_global_rect()
	var quick: Rect2 = (buttons.income if cafe else buttons.care).get_global_rect()
	_check(toggle.size.x >= 236 and toggle.size.y >= 108 and
		toggle.end.x < get_viewport().get_visible_rect().get_center().x and toggle.end.x < quick.position.x and
		toggle.get_center().y == quick.get_center().y and toggle.end.y < main.bottom_nav.global_position.y,
		"Keep a large room switch on the lower left opposite the quick action in " + room)
	if cafe:
		var decor: Rect2 = buttons.decor.get_global_rect()
		var management: Rect2 = buttons.cafe.get_global_rect()
		_check(decor.get_center().x == management.get_center().x and decor.position.y > management.end.y and
			decor.end.y < quick.position.y, "Keep decor below the management shortcut in the cafe")
	var attraction := main.top_hud.find_child("CafeTotalAttraction", true, false) as Label
	_check(attraction != null and attraction.visible == cafe and
		(not cafe or attraction.text.begins_with("吸引力 ")),
		"Show total cafe attraction only in the cafe HUD")
	var badge: Control = main.top_hud.get_node("CafeTotalAttractionPlate")
	var coins: Control = main.top_hud.get_node("CoinPlate")
	_check(badge.visible == cafe and coins.visible and coins.get_global_rect().encloses(
		main.top_hud.get_node("CoinIcon").get_global_rect()) and
		coins.get_global_rect().end.y < badge.global_position.y and
		badge.get_global_rect().end.y <= main.top_hud.get_node("fold_right").global_position.y,
		"Separate the cafe attraction badge from the balance and right shortcut")
	var visible_keys := SHARED + ["switch", "cats"] + (CAFE + ["income"] if cafe else HOUSE + ["care"])
	var hidden_keys := HOUSE + ["care"] if cafe else CAFE + ["income"]
	var targets: Array[Rect2] = []
	for side in ["fold_left", "fold_right"]:
		targets.append(main.top_hud.get_node(side).get_global_rect())
	for key in visible_keys:
		var button: BaseButton = buttons[key]
		var bounds := button.get_global_rect()
		_check(get_viewport().get_visible_rect().encloses(bounds) and
			not targets.any(func(other: Rect2): return bounds.intersects(other)),
			"Keep the %s touch target on screen and clear of adjacent buttons in %s" % [key, room])
		targets.append(bounds)
		var icon := button.get_node("Destination" if key == "switch" else "Icon") as TextureRect
		_check(icon.is_visible_in_tree() and icon.texture != null and
			get_viewport().get_visible_rect().encloses(icon.get_global_rect()),
			"Keep %s on screen in %s" % [key, room])
	for key in hidden_keys:
		_check(not buttons[key].is_visible_in_tree(), "Hide %s in %s" % [key, room])
	var nav: Node = main.bottom_nav.get_child(0)
	_check(nav.get_children() == [buttons.cats, buttons.breed, buttons.task, buttons.shop], "Keep the four tabs")
	await _tap(buttons.cats)
	if _check(is_instance_valid(main.cat_roster) and main.cat_roster.is_visible_in_tree(), "Open cats from " + room):
		await _tap(main.cat_roster.find_child("CloseRoster", true, false))
		_check(not main.cat_roster.is_visible_in_tree(), "Return to " + room)
	for key in SHARED + (CAFE if cafe else HOUSE):
		if not await _open(key):
			return
		await _close()


func _folds() -> void:
	var left := main.top_hud.find_child("fold_left", true, false) as Button
	var right := main.top_hud.find_child("fold_right", true, false) as Button
	var left_arrow: TextureRect = main.top_hud._folds.left
	var right_arrow: TextureRect = main.top_hud._folds.right
	_check(is_equal_approx(left_arrow.rotation_degrees, 90.0) and is_equal_approx(right_arrow.rotation_degrees, 90.0),
		"Both expanded menus point up")
	await _tap(left)
	_check(is_equal_approx(left_arrow.rotation_degrees, -90.0) and is_equal_approx(right_arrow.rotation_degrees, 90.0),
		"Collapsing the left menu points only its arrow down")
	_check(not buttons.event.visible and buttons.shift.visible and buttons.decor.visible, "Collapse only the left shortcuts")
	await _tap(right)
	_check(not buttons.shift.visible and not buttons.decor.visible and buttons.switch.visible and
		buttons.income.visible and buttons.shop.visible, "Keep quick actions when folded")
	await _tap(buttons.switch)
	_check(is_equal_approx(left_arrow.rotation_degrees, -90.0) and is_equal_approx(right_arrow.rotation_degrees, -90.0),
		"Both collapsed menus still point down after a room switch")
	_check(main.scene_mode == "house" and not buttons.clinic.visible and not buttons.event.visible and not buttons.decor.visible,
		"Retain folded sides on entering the cattery")
	await _tap(right)
	_check(is_equal_approx(left_arrow.rotation_degrees, -90.0) and is_equal_approx(right_arrow.rotation_degrees, 90.0),
		"Reopening the right menu points only its arrow up")
	_check(buttons.clinic.visible and buttons.house.visible and not buttons.decor.visible
		and not buttons.shift.visible and not buttons.event.visible, "Expand only the cattery shortcuts on the right")
	await _tap(left)
	_check(buttons.event.visible and buttons.clinic.visible, "Restore both sides")


func _room_bounds(room: String) -> void:
	var viewport := get_viewport().get_visible_rect()
	var position_before: Vector2 = main.art_scene.position
	var zoom_before: float = main.art_zoom
	var toggle: Rect2 = buttons.switch.get_global_rect()
	for zoom in [2.0, 0.5]:
		main._zoom_at(zoom, viewport.get_center())
		_check(main.art_zoom == (1.35 if zoom > 1.0 else 1.0), "Clamp zoom in " + room)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			main._pan(corner * 5000)
			var bounds: Rect2 = main.art_scene.get_global_rect()
			_check(bounds.grow(0.01).encloses(viewport) and buttons.switch.get_global_rect() == toggle,
				"Cover the viewport without shifting the HUD at %s, %.2fx in %s" % [corner, main.art_zoom, room])
	main._zoom_at(zoom_before, viewport.get_center())
	main.art_scene.position = position_before


func _pan() -> void:
	# Drag open floor, away from the resting cats' long-press targets.
	var start := Vector2(360, 760)
	var background: Vector2 = main.art_scene.position
	var shared: Vector2 = buttons.event.global_position
	var shortcut: Vector2 = buttons.cafe.global_position
	var toggle: Rect2 = buttons.switch.get_global_rect()
	await _drag(start, Vector2(120, 0))
	_check(main.art_scene.position.x > background.x and buttons.event.global_position == shared and
		buttons.cafe.global_position == shortcut and buttons.switch.get_global_rect() == toggle,
		"Pan the background while keeping shortcuts and the room switch fixed")
	var anchor := start - Vector2(100, 0)
	await _touch(anchor, true)
	await _drag(start, Vector2(100, 0), 1)
	_check(main.art_zoom > 1.0 and buttons.cafe.global_position == shortcut and
		buttons.switch.get_global_rect() == toggle, "Pinch only zooms the panorama")
	await _drag(start, Vector2(-75, 0), 1)
	await _touch(anchor, false)
	_check(main.art_zoom == 1.0 and main.art_scene.get_global_rect().encloses(get_viewport().get_visible_rect()),
		"Pinching inward never exposes the scene edges")
	const Layout = preload("res://scripts/cafe_layout.gd")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = start - main.art_scene.position
	main._art_scene_input(press)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(800, 0)
	main._art_scene_input(drag)
	press.pressed = false
	main._art_scene_input(press)
	_check(not main._panning and main.art_scene.position.x == 0
		and get_viewport().get_visible_rect().has_point(main.art_scene.get_global_transform() * Layout.DOOR),
		"Mouse dragging reaches the left wall entrance and stops on release")
	main.art_scene.position = background


func _lift_cat() -> void:
	# Drive both input paths with the room clock stopped. Mouse event rate
	# must not change the delay or turn a short click into a lift.
	var room = main.room_cats
	var cat: Dictionary = room._visible_cats[0]
	var before: Dictionary = cat.duplicate(true)
	var balance := GameState.cafe_pending
	var camera: Vector2 = main.art_scene.position
	var origin := Vector2(1120, 966)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = origin - Vector2(0, 86)
	cat.pos = origin
	room._stop(cat)
	cat.action = "standing"
	cat.perch = {}
	cat.pause = 20
	press.pressed = true
	main._art_scene_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = press.position + Vector2(3, 0)
	for i in 40:
		main._art_scene_input(motion)
	room.advance(.1)
	_check(room.is_cat_pressing() and not room.is_cat_dragging(), "A brief press on the head stays a click, even with frequent mouse input")
	press.pressed = false
	main._art_scene_input(press)
	_check(not room.is_cat_pressing() and cat.pos == origin, "A short click leaves the cat on the floor")
	press.pressed = true
	main._art_scene_input(press)
	for i in 6:
		room.advance(.1)
	_check(room.is_cat_dragging() and cat.action == "grab" and room._lift_height == 1.0
		and cat.pos == origin, "Holding still raises the cat above its original shadow")
	var phase: float = cat.phase
	motion.position = press.position + Vector2(195, 0)
	main._art_scene_input(motion)
	room.advance(.05)
	_check(cat.phase != phase and cat.pos.x > origin.x and cat.pos.x < cat.goal.x
		and main.art_scene.position == camera, "The paws keep moving as the cat follows the mouse without panning")
	press.position = motion.position
	press.pressed = false
	main._art_scene_input(press)
	room.advance(.1)
	_check(not room.is_cat_dragging() and room._lift_height > 0 and room._lift_height < 1,
		"Release lowers the cat before the standing pose")
	room.advance(.1)
	_check(cat.action == "standing" and cat.pos == origin + Vector2(195, 0) and room._lift == null
		and room._nav.clear_at(cat.pos), "Paws land on the chosen floor point and release the lift texture")
	var touch := InputEventScreenTouch.new()
	touch.position = cat.pos - Vector2(0, 50)
	touch.pressed = true
	main._art_scene_input(touch)
	for i in 5:
		room.advance(.1)
	_check(room.is_cat_dragging(), "Touch and mouse share the same lift delay")
	main._reset_input()
	_check(room._lift == null and cat.action == "standing" and not room.is_cat_dragging()
		and GameState.cafe_pending == balance, "Cancelling a drag clears the hand without changing revenue")
	cat.merge(before, true)


func _income() -> void:
	GameState.cafe_pending = 117
	var coins := GameState.coins
	var collected := int(GameState.tasks.weekly_collect)
	main.refresh_ui()
	if not await _open("report"):
		return
	# Tap the dimmed backdrop directly above the switch and quick collection buttons.
	await _tap(buttons.switch)
	await _tap(buttons.income)
	_check(main.scene_mode == "cafe" and main._page == "report" and GameState.cafe_pending == 117,
		"Modal shields both the room switch and income shortcut")
	await _close()
	var toggle: Rect2 = buttons.switch.get_global_rect()
	for destination in ["house", "cafe"]:
		var point := toggle.get_center()
		point.x = toggle.end.x - 3 if destination == "house" else toggle.position.x + 3
		await _touch(point, true)
		await _touch(point, false)
		await _settle()
		_check(main.scene_mode == destination and buttons.switch.get_global_rect() == toggle and
			not main.feature_panel.visible and GameState.coins == coins and GameState.cafe_pending == 117,
			"Tap the edge of the switch to enter %s without triggering a nearby action" % destination)
	var strip: Vector2 = main.top_hud._action_info.get_global_rect().get_center()
	await _touch(strip, true)
	await _touch(strip, false)
	await _settle()
	_check(GameState.coins == coins + 117 and GameState.cafe_pending == 0, "Collect pending coins")
	await _tap(buttons.income)
	_check(GameState.coins == coins + 117 and GameState.tasks.weekly_collect == collected + 117,
		"Repeated collection gives neither coins nor task credit")
	if await _open("report"):
		_check(main.feature_actions.get_child(0).disabled, "Income was also cleared in the report")
		var view = main.cafe_actions._report_view
		var report: Dictionary = GameState.cafe_operation.last_report
		var stats: Dictionary = main.cafe_service.daily
		var before := stats.duplicate(true)
		stats.merge({"income": 90, "sales": 50, "fees": 30, "tips": 10,
			"cats": {"2": {"visits": 5, "fees": 30}}}, true)
		GameState.cafe_operation.last_report = {"seconds": 600, "income": 60}
		GameState.cafe_pending = 150
		main.cafe_actions.tick(main)
		await _settle()
		_check(view._pending.text == "150" and view._income.text == "90 金币" and view._rows.size() == 1,
			"Pending balance and today's breakdown update independently")
		await _tap(view._offline)
		_check(view._receipt.visible and view._offline.text.contains("10 分钟"), "Expand a legacy receipt")
		await _tap(view._offline)
		_check(not view._receipt.visible, "Collapse the receipt")
		await _tap(view._collect)
		_check(view._collect.disabled and GameState.coins == coins + 267 and view._income.text == "90 金币"
			and GameState.tasks.weekly_collect == collected + 267, "Collect once without clearing today's report")
		stats.clear()
		stats.merge(before)
		GameState.cafe_operation.last_report = report
		GameState.coins = coins + 117
		GameState.tasks.weekly_collect = collected + 117
		await _close()


func _care() -> void:
	GameState.get_cat(1).satiety = 45
	GameState.food_stock = 1
	GameState.cafe_pending = 63
	main.refresh_ui()
	var hint := buttons.care.get_node("Hint") as Label
	_check(hint.is_visible_in_tree() and hint.text == "1", "One cat needs care")
	if not await _open("care"):
		return
	await _tap(main.feature_actions.find_child("CareFeedAll", true, false))
	_check(GameState.food_stock == 0 and GameState.get_cat(1).satiety == 65, "Feed from today's care")
	_check(not hint.visible and GameState.cafe_pending == 63, "Clear care badge and leave income untouched")
	await _tap(main.feature_actions.find_child("CareFeedAll", true, false))
	_check(main._page == "shop" and main.feature_actions.has_node("ShopGrid/Item_food")
		and main.feature_actions.get_node("ShopGrid").get_child_count() == 2, "Empty food goes to the food filter only")
	await _tap(main.feature_actions.get_node("ShopReturn"))
	_check(main._page == "care" and GameState.food_stock == 0, "Return without placing an order")
	await _close()
	var original := GameState.cats.duplicate(true)
	var toys := GameState.toy_uses
	var special := GameState.premium_toys
	var played := int(GameState.tasks.get("daily_play", 0))
	var coins := GameState.coins
	for i in 3:
		GameState.cats[i].mood = [49, 35, 100][i]
		GameState.cats[i].bond = 5
	GameState.toy_uses = 1
	GameState.premium_toys = 0
	main.refresh_ui()
	if not await _open("care"):
		return
	var play := main.feature_actions.find_child("CarePlayAll", true, false) as Button
	var feed := main.feature_actions.find_child("CareFeedAll", true, false) as Button
	_check(play and feed and not play.get_global_rect().intersects(feed.get_global_rect()), "Both care actions fit side by side")
	await _tap(play)
	_check(GameState.cats[1].mood == 47 and GameState.cats[0].mood == 49 and GameState.cats[1].bond == 9
		and GameState.toy_uses == 0 and GameState.tasks.daily_play == played + 1
		and hint.text == "2" and main.notice_label.text.contains("不足"), "Use the last toy once on the lowest mood")
	await _tap(main.feature_actions.find_child("CarePlayAll", true, false))
	_check(GameState.tasks.daily_play == played + 1 and GameState.coins == coins and GameState.cats[1].mood == 47,
		"No stock cannot award play progress or buy toys")
	GameState.toy_uses = 1
	GameState.premium_toys = 2
	await _tap(main.feature_actions.find_child("CarePlayAll", true, false))
	_check(GameState.cats[1].mood == 59 and GameState.cats[0].mood == 73 and GameState.premium_toys == 1
		and GameState.toy_uses == 0 and hint.text == "1", "Use ordinary toys first and play once per cat")
	await _tap(main.feature_actions.find_child("CarePlayAll", true, false))
	_check(not hint.visible and GameState.cats[1].mood == 83 and GameState.cats[2].bond == 5
		and GameState.tasks.daily_play == played + 4 and GameState.cafe_pending == 63, "Play clears the badge and skips content cats")
	GameState.cats[0].mood = 60
	GameState.toy_uses = 2
	await _tap(main.feature_actions.find_child("CarePlayAll", true, false))
	_check(GameState.toy_uses == 2 and GameState.tasks.daily_play == played + 4, "No toy spent at or above 60")
	await _close()
	GameState.cats.assign(original)
	GameState.toy_uses = toys
	GameState.premium_toys = special
	GameState.tasks.daily_play = played
	main.refresh_ui()


func _decorate() -> void:
	var original := GameState.room_layouts.duplicate(true)
	for save in [false, true]:
		if not await _open("decor"):
			return
		await _tap(main.feature_actions.get_child(0))
		if not _check(main._tools.visible and not main.top_hud.visible, "Replace the HUD with the editor"):
			return
		_check(not main.room_cats.visible, "Hide cats during furniture preview")
		var tray: Node = main._tools.get_node("Tray")
		_check(tray.get_node("bed").disabled and not tray.has_node("coffee_table"), "Only owned room items are available")
		await _tap(tray.get_node("litter_box"))
		if save:
			var box: Rect2 = main.editor._sprite_rect("litter_box", Vector2i(12, 4))
			var center: Vector2 = main.editor.get_global_transform() * box.get_center()
			await _drag(center, Vector2(0, -350))
			await _drag(center, main.editor.CELL)
		else:
			await _tap(main._tools.get_node("Remove"))
			_check(not main.editor._draft.has("litter_box"), "Removing a selected item changes the draft")
		_check(GameState.room_layouts == original, "Editing only changes the preview")
		await _tap(main._tools.get_node("Save" if save else "Cancel"))
		_check(main.top_hud.visible and not main._tools.visible, "Return to the room")
		_check(main.room_cats.visible and _room_ids() == [1, 3], "Restore cats after decoration")
		var expected := [13, 5] if save else [12, 4]
		_check(GameState.room_layouts.house.get("litter_box") == expected, "Only save a valid drag when confirmed")
	GameState.load_game()
	# JSON decodes saved grid coordinates as floats.
	var cell: Array = GameState.room_layouts.house.get("litter_box", [])
	_check(cell.size() == 2 and cell[0] == 13 and cell[1] == 5 and GameState.room_layouts.cafe.has("coffee_table"),
		"Persist the cattery change independently of cafe furniture")


func _rotate_furniture() -> void:
	var editor = main.editor
	var layouts := GameState.room_layouts.duplicate(true)
	var stock := GameState.furniture_counts.duplicate()
	var levels := GameState.furniture.duplicate()
	var tools: Control = main._tools
	var turn: Button = tools.get_node("Rotate")
	var direction: Label = tools.get_node("Direction")
	GameState.furniture.cat_tree = 1
	GameState.furniture_counts.cat_tree = 2
	GameState.room_layouts.house = {"cat_tree": [9, 5], "cat_tree#2": [13, 5]}
	main.switch_scene("house")
	main.begin_decor()
	_check(turn.disabled and not direction.visible, "Rotation needs a selected piece")
	await _tap(tools.get_node("Tray/cat_tree"))
	_check(not turn.disabled and "正面" in direction.text, "Old positions start facing front")
	for angle in [90, 180, 270, 0]:
		await _tap(turn)
		_check(editor._direction("cat_tree") == angle and "%d°" % angle in direction.text
			and editor._cell("cat_tree") == Vector2i(9, 5) and editor._direction("cat_tree#2") == 0,
			"Rotate only the selected tower, one quarter turn at a time: %d" % angle)
		_check(editor.furnishings()[0].angle == 0 and GameState.room_layouts.house.cat_tree == [9, 5],
			"Preview does not affect live furniture or saved coordinates")
	await _tap(turn)
	await _tap(tools.get_node("Cancel"))
	_check(editor._draft.cat_tree == [9, 5] and editor.furnishings()[0].angle == 0,
		"Cancelling a rotation restores the old texture and footprint")
	main.begin_decor()
	var tower: Rect2 = editor._sprite_rect("cat_tree", Vector2i(9, 5))
	var point: Vector2 = editor.get_global_transform() * (tower.position + tower.size * Vector2(141, 38) / 256.0)
	await _touch(point, true)
	await _touch(point, false)
	await _tap(turn)
	var top: Vector2 = editor.get_global_transform() * (tower.position + tower.size * Vector2(137, 34) / 256.0)
	await _drag(top, editor.CELL)
	_check(editor._draft.cat_tree == [10, 6, 90], "Drag by the turned mat without losing direction")
	await _tap(tools.get_node("Save"))
	_check(GameState.load_game(), "Load a layout with per-instance angles")
	main.switch_scene("house")
	_check(editor._draft.get("cat_tree") == [10, 6, 90] and editor._draft.get("cat_tree#2") == [13, 5]
		and editor.furnishings()[0].texture != editor.furnishings()[1].texture
		and GameState.furniture_counts.cat_tree == 2, "Keep both original and rotated copies after reload")
	GameState.furniture_counts.bed = 1
	GameState.furniture_counts.cat_tree = 1
	GameState.room_layouts.house = {"bed": [9, 4], "cat_tree": [9, 6]}
	main.switch_scene("house")
	main.begin_decor()
	editor.select_item("bed")
	await _tap(turn)
	_check(editor._draft.bed == [9, 4] and main.notice_label.visible, "Reject a rotation into a neighbour")
	editor.select_item("cat_tree")
	editor.remove_selected()
	_check(turn.disabled and not direction.visible, "Putting furniture away clears rotation controls")
	editor.select_item("bed")
	await _tap(turn)
	_check(editor._draft.bed == [9, 4, 90] and editor._extent("bed") == Vector2i(2, 3)
		and not editor._fits("cat_tree", Vector2i(9, 6)), "The side view reserves its longer, narrower base")
	await _tap(tools.get_node("Cancel"))
	GameState.furniture_counts = stock
	GameState.furniture = levels
	GameState.room_layouts = layouts
	GameState.save_game()
	main.switch_scene("cafe")


func _shift() -> void:
	if not await _open("shift"):
		return
	var working_attraction := CafeEconomy.attraction_text(GameState.get_cat(2))
	_check("总吸引力 %s" % working_attraction in main.feature_body.text and "预计每分钟" in main.feature_body.text
		and "今日互动" in main.feature_actions.get_node("CafeSlot0/DetailsText").text, "Show team forecast and actual interaction revenue")
	await _tap(main.feature_actions.get_node("CafeSlot1"))
	var first: Button = main.feature_actions.get_node("CafeAssign1")
	var working: Button = main.feature_actions.get_node("CafeAssign2")
	var first_attraction := CafeEconomy.attraction_text(GameState.get_cat(1))
	_check(("吸引力 %s" % first_attraction) in first.text and "Lv.1" in first.text and ("互动 %s 金币/次" % str(CafeEconomy.interaction_fee(GameState.get_cat(1)))) in first.text
		and working.disabled and ("吸引力 %s" % working_attraction) in working.text and "已上岗" in working.text,
		"Compare level, attraction, fee and availability in the assignment list")
	await _tap(first)
	var total_after := CafeEconomy.attraction_text(GameState.get_cat(1))
	var expected_total := String.num(CafeEconomy.attraction(GameState.get_cat(1)) + CafeEconomy.attraction(GameState.get_cat(2)), 2).trim_suffix(".0")
	_check("总吸引力 %s" % expected_total in main.feature_body.text, "The roster total updates on assignment")
	_check(main.top_hud.get_node("CafeTotalAttraction").text == "吸引力 %s" % expected_total,
		"Update the separate attraction badge when another cat starts work")
	_check(GameState.cafe_slots[1] == 1 and _room_ids() == [1, 2], "Show newly assigned cat in the cafe")
	await _close()
	await _tap(buttons.switch)
	_check(_room_ids() == [3], "No duplicate cat left at home")
	await _tap(buttons.switch)
	if not await _open("shift"):
		return
	await _tap(main.feature_actions.get_node("CafeSlot1/RemoveCat"))
	_check(GameState.cafe_slots[1] == -1 and _room_ids() == [2], "Remove cat from panorama on clock-out")
	await _close()


func _action(prefix: String) -> void:
	for child in main.feature_actions.get_children():
		if child is Button and child.text.begins_with(prefix):
			await _tap(child)
			return
	_check(false, "Missing action " + prefix)


func _reminders() -> void:
	GameState.add_event("常客来信", "邀请拍摄明信片", 45)
	GameState.tasks.daily_feed = 3
	GameState.tasks.daily_letter = 0
	GameState.room_cleanliness = 20
	main.refresh_ui()
	_check(not buttons.house.get_node("Hint").visible, "No cattery warning at the cleanliness threshold")
	GameState.room_cleanliness = 19
	GameState.get_cat(1).sick = true
	main.refresh_ui()
	_check(buttons.event.get_node("Hint").visible and buttons.task.get_node("Hint").visible
		and buttons.house.get_node("Hint").is_visible_in_tree() and buttons.clinic.get_node("Hint").visible,
		"Show outstanding events, rewards, low cleanliness and untreated illness")
	var coins := GameState.coins
	var reputation := GameState.reputation
	await _open("event")
	await _action("接受")
	await _close()
	_check(GameState.coins == coins + 45 and not buttons.event.get_node("Hint").visible,
		"Collect an event once and clear its reminder")
	await _open("task")
	var food := GameState.food_stock
	var tasks: Control = main.feature_actions
	_check(tasks.find_children("Claim_daily_*", "Button", true, false).size() == 5
		and tasks.get_node("TaskTabs/TaskDaily/Ready").visible, "Show five daily objectives and the reward indicator")
	await _tap(tasks.get_node("daily_feed/Claim_daily_feed"))
	_check(GameState.coins == coins + 45 and GameState.food_stock == food + 3 and GameState.reputation == reputation + 1
		and buttons.task.get_node("Hint").visible == GameState.Tasks.ready(GameState.tasks, false)
		and tasks.get_node("daily_feed/Claim_daily_feed").disabled,
		"Claim three meals once and keep the reminder only for other available rewards")
	await _tap(tasks.get_node("TaskTabs/TaskWeekly"))
	_check(tasks.find_children("Claim_weekly_*", "Button", true, false).size() == 4
		and tasks.get_node("weekly_collect/Claim_weekly_collect").disabled, "Open the four unfinished weekly goals")
	await _tap(tasks.get_node("TaskTabs/TaskDaily"))
	_check(tasks.get_node("daily_feed/Claim_daily_feed").text == "已领取", "Switching tabs preserves claimed tasks")
	await _close()
	coins = GameState.coins
	var cost := GameState.cleaning_cost()
	await _open("house")
	var warning := main.feature_actions.get_node_or_null("ManagementLinks/clean/NeedsCleaning") as Control
	_check(warning != null and warning.is_visible_in_tree(), "Low cleanliness also marks the cleaning card")
	await _tap(main.feature_actions.get_node("ManagementLinks/clean"))
	await _action("清洁至")
	_check(GameState.coins == coins - cost and GameState.room_cleanliness == 100
		and not buttons.house.get_node("Hint").visible, "Cleaning charges the displayed cost and clears its reminder")
	await _tap(main._back_management)
	warning = main.feature_actions.get_node_or_null("ManagementLinks/clean/NeedsCleaning") as Control
	_check(main._page == "house" and (warning == null or not warning.is_visible_in_tree()),
		"Returning to cattery management clears the cleaning card warning")
	await _close()
	GameState.treatment_boosts = 0
	await _open("clinic")
	await _action("送治")
	_check(GameState.get_cat(1).treatment and _room_ids() == [3] and not buttons.clinic.get_node("Hint").visible,
		"Admitting a cat clears its reminder and removes it from the floor")
	await _action("去商店补充治疗加速")
	_check(main._page == "shop" and GameState.get_cat(1).treatment, "An empty stock sends players to the shop without ending treatment")
	coins = GameState.coins
	await _tap(main.feature_actions.find_child("Buy_clinic", true, false))
	_check(GameState.coins == coins and GameState.treatment_boosts == 0, "Inspect the boost before charging")
	await _tap(main.feature_actions.get_node("ConfirmItem"))
	_check(main._page == "clinic" and GameState.treatment_boosts == 1 and GameState.coins == coins - GameState.BOOST_PRICES.clinic,
		"Buy one treatment boost at the listed price and return without spending the boost")
	await _close()
	GameState.coins = 2000
	await _open("clinic")
	await _action("立即康复")
	_check(not GameState.get_cat(1).sick and _room_ids() == [1, 3] and GameState.treatment_boosts == 0,
		"Use one boost and return the recovered cat to the floor")
	await _action("增设")
	_check(GameState.coins == 1450 and GameState.treatment_capacity() == 4 and GameState.house_level == 1,
		"Adding a bed increases actual capacity without changing the cattery level")
	await _close()
	await _open("breed")
	await _action("奶糖")
	_check(main._scroll.get_global_rect().encloses(main.feature_actions.get_child(3).get_global_rect()),
		"Keep all three starter cats visible after the first selection")
	await _action("橘宝")
	var options: Control = main.feature_actions
	_check(options.find_children("Portrait", "TextureRect", true, false).size() == 2
		and options.find_children("Trait*", "Button", true, false).size() == 6,
		"Both parents and all six starter tags appear before confirmation")
	await _tap(options.find_child("Trait0_0", true, false))
	_check(main.feature_body.text.contains("好喂养") and GameState.breeding.is_empty(),
		"Pin a tag without starting the litter")
	await _tap(options.find_child("ChangeParent1", true, false))
	await _action("橘宝")
	_check(main.feature_body.text.contains("好喂养"), "Replacing the other parent preserves a valid pinned tag")
	await _tap(options.find_child("Trait1_0", true, false))
	_check(main.feature_body.text.contains("亲人") and not main.feature_body.text.contains("好喂养"),
		"Only one tag can be pinned across both parents")
	await _action("查看遗传规则")
	await _action("返回配对")
	_check(main.feature_body.text.contains("亲人"), "Checking the rules does not reset the pair")
	await _action("确认繁育")
	_check(not GameState.breeding.is_empty() and buttons.breed.get_node("Hint").visible
		and GameState.breeding.focus.tag == "亲人" and options.find_child("Trait1_0", true, false).disabled,
		"Show countdown after confirming both parents")
	await _action("取消本次繁育")
	_check(GameState.breeding.is_empty() and not buttons.breed.get_node("Hint").visible,
		"Cancel breeding and clear the countdown")
	var shifts := GameState.cafe_slots.duplicate()
	var host: Button = options.get_node("Parent2")
	_check(not host.disabled and "在岗" in host.text, "A working cat can be selected for breeding")
	await _tap(host)
	await _action("奶糖")
	_check(options.find_child("ShiftWarning", true, false) != null and GameState.cafe_slots == shifts
		and "上半区" in options.find_child("PotentialForecast", true, false).text,
		"Preview the shift impact and inherited potential before changing the roster")
	await _action("确认繁育")
	_check(not GameState.get_cat(2).at_cafe and GameState.get_cat(2).breeding, "Confirmation frees the host's slot")
	await _action("取消本次繁育")
	_check(GameState.cafe_slots == shifts and GameState.get_cat(2).at_cafe, "Cancelling automatically brings the host back")
	await _close()
	var previous_xp := GameState.manager_xp()
	GameState.manager.xp = GameState.Manager.threshold(60)
	await _open("dispatch")
	_check("+25%" in main.feature_body.text and "40 金币" in main.feature_actions.get_child(0).text,
		"The route list includes the current manager bonus in its five-minute walk")
	await _action("街区散步")
	_check(main.feature_actions.get_child(0).disabled and "40 金币" in main.feature_actions.get_child(0).text
		and "+25%" in main.feature_body.text and "10%" in main.feature_body.text,
		"No cats preselected, consistent base quote and unchanged short-trip drop rate")
	var slots: Control = main.feature_actions.get_child(1)
	_check(slots.get_child_count() == 3 and slots.get_children().all(func(slot): return slot.mouse_filter == Control.MOUSE_FILTER_IGNORE),
		"Three roster slots are indicators, not buttons")
	await _action("奶糖")
	var satiety := int(GameState.get_cat(1).satiety)
	food = GameState.food_stock
	var estimate := int(GameState.dispatch_quote(GameState.get_cat(1), 0).reward)
	_check(("%d 金币" % estimate) in main.feature_actions.get_child(0).text and "猫粮 ×1" in main.feature_actions.get_child(0).text,
		"Show exact total and food before dispatch")
	await _tap(main.feature_actions.get_node("TripDurations/Minutes480"))
	var overnight := int(GameState.dispatch_quote(GameState.get_cat(1), 0, 480).reward)
	_check(("%d 金币" % overnight) in main.feature_actions.get_child(0).text and "猫粮 ×5" in main.feature_actions.get_child(0).text
		and "80%" in main.feature_body.text and "高级猫粮" in main.feature_body.text,
		"An eight-hour quote keeps selected cats and distinguishes a chance bonus")
	await _tap(main.feature_actions.get_node("TripDurations/Minutes5"))
	await _action("确认派遣")
	_check(GameState.dispatches.size() == 1 and _room_ids() == [1, 3] and int(GameState.get_cat(1).satiety) == satiety - 5,
		"Send only the selected cat and charge satiety once")
	await _close()
	for job in GameState.dispatches:
		job.finish = 0
	coins = GameState.coins
	main._process(1.0)
	_check(buttons.dispatch.get_node("Hint").visible and GameState.coins == coins + estimate
		and GameState.food_stock == food + 1 and _room_ids() == [1, 3],
		"Return the cat with its reward and mark the trip complete")
	await _open("dispatch")
	_check(not buttons.dispatch.get_node("Hint").visible, "Opening dispatch clears the completion badge")
	await _tap(main.feature_actions.get_node("TripHistory"))
	_check(main.feature_title.text == "派遣收获" and GameState.dispatch_history["0"].names == "奶糖"
		and GameState.coins == coins + estimate, "Review the team's receipt without collecting twice")
	await _close()
	GameState.manager.xp = previous_xp
	_dispatch_rules()


func _dispatch_rules() -> void:
	var state := preload("res://scripts/game_state.gd").new()
	for id in range(1, 5):
		var cat := state.make_cat(id, str(id), "英短", "普通", 1, "好喂养")
		cat.traits = ["好喂养", "安静", "独立"]
		state.cats.append(cat)
	var lead := state.get_cat(1)
	_check(state.dispatch_quote(lead, 2).reward == 80 and state.dispatch_extra_chance(480) == 75,
		"No hidden bonus for a neutral cat during manager unlocks")
	var high := lead.duplicate(true)
	high.tier = 10
	_check(state.Dispatch.quote(high, 2).reward == 109 and state.Dispatch.extra_amount([high], 480) == 1,
		"Tier scales the individual quote but does not grant an untrained cat extra items")
	for level in range(1, 11):
		lead.level = level
		var amount := 1 + (level - 1) / 3
		_check(state.Dispatch.extra_amount([high, lead], 480) == amount
			and state.Dispatch.extra_amount([lead], 240) == mini(3, amount)
			and state.Dispatch.extra_amount([lead], 120) == mini(2, amount)
			and state.Dispatch.extra_amount([lead], 30) == 1 and state.Dispatch.extra_amount([lead], 5) == 1,
			"The most trained cat boosts long-trip drops within each duration cap")
	lead.level = 1
	var multipliers := [1, 5, 18, 32, 56]
	var lengths := [5, 30, 120, 240, 480]
	for i in lengths.size():
		var minutes: int = lengths[i]
		_check(state.Dispatch.quote(lead, 0, minutes).reward == 32 * multipliers[i]
			and state.Dispatch.quote(lead, 1, minutes).toys == i + 1 and state.Dispatch.quote(lead, 0, minutes).food == i + 1,
			"Dispatch scales coin and item rewards for %d minutes" % minutes)
	lead.bond = 19
	_check(state.Dispatch.quote(lead, 2).reward == 80, "Bond below 20 earns the ordinary rate")
	lead.bond = 20
	_check(state.Dispatch.quote(lead, 2).reward == 84, "Bond at 20 earns five percent more")
	lead.bond = 0
	lead.level = 2
	lead.mood = 90
	lead.traits = ["好喂养", "擅长派遣", "亲人"]
	lead.trait_ranks = {"擅长派遣": 2, "亲人": 3}
	_check(state.Dispatch.quote(lead, 2).reward == roundi(80 * 1.33)
		and state.Dispatch.quote(lead, 1).reward == roundi(56 * 1.24),
		"Level, mood, proficiency and the route specialty affect earnings")
	state.get_cat(2).satiety = 8
	_check(not state.start_dispatch_team([1, 2], 2) and state.dispatches.is_empty()
		and not lead.dispatching and lead.satiety == 70, "Reject a hungry team without changing any cat")
	state.get_cat(2).satiety = 70
	_check(not state.start_dispatch(1, 0, -5) and not state.start_dispatch(1, 0, 60)
		and state.dispatches.is_empty() and lead.satiety == 70, "Reject unsupported durations without consuming satiety")
	state.get_cat(2).satiety = 39
	_check(not state.start_dispatch_team([1, 2], 2, 480) and not lead.dispatching,
		"Long trips revalidate the larger satiety requirement for every teammate")
	state.get_cat(2).satiety = 70
	_check(not state.start_dispatch_team([1, 1], 2) and not state.start_dispatch_team([1, 2, 3, 4], 2)
		and not state.start_dispatch(1, -1), "Reject duplicates, oversize teams and invalid routes")
	var started := Time.get_unix_time_from_system()
	_check(state.start_dispatch_team([1, 2, 3], 2, 480) and not state.start_dispatch(4, 2)
		and state.start_dispatch(4, 1, 30), "Send three together and use a different route independently")
	_check(state.dispatches[0].finish == state.dispatches[2].finish
		and absf(state.dispatches[0].finish - started - 28800.0) < 2
		and absf(state.dispatches[3].finish - started - 1800.0) < 2,
		"All teammates return together after eight hours, filming takes 30 minutes")
	_check(not state.dispatches[1].has("extra") and not state.dispatches[2].has("extra"), "Roll a single extra per team")
	state.dispatches[0].extra = "premium_toys"
	state.dispatches[3].extra = "breed_boosts"
	var coins := state.coins
	var reward := int(state.dispatches[0].reward) + 2 * 80 * 56 + 56 * 5
	lead.level = 10
	state.save_game()
	_check(state.load_game() and state.process_dispatches() == 0 and state.get_cat(1).dispatching
		and state.get_cat(1).satiety == 30 and state.get_cat(4).satiety == 58,
		"Reload preserves the pending team and charges satiety just once")
	for job in state.dispatches:
		job.finish = 0
	_check(state.process_dispatches() == reward and state.coins == coins + reward
		and state.food_stock == 12 and state.toy_uses == 7 and not state.get_cat(1).dispatching
		and state.breed_boosts == 1 and state.premium_toys == 1,
		"Multiple returning routes grant the original quote and item totals")
	_check(state.last_dispatch_results.size() == 2 and state.dispatch_history["2"].names == "1、2、3"
		and state.tasks.daily_dispatch == 2 and state.tasks.weekly_dispatch == 2, "Count each returning crew once for tasks and offline reports")
	_check(state.load_game() and state.process_dispatches() == 0 and state.coins == coins + reward
		and state.food_stock == 12 and state.toy_uses == 7 and state.breed_boosts == 1 and state.premium_toys == 1
		and state.dispatch_history["1"].extra == "繁育加速 ×1" and state.tasks.daily_dispatch == 2,
		"Reload retains receipts but cannot grant a second reward")
	state.dispatches.append({"cat_id": 1, "line": 1, "finish": 0, "reward": 110})
	_check(state.process_dispatches() == 110 and state.food_stock == 12 and state.toy_uses == 7,
		"Legacy trips grant their original coins without bonus items")
	state.get_cat(1).satiety = 100
	_check(state.start_dispatch(1, 0, 480), "A level ten starter can lead a long trip")
	var job: Dictionary = state.dispatches.front()
	job.extra = "premium_food"
	job.extra_amount = state.Dispatch.extra_amount([state.get_cat(1)], 480)
	job.finish = 0
	var stock := state.premium_food
	state.save_game()
	_check(state.load_game() and state.process_dispatches() > 0 and state.premium_food == stock + 4
		and state.dispatch_history["0"].extra == "高级猫粮 ×4" and state.process_dispatches() == 0,
		"Reload pays the sealed four-item drop once and shows the correct receipt")
	state.manager.xp = state.Manager.threshold(60)
	_check(state.dispatch_quote({}, 0).reward == 40 and state.dispatch_quote({}, 1).reward == 70
		and state.dispatch_quote({}, 2).reward == 100 and state.dispatch_quote(high, 2).reward == 136,
		"Manager bonus applies to each route and combines multiplicatively with individual traits before rounding")
	_check(state.dispatch_extra_chance(5) == 10 and state.dispatch_extra_chance(30) == 20
		and state.dispatch_extra_chance(120) == 43 and state.dispatch_extra_chance(240) == 60
		and state.dispatch_extra_chance(480) == 80, "Only long trips gain additional drop chance")
	state.get_cat(2).satiety = 100
	var locked := state.dispatch_quote(state.get_cat(2), 0, 480)
	_check(locked.reward == 2240 and locked.food == 5 and state.start_dispatch(2, 0, 480),
		"Manager bonus boosts the departing cat's coins, not the guaranteed food")
	state.manager.xp = state.Manager.threshold(1000000)
	state.save_game()
	_check(state.load_game() and state.dispatch_quote({}, 2, 480).reward == 6720
		and state.dispatch_extra_chance(480) == 85 and state.Progression.visit_percent(1, state.manager_level()) == 150,
		"Even unbounded levels cap manager bonuses at 50 percent coins and ten points of extra drop chance")
	coins = state.coins
	state.dispatches.front().finish = 0
	_check(state.process_dispatches() == locked.reward and state.coins == coins + locked.reward
		and state.load_game() and state.process_dispatches() == 0 and state.coins == coins + locked.reward,
		"Changing manager levels and reloading in transit cannot reprice or duplicate the original trip")
	state.free()
	GameState.save_game()


func _room_navigation() -> void:
	const Layout = preload("res://scripts/cafe_layout.gd")
	var nav = preload("res://scripts/room_paths.gd").new()
	var table := Rect2(1270, 750, 280, 116)
	nav.setup("cafe", [table])
	var from := Vector2(1160, 820)
	var goal := Vector2(1650, 820)
	var path: PackedVector2Array = nav.route(from, goal)
	var clear := true
	for point in path:
		for sample in 21:
			if not nav.clear_at(from.lerp(point, sample / 20.0)):
				clear = false
		from = point
	_check(clear and path.size() > 1 and from == goal, "Walk around the saved table and reach the other side")
	_check(not nav.clear_at(Vector2(1040, 400)) and not nav.clear_at(Vector2(70, 840))
		and nav.clear_at(Vector2(1040, 560)), "Walk in front of the smaller counter without crossing it or the walls")
	var pair: PackedVector2Array = nav.pair_near(table.get_center(), -1, [])
	_check(pair.size() == 2 and nav.clear_at(pair[0]) and nav.clear_at(pair[1])
		and pair[0].distance_to(pair[1]) < 108, "Move both partners to clear floor if the player blocks their spot")
	var fixtures: Array[Rect2] = []
	for item in main.editor.furnishings():
		fixtures.append(item.footprint)
	nav.setup("cafe", fixtures)
	_check((Layout.DOOR * (1584.0 / 1280.0)).distance_to(Vector2(468, 532)) < 2.0
		and Layout.OUTSIDE.x < Layout.DOOR.x and Layout.DOOR.x < Layout.MAT.x,
		"Cross the original doorway on the left wall into the shop")
	_check(nav.service_accessible() and not nav.clear_at(Layout.OUTSIDE) and not nav.clear_at(Layout.DOOR)
		and nav.clear_at(Layout.MAT), "Keep indoor navigation on the shop side of the animated crossing")
	for point in Layout.TILL_PLACES + Layout.QUEUE:
		var route: PackedVector2Array = nav.route(Layout.MAT, point)
		_check(not route.is_empty() and route[-1] == point, "Walk from the welcome mat to " + str(point))
	_check(nav.clear_at(Vector2(690, 834)) and nav.clear_at(Vector2(625, 967)),
		"The former lobby and return wall are walkable floor")
	var meetings: Array = nav.cafe_pairs(7)
	_check(meetings.size() == 7, "The starter layout remains usable at full expansion")
	for seats in meetings:
		_check(not Layout.reserved(Rect2(seats[0], seats[1] - seats[0]).abs().grow(8)), "Keep guest interactions off the service route")
	nav.setup("cafe", [Rect2(740, 310, 36, 800)])
	_check(nav.clear_at(Layout.MAT) and not nav.service_accessible(), "Reject a layout separating the till from the entrance")
	nav.setup("cafe", [Rect2(396, 436, 8, 8)])
	_check(nav.clear_at(Layout.MAT) and not nav.service_accessible(), "Reject a blocked crossing even if the mat is reachable")
	nav.setup("house", [])
	_check(nav.clear_at(Vector2(1040, 385)) and nav.clear_at(Layout.MAT) and not nav.clear_at(Vector2(1040, 270)),
		"The cafe register does not block the house")
	_check(nav.route(Vector2(1160, 820), goal) == PackedVector2Array([goal]),
		"Cafe obstacles do not carry over into an empty cattery")

func _service_zones() -> void:
	const Layout = preload("res://scripts/cafe_layout.gd")
	var editor = main.editor
	var view = main.room_cats
	var service = main.cafe_service
	var original := GameState.room_layouts.duplicate(true)
	var stock := GameState.furniture_counts.duplicate()
	GameState.furniture_counts.plant = 1
	var obstruction := {"coffee_table": [8, 6], "plant": [3, 2], "window": [11, 5]}
	editor.setup("cafe", obstruction)
	_check(editor.adjusted and editor._cell("plant") != Vector2i(3, 2)
		and editor._cell("coffee_table") == Vector2i(8, 6) and editor._cell("window") == Vector2i(11, 5),
		"Preview a clear entrance in an old save while preserving the two unaffected placements")
	_check(editor.service_accessible() and editor.remaining("plant") == 0 and obstruction.plant == [3, 2],
		"Restore a displaced item once without rewriting the player's saved layout")
	editor.begin_edit()
	for cell in [Vector2i(3, 2), Vector2i(4, 2), Vector2i(10, 2), Vector2i(10, 4), Vector2i(7, 4)]:
		_check(not editor._fits("plant", cell), "Protect the door, mat, checkout, aisle and waiting bay at " + str(cell))
	_check(editor._fits("plant", Vector2i(7, 9)) and editor._fits("plant", Vector2i(8, 9)),
		"Release the two former lobby cells for decoration")
	_check(editor._fits("window", Vector2i(11, 5)) and not editor._fits("window", Vector2i(13, 7))
		and editor._fits("window", Vector2i(15, 2)), "Keep a legacy bench but restrict new placements to the back and sides")
	editor.finish_edit(false)
	_check(GameState.room_layouts == original and GameState.furniture_counts.plant == 1,
		"Cancel editing without consuming an item or changing either room")
	GameState.furniture_counts = stock
	editor.setup("cafe", original.cafe)
	main.begin_decor()
	editor._draft.coffee_table = [3, 2]
	main._end_decor(true)
	_check(main._editing and GameState.room_layouts == original, "Saving a blocked entrance leaves the draft open and the save untouched")
	main._end_decor(false)

	# Exercise the panorama only. The service clock and real visits are restored
	# untouched after the fixture, including anyone waiting for a seat.
	var bookings: Array[Dictionary] = service.customers
	service.customers = [] as Array[Dictionary]
	var cash := GameState.cafe_pending
	for index in Layout.QUEUE.size():
		service.customers.append({"id": -10 - index, "type": "regular", "state": "waiting", "seat": -1, "cat_id": -1})
	view._guests.clear()
	view._join_visit = false
	for step in 120:
		view._sync_guests(.05)
	for index in Layout.QUEUE.size():
		var guest: Dictionary = view._guests[-10 - index]
		_check(guest.pos == Layout.QUEUE[index] and guest.route.is_empty(), "Reach a separate waiting position " + str(index))
	var lost: Dictionary = service.customers.pop_front()
	var leaving: Dictionary = view._guests[lost.id]
	lost.state = "leaving"
	service.customers.push_front(lost)
	view._sync_guests(.05)
	service.customers.pop_front()
	_check(view._guests.has(lost.id), "An early simulation timeout does not remove the actor in mid-walk")
	for step in 120:
		view._sync_guests(.05)
	_check(leaving.pos == Layout.OUTSIDE and not view._guests.has(lost.id) and view._door_open == 0.0
		and view._guests[-11].pos == Layout.QUEUE[0] and GameState.cafe_pending == cash,
		"The guest leaves through the sliding door without paying and the next waiting guest advances")
	for i in 3:
		var customer: Dictionary = service.customers[i]
		customer.state = "paying"
		customer.position = Vector2.ZERO
		customer.path = []
	for step in 30:
		view._sync_guests(.05)
	var left: Dictionary = view._guests[-11]
	var right: Dictionary = view._guests[-12]
	var next: Dictionary = view._guests[-13]
	_check(left.pos == Layout.PAY_AT and right.pos == Layout.PAY_RIGHT
		and left.facing > 0 and right.facing < 0 and left.action == "pay" and right.action == "pay",
		"Two simultaneous checkouts face the same register from separate positions")
	_check(next.pos == Layout.checkout_wait(0) and next.action == "idle", "A third guest waits to the side instead of standing on the cashier spot")
	var bill: Dictionary = service.customers[2]
	bill.merge({"state": "leaving", "paid": true, "spend": 31}, true)
	var receipts: int = view._coins.size()
	view._sync_guests(.05)
	service.customers.erase(bill)
	_check(view._coins.size() == receipts and next.has("bill"), "Hold the paid guest's animation until a register position opens")
	service.customers[0].state = "leaving"
	for step in 13:
		view._sync_guests(.05)
	_check(next.pos == Layout.PAY_AT and next.action == "pay", "Advance the line when the first checkout position is released")
	for step in 100:
		view._sync_guests(.05)
	_check(view._coins.size() == receipts + 1 and view._coins[-1].amount == 31 and next.pos == Layout.OUTSIDE,
		"Show the correct queued receipt once and finish walking out after the simulation has ended")
	_check(right.pos == Layout.PAY_RIGHT and right.route.is_empty() and GameState.cafe_pending == cash,
		"The second guest stays in place; the animation does not award coins")
	view._coins.clear()
	service.customers = bookings
	view._guests.clear()
	view._join_visit = true


func _check_motion_pages() -> void:
	const Room = preload("res://scripts/room_cats.gd")
	const Cat = preload("res://scripts/cat_sprite.gd")
	var room := Room.new()
	var kitten := {"coat": 19, "rare": Color("caa9e9"), "eyes": 0}
	var buddy := {"coat": 19, "rare": Color.TRANSPARENT, "eyes": -1}
	room._visible_cats.append(kitten)
	room._visible_cats.append(buddy)
	room._sync_motion()
	_check(room._motion_sheets.keys() == [19] and not kitten.waiting and not buddy.waiting,
		"Two identical models share one resident sheet regardless of breeding traits")
	# Simulate a mobile pack on a disconnected network. No HTTP traffic.
	var saved = Cat.motion_files
	Cat.motion_files = {"m19": "", "m149": ""}
	kitten.coat = 149
	room._sync_motion()
	_check(kitten.waiting and kitten.preview != null and not buddy.waiting and buddy.preview == null,
		"Missing assembly keeps only its own cat on the correct portrait")
	room._visible_cats.erase(buddy)
	room._sync_motion()
	_check(room._motion_sheets.is_empty(), "Release the last unused room texture")
	var request := HTTPRequest.new()
	room._motion_requests[149] = request
	var image := Image.create_empty(Cat.PAGE_SIZE.x, Cat.PAGE_SIZE.y, false, Image.FORMAT_RGBA8)
	room._on_motion(HTTPRequest.RESULT_SUCCESS, 200, [], image.save_webp_to_buffer(), 149, request)
	_check(not kitten.waiting and kitten.preview == null and room._motion_sheets.keys() == [149],
		"Receipt of the correct page replaces the temporary portrait")
	room._visible_cats.clear()
	room._sync_motion()
	_check(room._motion_sheets.is_empty() and room._recent_bytes > 0
		and room._recent_bytes <= room.RECENT_BYTES_LIMIT, "Only compressed bytes remain after leaving a Web room")
	room._visible_cats.append(kitten)
	room._sync_motion()
	_check(room._motion_sheets.has(149) and room._motion_requests.is_empty() and not kitten.waiting,
		"Return to a visited room in the first frame with no enlarged thumbnail or repeat download")
	Cat.motion_files = saved
	room.free()


func _cat_stride() -> void:
	const Cat = preload("res://scripts/cat_sprite.gd")
	const Roster = preload("res://scripts/cat_roster.gd")
	_check(Cat.EYE_ORIGINS.size() == 150 and Cat.POSE_COUNT == 64, "Each breed and quality has a complete pose set")
	var page_bounds := Rect2(Vector2.ZERO, Vector2(Cat.PAGE_SIZE))
	var colour_bounds := Rect2(Vector2.ZERO, Cat.RARE_OFFSET + Vector2(Cat.PAGE_SIZE.x, 0))
	var eye_bounds := Rect2(Cat.EYE_OFFSET, Vector2(Cat.PAGE_SIZE) - Cat.EYE_OFFSET)
	for i in GameState.BREEDS.size():
		var breed: String = GameState.BREEDS[i]
		for rank in range(1, 6):
			var page := 5 * i + rank - 1
			var key := str(page)
			var sample := {"breed": breed, "quality": GameState.quality_name(rank)}
			_check(Roster.coat_for(sample) == key and Roster.coat_for({"breed": breed, "quality": float(rank)}) == key,
				"Market and adopted cat select the same pose page for " + breed + " " + sample.quality)
			var sheet := Cat.local_sheet(page)
			_check(sheet != null and sheet.get_size() == page_bounds.size and sheet.resource_path.ends_with("/pose-%d.png" % page),
				"Only one full-size pose sheet for " + key)
			var offsets: Array = Cat.EYE_ORIGINS[page]
			var valid := offsets.size() == Cat.POSE_COUNT
			for pos in offsets:
				if pos != Vector2(-1, -1) and not Rect2(Vector2.ZERO, Cat.CELL).encloses(Rect2(pos, Cat.EYE_SIZE)):
					valid = false
			_check(valid and offsets[0].x >= 0 and offsets[5].x < 0 and offsets[6].x < 0,
				"Eyes follow the face and disappear while napping on page " + key)
			_check(valid and offsets.slice(55, 63).all(func(pos): return pos.x >= 0) and offsets[63] == Vector2(-1, -1),
				"Only the standing blink skips the eye overlay on page " + key)
	for frame in Cat.POSE_COUNT:
		var region := Cat.pose_region(frame)
		var mask := Rect2(region.position + Cat.RARE_OFFSET, Cat.CELL)
		var eyes := Cat.eye_region(frame, 1.0)
		var mirror := Cat.eye_region(frame, -1.0)
		_check(colour_bounds.encloses(region) and page_bounds.encloses(mask) and mask.end.y <= Cat.EYE_OFFSET.y
			and eye_bounds.encloses(eyes) and eye_bounds.encloses(mirror) and eyes != mirror,
			"Pose, breeding colour and both eye directions fit on page for frame %d" % frame)
	for f in 6:
		_check(Cat.slot_for("jump", (f + .5) / 6.0) == 44 + f, "Jump frame fits the pose page")
	for k in 8:
		_check(Cat.slot_for("walk", (k + .5) / 8.0) == 15 + k, "All eight stride poses on the same page")
		_check(Cat.slot_for("standing", (k + .5) / 8.0) == 55 + k, "Standing uses eight dedicated frames")
	_check(Cat.slot_for("standing", 3.06) == 63 and Cat.slot_for("standing", 3.16) == 56
		and Cat.slot_for("standing", 4.06) == 55, "Blink replaces one neutral frame without delaying the next pose")
	for k in 5:
		_check(Cat.slot_for("stand", (k + .5) * Cat.TURN_TIME) == 50 + k, "Transition follows the last jump")
	var unique := {}
	for action in ["stretch", "look", "chase"]:
		for step in 60:
			var slot := Cat.slot_for(action, step / 30.0)
			if slot != 0:
				unique[slot] = true
	_check(unique.keys() == range(23, 44), "All 21 extra poses in bounds")
	_check_motion_pages()
	_check(Cat.frame_for("sit", 3.2) == 4 and Cat.frame_for("doze", 1.0) == 6
		and Cat.frame_for("groom", .85) == 10 and Cat.frame_for("pet", .9) == 14,
		"Keep blinking, napping, grooming and petting in their original slots before the walk cycle")
	var view = main.room_cats
	var origin := Vector2(1040, 960)
	var cat: Dictionary = view._new_actor(8, origin, "sit")
	cat.coat = 50
	cat.route = PackedVector2Array([origin + Vector2.LEFT * 130])
	var frames := []
	var directions := []
	# Sample each transition pose at its midpoint, away from frame boundaries.
	for dt in [.035, .07, .07, .07, .07]:
		view._move(cat, dt, 90)
		frames.append(Cat.frame_for(cat.action, cat.phase))
		directions.append(cat.facing)
	_check(cat.pos == origin and directions == [1.0, -1.0, -1.0, -1.0, -1.0] and frames == [0, 1, 2, 3, 4],
		"Stand up in place facing the first waypoint")
	view._move(cat, .065, 90)
	_check(cat.action == "walk" and is_equal_approx(cat.pos.x, origin.x - 2.7),
		"Only travel for the portion of the frame after standing up")
	var phase: float = cat.phase
	frames.clear()
	for step in 8:
		frames.append(Cat.frame_for(cat.action, cat.phase))
		view._move(cat, Cat.STRIDE * view._zoom_at(origin) / (8.0 * 90), 90)
	_check(frames == range(15, 23) and Cat.frame_for(cat.action, cat.phase) == 15,
		"Walk through eight distinct poses and loop back to the first contact")
	_check(absf(cat.phase - phase) < .0001, "One full step cycle covers a scaled stride at the current depth")
	var stopped: Vector2 = cat.pos
	view._stop(cat)
	frames.clear()
	directions.clear()
	for dt in [.035, .07, .07, .07, .07]:
		Cat.rest(cat, "sit", dt, 1.0)
		frames.append(Cat.frame_for(cat.action, cat.phase))
		directions.append(cat.facing)
	Cat.rest(cat, "sit", .06)
	_check(cat.pos == stopped and frames == [4, 3, 2, 1, 0] and directions == [-1.0, -1.0, -1.0, -1.0, 1.0]
		and cat.action == "sit", "Settle in place in reverse order and face the guest")
	Cat.prepare_walk(cat, .16, 20)
	Cat.rest(cat, "pet", .08)
	_check(cat.action == "stand" and Cat.frame_for(cat.action, cat.phase) == 1,
		"Reversing an unfinished rise keeps the cat in the current transition")
	Cat.rest(cat, "pet", .1)
	_check(cat.action == "pet" and is_equal_approx(cat.phase, .02) and cat.pos == stopped,
		"Start petting in place with just the remaining time after the interrupted rise")
	Cat.rest(cat, "standing", Cat.STAND_TIME + .05)
	_check(cat.action == "standing" and is_equal_approx(cat.phase, .05), "Rise from a seated pose before standing still")
	cat.route = PackedVector2Array([stopped + Vector2.RIGHT * 90])
	view._move(cat, .1, 90)
	_check(cat.action == "walk" and cat.pos.is_equal_approx(stopped + Vector2.RIGHT * 9),
		"Walk immediately from a standing pose without a second rise")
	view._stop(cat)
	Cat.rest(cat, "standing", .05)
	_check(cat.action == "standing" and is_equal_approx(cat.phase, .05), "Stop on all fours without sitting first")
	Cat.rest(cat, "sit", .035)
	_check(cat.action == "stand" and Cat.slot_for(cat.action, cat.phase) == 54,
		"Use the same five-frame transition to sit down from a standing pause")


func _living_rooms() -> void:
	const DT := 0.1
	var floor_view = main.room_cats
	var service = main.cafe_service
	main.set_process(false)
	floor_view.set_process(false)
	floor_view._rng.seed = 480
	main.switch_scene("house")
	var probe := {"id": 101, "resting": "sit", "rest_pool": []}
	for cycle in 3:
		var sequence := []
		for k in 6:
			var next: String = floor_view._next_rest(probe)
			_check(probe.resting != next and not sequence.has(next), "Avoid repeated resting actions, including across cycles")
			sequence.append(next)
			probe.resting = next
		_check(sequence.has("stretch") and sequence.has("look") and sequence.has("chase"), "All new actions appear before reshuffling")
	var starts := {}
	var walked := {}
	for cat in floor_view._visible_cats:
		starts[cat.id] = cat.pos
	var clock: float = service.clock
	var pending := GameState.cafe_pending
	# A long nap is normal. Both cats should eventually find a new spot.
	for step in 1800:
		floor_view.advance(DT)
		for cat in floor_view._visible_cats:
			if cat.action == "walk" and cat.pos.distance_to(starts[cat.id]) > 30.0:
				walked[cat.id] = true
		if walked.size() == starts.size():
			break
	_check(_room_ids() == [1, 3] and walked.has(1) and walked.has(3), "Both cattery cats eventually change spots")
	_check(service.clock == clock and GameState.cafe_pending == pending, "Animation has no independent service clock or income")

	main.switch_scene("cafe")
	if not _check(_room_ids() == [2], "Only the on-duty cat roams the cafe"):
		return
	var start: Vector2 = floor_view._visible_cats[0].pos
	var income := int(service.totals.income)
	var moved := false
	var met := -1
	var paid := false
	for step in 900:
		service.tick(DT)
		floor_view.advance(DT)
		var cat: Dictionary = floor_view._visible_cats[0]
		if cat.action == "walk" and cat.pos.distance_to(start) > 30.0:
			moved = true
		for customer in service.customers:
			var guest: Dictionary = floor_view._guests.get(customer.id, {})
			if customer.id == met and customer.paid:
				paid = true
			if met >= 0 or guest.is_empty() or customer.state != "interacting" or customer.cat_id != cat.id:
				continue
			if cat.action == "pet" and guest.action == "pet" and cat.pos.distance_to(guest.pos) < 108.0:
				met = customer.id
				_check(guest.kind == customer.type, "Show the guest type from the actual visit")
				main.switch_scene("house")
				floor_view.advance(DT)
				_check(floor_view._guests.is_empty() and _room_ids() == [1, 3], "Leave customers and the working cat in the cafe")
				main.switch_scene("cafe")
				floor_view.advance(DT)
				_check(floor_view._guests.has(met) and _room_ids() == [2], "Resume the same visit after switching rooms")
				main.begin_decor()
				_check(not floor_view.visible and floor_view._guests.is_empty(), "Hide guests during furniture editing")
				main._end_decor(false)
				floor_view.advance(DT)
				_check(floor_view._guests.get(met, {}).get("action") == "pet"
					and floor_view._visible_cats[0].action == "pet", "Resume paired actions after cancelling decor")
		if paid and moved:
			break
	_check(moved, "The working cat walks across the cafe")
	_check(met >= 0, "The assigned cat and its customer animate petting together at close range")
	var earnings := int(service.totals.income) - income
	_check(paid and earnings > 0 and GameState.cafe_pending == pending + earnings,
		"The guest checks out and only service payments increase pending income")

	GameState.remove_from_cafe(GameState.cafe_slots.find(2))
	service.refresh_configuration()
	main.refresh_ui()
	_check(_room_ids().is_empty(), "Clocking out immediately removes the last working cat")
	pending = GameState.cafe_pending
	for step in 200:
		service.tick(DT)
		floor_view.advance(DT)
	_check(service.customers.is_empty() and floor_view._guests.is_empty() and GameState.cafe_pending == pending,
		"Remaining guests leave the unstaffed cafe without extra sales")
	main.switch_scene("house")
	_check(_room_ids() == [1, 2, 3], "The off-duty cat rejoins the cattery")


func _quiet_room(room: String) -> void:
	# Isolate idle movement from guest assignments and furniture approaches.
	const Cat = preload("res://scripts/cat_sprite.gd")
	const IDS := [1, 2, 3, 4, 5, 6]
	const STEPS := 1800
	var view = main.room_cats
	var service = main.cafe_service
	service.customers.clear()
	GameState.cats.clear()
	GameState.cafe_slots.clear()
	for id in IDS:
		GameState.cats.append(GameState.make_cat(id, str(id), "英短", "普通", 1, "亲人"))
		if room == "cafe":
			GameState.cafe_slots.append(id)
	GameState.room_layouts[room] = {}
	service.refresh_configuration()
	var random_state: int = service.rng.state
	view._rng.seed = 480
	main.switch_scene(room)
	if not _check(_room_ids() == IDS, "Six idle cats in " + room):
		return
	var naps := 0
	var walks := 0
	var walkers := {}
	var peak := 0
	var dozing_at := {}
	var stirred := {}
	var settled_again := false
	var greeting: Dictionary = view._visible_cats[0]
	var initial_phase: float = greeting.phase
	var initial_pos: Vector2 = greeting.pos
	var standing_frames := {}
	var stopped_upright := false
	for step in STEPS:
		if step % 10 == 0:
			view.refresh(room, main.editor.furnishings())
		view.advance(.1)
		if step < 20:
			_check(greeting.action == "standing" and greeting.pos == initial_pos
				and is_equal_approx(greeting.phase, initial_phase + .1 * (step + 1)),
				"Keep the greeting cat in place and preserve its animation through HUD refreshes in " + room)
			standing_frames[Cat.slot_for(greeting.action, greeting.phase)] = true
		var moving := 0
		for cat in view._visible_cats:
			if cat.action == "walk":
				moving += 1
				walkers[cat.id] = true
			elif cat.action == "standing" and walkers.has(cat.id):
				stopped_upright = true
			if dozing_at.has(cat.id) and dozing_at[cat.id] != cat.pos:
				dozing_at.erase(cat.id)
				stirred.erase(cat.id)
			if cat.action == "doze":
				naps += 1
				dozing_at[cat.id] = cat.pos
				settled_again = settled_again or stirred.has(cat.id)
			elif dozing_at.has(cat.id) and cat.action in ["groom", "stretch", "look", "chase"]:
				stirred[cat.id] = true
		if step == 0:
			_check(naps >= 4, "Most cats are already lying down on entering " + room)
		walks += moving
		peak = maxi(peak, moving)
	var samples := STEPS * IDS.size()
	_check(standing_frames.size() == 8 and stopped_upright,
		"Show all eight standing frames on entry and stand again after walking in " + room)
	_check(naps >= samples * .6 and walks < samples * .2,
		"Idle cats spend most of their time lying down and occasionally walk in " + room)
	_check(walkers.size() == IDS.size(), "Each cat eventually gets up to change spots in " + room)
	_check(peak <= 2, "Stagger voluntary walks in " + room)
	_check(settled_again, "An idle cat briefly stirs and settles back in the same spot in " + room)
	_check(service.rng.state == random_state, "Room animation leaves the business random sequence alone in " + room)


func _shop_bounds() -> Array:
	return [main._frame.get_global_rect(), main.feature_panel.find_child("CloseFeature", true, false).get_global_rect()]


func _shop() -> void:
	main.switch_scene("cafe")
	var coins := GameState.coins
	var food := GameState.food_stock
	var toys := GameState.toy_uses
	var premium := GameState.premium_food
	var boosts := GameState.breed_boosts
	GameState.coins = 2000
	if not await _open("shop"):
		return
	var actions: Control = main.feature_actions
	var grid := actions.get_node("ShopGrid") as GridContainer
	var bounds := _shop_bounds()
	var filters: Rect2 = main.feature_tabs.get_node("ShopFiltersScroll").get_global_rect()
	var first: Vector2 = grid.get_child(0).global_position
	_check(grid.columns == 3 and grid.get_child_count() == 9 and grid.has_node("Item_health")
		and grid.get_child(3).position.x == grid.get_child(0).position.x
		and grid.get_child(3).position.y > grid.get_child(2).position.y, "Nine cattery products including health supplies in three columns")
	for item in grid.get_children():
		var buy: Button = item.find_child("Buy_*", true, false)
		_check(buy.text == "购买" and item.get_node("Art").texture != null and item.get_node("Price").text.is_valid_int()
			and buy.position.y >= item.get_node("Price").get_rect().end.y and item.get_global_rect().encloses(buy.get_global_rect()),
			"Art, unit price and independent purchase button fit on each card")
	_check(main._scroll.get_global_rect().encloses(grid.get_child(5).get_global_rect()),
		"Two complete rows visible at once")
	await _drag(grid.get_child(4).get_node("Inspect").get_global_rect().get_center(), Vector2(0, -180))
	await _settle()
	_check(actions.has_node("ShopGrid") and main._scroll.scroll_vertical > 0 and GameState.coins == 2000,
		"Dragging a product scrolls the list without activating its detail or buying")
	_check(main.feature_tabs.get_node("ShopFiltersScroll").get_global_rect() == filters, "Keep filters pinned during a swipe")
	main._scroll.scroll_vertical = 0
	await _settle()
	await _drag(grid.get_child(1).get_node("Buy_premium").get_global_rect().get_center(), Vector2(0, -146))
	await _settle()
	_check(main._scroll.scroll_vertical > 0 and actions.has_node("ShopGrid") and GameState.coins == 2000,
		"Swiping from a purchase button also scrolls without opening the item")
	main._scroll.scroll_vertical = 600
	await _settle()
	var offset: int = main._scroll.scroll_vertical
	await _tap(actions.find_child("Buy_breed", true, false))
	_check(_shop_bounds() == bounds and main.feature_tabs.get_child_count() == 0, "Keep the same sheet for a purchase preview")
	await _tap(actions.get_node("BackToShop"))
	_check(offset > 0 and main._scroll.scroll_vertical == offset and GameState.coins == 2000,
		"Return to the same row after inspecting a product below the fold")
	main._scroll.scroll_vertical = 0
	await _settle()
	await _tap(main.feature_tabs.find_child("Filter_food", true, false))
	_check(_shop_bounds() == bounds and actions.get_node("ShopGrid/Item_food").global_position == first,
		"A short food list starts in the same position as the full catalog")
	_check(actions.get_node("ShopGrid").get_child_count() == 2, "Filter to the two meal options")
	await _tap(actions.find_child("Buy_food", true, false))
	var confirm_rect: Rect2 = actions.get_node("ConfirmItem").get_global_rect()
	await _tap(actions.find_child("ItemPlus", true, false))
	_check(_shop_bounds() == bounds and actions.get_node("ConfirmItem").get_global_rect() == confirm_rect,
		"Changing quantity keeps the sheet and confirmation button steady")
	_check(GameState.food_stock == food and GameState.coins == 2000 and "60" in actions.get_node("ConfirmItem").text,
		"Preview two single servings without charging")
	await _tap(actions.get_node("ConfirmItem"))
	_check(GameState.food_stock == food + 2 and GameState.coins == 1940 and actions.get_node("ShopGrid").get_child_count() == 2
		and str(food + 2) in actions.get_node("ShopGrid/Item_food/Stock").text, "Keep the filter and show updated stock")
	await _tap(actions.find_child("Buy_premium", true, false))
	await _tap(actions.get_node("BackToShop"))
	_check(GameState.coins == 1940 and GameState.premium_food == premium, "Leaving premium food detail never charges")
	await _tap(main.feature_tabs.find_child("Filter_toy", true, false))
	_check(_shop_bounds() == bounds, "Single toy keeps the shop size")
	await _tap(actions.find_child("Buy_toy", true, false))
	await _tap(actions.get_node("ConfirmItem"))
	_check(GameState.coins == 1880 and GameState.toy_uses == toys + 1, "Buy one use of the ordinary toy")
	await _tap(main.feature_tabs.find_child("Filter_boost", true, false))
	_check(_shop_bounds() == bounds, "Boost filter keeps the shop size")
	await _tap(actions.find_child("Buy_breed", true, false))
	await _tap(actions.find_child("ItemPlus", true, false))
	await _tap(actions.get_node("ConfirmItem"))
	var balance := 1880 - 2 * GameState.boost_price("breed")
	_check(GameState.breed_boosts == boosts + 2 and GameState.coins == balance and GameState.load_game()
		and GameState.breed_boosts == boosts + 2 and GameState.coins == balance,
		"Charge the current level price for two boosts and persist both")
	_check(not GameState.buy_food(-2) and not GameState.buy_food(0, true) and not GameState.buy_toys(-3)
		and not GameState.buy_boost("breed", -1) and not GameState.buy_boost("clinic", 100000)
		and not GameState.buy_toys(9223372036854775807) and GameState.coins == balance,
		"Reject invalid, overflowing and unaffordable orders")
	main.feature_tabs.get_node("ShopFiltersScroll").scroll_horizontal = 200
	await _settle()
	await _tap(main.feature_tabs.find_child("Filter_house", true, false))
	_check(_shop_bounds() == bounds, "Cattery furniture keeps the shop size")
	_check(actions.get_node("ShopGrid").get_child_count() == 3 and actions.find_child("Buy_bed", true, false) != null,
		"Browse cattery furniture from the cafe")
	await _tap(main.feature_tabs.find_child("Shop_cafe", true, false))
	_check(_shop_bounds() == bounds and actions.get_node("ShopGrid").get_child(0).global_position == first,
		"Cafe furniture keeps the same sheet and card positions")
	_check(actions.get_node("ShopGrid").get_child_count() == 3 and not main.feature_tabs.has_node("ShopFiltersScroll")
		and actions.find_child("Buy_plant", true, false) != null, "Switch to cafe furniture without switching scenes")
	await _tap(main.feature_tabs.find_child("Shop_all", true, false))
	_check(actions.get_node("ShopGrid").get_child_count() == 9 and main.scene_mode == "cafe", "Return to all cattery supplies")
	await _close()
	GameState.coins = coins
	GameState.food_stock = food
	GameState.toy_uses = toys
	GameState.breed_boosts = boosts
	GameState.save_game()


func _furniture() -> void:
	var original_widths := {"coffee_table": 308, "cat_tree": 296, "bed": 292,
		"window": 310, "plant": 166, "litter_box": 208}
	for kind: String in original_widths:
		var cell := Vector2i(8, 6)
		var base: Rect2 = main.editor._base_rect(kind, cell)
		var sprite: Rect2 = main.editor._sprite_rect(kind, cell)
		_check(absf(sprite.size.x - original_widths[kind] * 0.64) <= 1.0 and sprite.size.x == sprite.size.y
			and is_equal_approx(sprite.get_center().x, base.get_center().x)
			and is_equal_approx(sprite.position.y + 0.9 * sprite.size.y, base.end.y),
			"Keep the smaller %s anchored to the same saved floor cell" % kind)
	# Before quantities were stored, a level-two table meant one upgraded piece.
	GameState.save_game()
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GameState.SAVE_PATH))
	old.erase("furniture_counts")
	old.furniture.coffee_table = 2
	old.furniture.bed = 4
	old.coins = 1000
	var file := FileAccess.open(GameState.SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	GameState.load_game()
	main.switch_scene("cafe")
	_check(GameState.furniture_counts.coffee_table == 1 and GameState.furniture_counts.plant == 0
		and GameState.furniture_counts.bed == 1 and GameState.furniture.bed == 4
		and GameState.furniture.coffee_table == 2 and main.editor._cell("coffee_table") == Vector2i(8, 6),
		"Old saves retain furniture levels and positions without giving away duplicates")
	_check(not GameState.upgrade_furniture("plant") and not GameState.buy_furniture("coffee_table", 0)
		and not GameState.buy_furniture("coffee_table", 9) and GameState.coins == 1000,
		"Reject upgrades of unowned items, empty orders and overspending")
	if not await _open("shop"):
		return
	await _tap(main.feature_tabs.find_child("Shop_cafe", true, false))
	_check(not main.feature_actions.find_children("*", "Button", true, false).any(func(node): return "升级" in node.text),
		"Shop only sells furniture")
	await _tap(main.feature_actions.find_child("Buy_coffee_table", true, false))
	await _tap(main.feature_actions.find_child("FurniturePlus", true, false))
	var confirm: Button = main.feature_actions.get_node("ConfirmFurniture")
	_check("240" in confirm.text and GameState.coins == 1000, "Preview the total before charging the player")
	await _tap(confirm)
	_check(GameState.furniture_counts.coffee_table == 3 and GameState.coins == 760
		and GameState.furniture.coffee_table == 2 and is_equal_approx(main.cafe_service.furniture_effects().price, 1.08),
		"Pay for two extra tables without changing the level or stacking effects")
	await _close()
	if not await _open("bag"):
		return
	var item: Control = main.feature_actions.get_node("BagFurnitureGrid/BagFurniture_coffee_table")
	var counts := item.find_children("*", "Label", true, false).map(func(node): return node.text)
	_check("已摆放 1" in counts and "已拥有 ×3" in counts and not main.feature_actions.has_node("UpgradeFurniture"),
		"The bag lists placed and owned counts, with upgrades inside the details")
	await _tap(item.get_node("Detail"))
	var upgrade: Button = main.feature_actions.get_node("UpgradeFurniture")
	var labels: Array = main.feature_actions.find_children("*", "Label", true, false).map(func(node): return node.text)
	_check("440" in upgrade.text and labels.any(func(s): return "+8%" in s) and labels.any(func(s): return "+12%" in s),
		"Furniture details compare the current and next effects and display the upgrade cost")
	await _tap(upgrade)
	_check(GameState.coins == 320 and GameState.furniture.coffee_table == 3
		and is_equal_approx(main.cafe_service.furniture_effects().price, 1.12),
		"Charge once for a shared level upgrade")
	_check(main.feature_actions.get_node("UpgradeFurniture").disabled and
		not GameState.upgrade_furniture("coffee_table") and GameState.coins == 320,
		"Disable the next upgrade when it exceeds the remaining balance")
	await _close()
	await _table_layout()
	await _furniture_limits()


func _furniture_limits() -> void:
	GameState.coins = 600 + 760 + 120
	_check(GameState.upgrade_furniture("coffee_table") and GameState.upgrade_furniture("coffee_table")
		and not GameState.upgrade_furniture("coffee_table") and GameState.coins == 120,
		"Stop charging for upgrades at level five")
	if not await _open("bag"):
		return
	await _tap(main.feature_actions.get_node("BagFurnitureGrid/BagFurniture_coffee_table/Detail"))
	_check(not main.feature_actions.has_node("UpgradeFurniture"), "Hide the upgrade action at max level")
	await _close()
	if not await _open("shop"):
		return
	await _tap(main.feature_tabs.find_child("Shop_cafe", true, false))
	await _tap(main.feature_actions.find_child("Buy_coffee_table", true, false))
	_check(main.feature_actions.find_child("FurniturePlus", true, false).disabled
		and main.feature_actions.find_child("FurnitureMinus", true, false).disabled,
		"One affordable copy disables both quantity controls")
	await _tap(main.feature_actions.get_node("ConfirmFurniture"))
	_check(GameState.coins == 0 and GameState.furniture_counts.coffee_table == 4
		and GameState.furniture.coffee_table == 5 and main.editor.remaining("coffee_table") == 2,
		"Keep selling copies at the same price after reaching the level cap")
	await _tap(main.feature_actions.find_child("Buy_coffee_table", true, false))
	_check(main.feature_actions.get_node("ConfirmFurniture").disabled and
		not GameState.buy_furniture("coffee_table") and GameState.furniture_counts.coffee_table == 4,
		"Insufficient coins prevent a purchase and do not change stock")
	await _close()


func _table_layout() -> void:
	var editor = main.editor
	var original := GameState.room_layouts.duplicate(true)
	if not await _open("decor"):
		return
	await _tap(main.feature_actions.get_child(0))
	var table: Button = main._tools.get_node("Tray/coffee_table")
	_check("可放 2" in table.get_node("Count").text, "The tray excludes the table already on the floor")
	await _tap(table)
	if not _check(editor._selected == "coffee_table#2", "Select a new copy when the first is on the floor"):
		return
	var start: Vector2i = editor._cell("coffee_table#2")
	var center: Vector2 = editor.get_global_transform() * editor._sprite_rect("coffee_table#2", start).get_center()
	await _drag(center, Vector2(Vector2i(8, 6) - start) * editor.CELL)
	_check(editor._cell("coffee_table#2") == start, "A second table cannot overlap the first one")
	var target := Vector2i(10, 8) if start != Vector2i(10, 8) else Vector2i(11, 8)
	await _drag(center, Vector2(target - start) * editor.CELL)
	_check(editor._cell("coffee_table#2") == target and editor._cell("coffee_table") == Vector2i(8, 6),
		"Dragging one copy leaves the original table in place")
	await _tap(table)
	_check(editor._selected == "coffee_table#3" and "已摆完" in table.get_node("Count").text,
		"The last available table updates the tray immediately")
	await _tap(table)
	_check(editor._draft.size() == 4 and GameState.room_layouts == original
		and GameState.furniture_placed_count("cafe", "coffee_table") == 1,
		"Further taps cannot exceed inventory or change the saved floor")
	await _tap(main._tools.get_node("Save"))
	GameState.load_game()
	main.switch_scene("cafe")
	var saved: Dictionary = GameState.room_layouts.cafe.duplicate(true)
	_check(editor.furnishings().size() == 4 and editor._cell("coffee_table#2") == target
		and GameState.furniture_counts.coffee_table == 3 and GameState.furniture.coffee_table == 3,
		"Restore three distinct tables, their shared level and the window after reloading")
	for save in [false, true]:
		main.begin_decor()
		table = main._tools.get_node("Tray/coffee_table")
		await _tap(table)
		await _tap(table)
		await _tap(main._tools.get_node("Remove"))
		_check(not editor._draft.has("coffee_table#2") and editor._draft.has("coffee_table#3")
			and "可放 1" in table.get_node("Count").text, "Putting away one table releases only that copy")
		await _tap(main._tools.get_node("Save" if save else "Cancel"))
		if save:
			saved.erase("coffee_table#2")
		GameState.load_game()
		main.switch_scene("cafe")
		_check(GameState.room_layouts.cafe == saved and editor.furnishings().size() == saved.size()
			and GameState.furniture_placed_count("cafe", "coffee_table") == (2 if save else 3)
			and GameState.furniture_counts.coffee_table == 3, "Only confirmed removals persist, without losing stock")


func _invitation() -> void:
	GameState.Visits.invite(GameState, "birthday")
	var item: Dictionary = GameState.events.front()
	var coins := GameState.coins
	await _open("event")
	var actions: Control = main.feature_actions
	var key := "Visit%d" % item.id
	await _tap(actions.get_node(key))
	_check(actions.get_node("AcceptVisit0").disabled, "An invitation never preselects cats")
	await _tap(actions.get_node("VisitCat1"))
	main._on_letter("团子")
	_check(actions.get_node("VisitCat1").text.contains("已选") and actions.get_node("AcceptVisit0").disabled,
		"Incoming mail does not interrupt an active selection")
	await _tap(actions.get_node("VisitBack"))
	await _tap(actions.get_node(key))
	await _tap(actions.get_node("VisitCat2"))
	await _tap(actions.get_node("VisitCat1"))
	var expected := GameState.Visits.quote(GameState, item, [1, 2])
	_check(("%d 金币" % expected) in actions.get_node("AcceptVisit0").text,
		"Show the exact party payout before confirmation")
	await _tap(actions.get_node("AcceptVisit0"))
	_check(not actions.has_node(key) and item.status == "已完成" and GameState.coins == coins + expected,
		"A two-cat invitation returns to the inbox and pays exactly the quote")
	GameState.coins = coins
	await _close()

func _first_steps() -> void:
	var card := main.top_hud.get_node_or_null("FirstSteps") as BaseButton
	var level := buttons.manager.get_node_or_null("ManagerLevel") as Label
	if not _check(card != null and card.is_visible_in_tree() and level != null and level.is_visible_in_tree()
			and GameState.guide_active() and GameState.manager_xp() == 0 and "1" in level.text,
			"A new player sees one actionable guide and a level-one manager"):
		return
	_check(get_viewport().get_visible_rect().encloses(card.get_global_rect()) and
		not card.get_global_rect().intersects(buttons.switch.get_global_rect()) and
		not card.get_global_rect().intersects(buttons.income.get_global_rect()),
		"First steps leave the room switch and collection targets clear")
	var locked_tabs := [buttons.breed, buttons.task]
	_check(not buttons.bag.visible and not buttons.shift.visible, "New accounts begin with both shortcut rails folded")
	await _tap(main.top_hud.get_node("fold_left"))
	await _tap(main.top_hud.get_node("fold_right"))
	_check(buttons.bag.visible and buttons.shift.visible, "Starter shortcuts can be opened at any time")
	_check(locked_tabs.all(func(tab): return tab.is_visible_in_tree() and tab.disabled)
		and not buttons.shop.disabled and not buttons.cats.disabled, "Keep navigation positions while locking later tabs")
	await _tap(card.get_node("Skip"))
	_check(not GameState.guide_active() and not card.visible and not GameState.unlocked("breed"),
		"Skipping dismisses the guide without bypassing feature gates")
	main.open_action("breed")
	_check(main._page != "breed" and GameState.breeding.is_empty(), "A direct shortcut cannot bypass a locked tab")
	if main.feature_panel.visible:
		await _close()
	# Test pending rewards too. An empty account could mask a leaked badge.
	GameState.tasks.daily_feed = 3
	GameState.add_event("第一封来信", "测试来信")
	main.refresh_ui()
	_check(not buttons.task.get_node("Hint").is_visible_in_tree() and not buttons.event.get_node("Hint").is_visible_in_tree(),
		"Ready rewards for unavailable features do not create actionable alerts")
	main._welcome.open(main, {"away_seconds": 600, "income": 20, "served": 1, "fees": 5, "tips": 1,
		"capped": false, "trips": [], "letters": 1, "refills": 2, "photos": 0, "cured": 0})
	_check(main.feature_actions.has_node("WelcomeCollect") and not ["Market", "Letters", "Task", "Orders", "Dispatch"].any(
		func(key): return main.feature_actions.has_node("Welcome" + key)),
		"Returning players can collect without seeing shortcuts to locked activities")
	main._close_page()
	GameState.tasks.daily_feed = 0
	GameState.events.clear()
	await _tap(buttons.manager)
	await _tap(main.feature_actions.get_node_or_null("ToggleGuide"))
	if main.feature_panel.visible:
		await _close()
	_check(GameState.guide_active() and card.is_visible_in_tree(), "Reopen the first unfinished step in settings")
	for key in ["album", "event", "adoption", "decor"]:
		_check(not buttons[key].is_visible_in_tree(), "Hide advanced cafe shortcut " + key)
	main.open_action("cafe")
	_check(main.feature_actions.has_node("ManagementLinks/report") and not main.feature_actions.has_node("ManagementLinks/menu")
		and not main.feature_actions.has_node("ManagementLinks/promo"),
		"Reports are available without access to menu controls or promotions")
	main._close_page()
	await _tap(buttons.switch)
	_check(buttons.care.is_visible_in_tree() and not buttons.market.is_visible_in_tree()
		and not buttons.market.get_node("Hint").is_visible_in_tree() and not buttons.dispatch.is_visible_in_tree(),
		"The cattery offers care before advertising market and dispatch rewards")
	main.open_action("market")
	_check(main._page != "market" and GameState.market_cats.is_empty(), "A locked market does not generate stock")
	if main.feature_panel.visible:
		await _close()
	await _tap(buttons.switch)
	await _tap(buttons.shop)
	_check(main.feature_actions.has_node("ShopGrid/Item_food") and main.feature_actions.has_node("ShopGrid/Item_clinic")
		and not main.feature_actions.has_node("ShopGrid/Item_breed") and not main.feature_actions.has_node("ShopGrid/Item_bed"),
		"Offer food and medicine immediately, then enable boosters and furniture with their features")
	await _close()

	var stock := GameState.food_stock
	await _tap(card)
	if not _check(is_instance_valid(main.cat_roster) and main.cat_roster.is_visible_in_tree()
			and GameState.food_stock == stock, "The guide opens care without spending food"):
		return
	var roster: Control = main.cat_roster
	await _tap(roster.find_child("FeedCat", true, false))
	_check(GameState.manager_xp() == 5 and GameState.get_cat(1).satiety == 90 and buttons.breed.disabled,
		"The first meal teaches care and advances the meter")
	if roster.get_node("Profile").visible:
		await _tap(roster.get_node("Profile/BackToList"))
	await _tap(roster.find_child("CatRow3", true, false))
	await _tap(roster.find_child("FeedCat", true, false))
	await _tap(roster.find_child("CloseRoster", true, false))
	_check(GameState.manager_level() == 2 and not buttons.breed.disabled and buttons.task.disabled
		and GameState.food_stock == stock - 2 and "2" in level.text, "Two different meals unlock only the first new tab")
	await _tap(buttons.breed)
	_check(main._page == "breed" and GameState.breeding.is_empty(), "Unlocked breeding still requires player confirmation")
	await _close()
	GameState.cafe_pending = 20
	main.refresh_ui()
	await _tap(buttons.income)
	_check(GameState.manager_level() == 3 and not buttons.task.disabled and buttons.album.is_visible_in_tree(),
		"First collection reveals tasks and album without restarting the cafe")
	await _cattery_guide(card)
	for rank in range(4, 11):
		GameState.manager.xp = GameState.Manager.threshold(rank)
		main.switch_scene("house" if rank in [6, 7] else "cafe")
		var key: String = ["decor", "event", "dispatch", "market", "menu", "promo", "adoption"][rank - 4]
		if rank in [8, 9]:
			main.open_action("cafe")
			_check(main.feature_actions.has_node("ManagementLinks/menu")
				and main.feature_actions.has_node("ManagementLinks/promo") == (rank == 9),
				"Show only available management actions at level %d" % rank)
			main._close_page()
		else:
			_check(buttons[key].is_visible_in_tree() and not buttons[key].disabled,
				"Expose the %s shortcut as soon as its level is reached" % key)


func _cattery_guide(card: BaseButton) -> void:
	var actions: Control = main.feature_actions
	# Only the feeding daily is guaranteed. Prove the minimum path works
	# even on days without "reply to a letter" or "play twice".
	GameState.tasks.task_day = ["daily_feed"]
	var coins := GameState.coins
	var food := GameState.food_stock
	var toys := GameState.toy_uses
	await _tap(card)
	await _tap(actions.get_node_or_null("ConfirmBreeding"))
	if not _check(GameState.breeding.size() > 0 and actions.has_node("GuideNext"),
			"Start a real litter and offer a trip to the cattery before the first nest timer"):
		return
	await _tap(actions.get_node("GuideNext"))
	_check(main.scene_mode == "house" and main._page == "care" and GameState.manager.house_steps.is_empty(),
		"Visiting the cattery from the nursery spends and awards nothing")
	await _tap(actions.get_node_or_null("Inspect_care"))
	_check(main._page == "house" and GameState.manager_xp() == 36, "Inspect the roster, then see the reserved kitten space")
	await _tap(actions.get_node_or_null("ManagementLinks/clean"))
	await _tap(actions.get_node_or_null("Inspect_clean"))
	_check(main._page == "clinic" and GameState.manager_level() == 4 and GameState.room_cleanliness == 100,
		"Full cleanliness permits a free check and a visit to the clinic")
	await _tap(actions.get_node_or_null("Inspect_clinic"))
	_check(main._page == "decor" and GameState.treatment_slots.is_empty() and GameState.manager_xp() == 56,
		"Healthy cats need neither treatment nor a new bed")
	await _tap(actions.get_node_or_null("StartDecor"))
	await _tap(main._tools.get_node("Cancel"))
	_check(GameState.manager_xp() == 56 and main.top_hud._step.action == "decor", "Cancel keeps the layout goal")
	main.switch_scene("cafe")
	main.open_action("decor")
	await _settle()
	await _tap(actions.get_node_or_null("StartDecor"))
	await _tap(main._tools.get_node("Save"))
	_check(GameState.manager_xp() == 56 and main.top_hud._step.action == "decor", "Saving cafe furniture cannot credit a house layout")
	await _tap(card)
	await _tap(actions.get_node_or_null("StartDecor"))
	await _tap(main._tools.get_node("Save"))
	_check(main.scene_mode == "house" and GameState.manager_xp() == 76 and GameState.manager_level() == 5
		and GameState.coins == coins and GameState.food_stock == food and GameState.toy_uses == toys,
		"A saved house layout completes the free tour and reaches level five")
	_check(GameState.Visits.pending(GameState).size() == 1 and main.top_hud._step.action == "feed",
		"Level five has a real invitation and a third cat to feed during breeding")
	main.open_action("decor")
	await _settle()
	await _tap(actions.get_node_or_null("StartDecor"))
	await _tap(main._tools.get_node("Save"))
	_check(GameState.manager_xp() == 76 and GameState.Visits.pending(GameState).size() == 1,
		"Re-saving the layout cannot generate more visitors or experience")
	await _tap(card)
	await _tap(main.cat_roster.find_child("FeedCat", true, false))
	await _tap(main.cat_roster.find_child("CareGuide", true, false))
	_check(main._page == "task", "Feeding the third cat leads to a claimable daily")
	await _tap(actions.find_child("Claim_daily_feed", true, false))
	await _tap(actions.get_node_or_null("GuideNext"))
	await _tap(main.cat_roster.find_child("PlayCat", true, false))
	await _tap(main.cat_roster.find_child("CareGuide", true, false))
	if not _check(main._page == "event" and GameState.manager_xp() == 91, "Guided play leads to the camera invitation"):
		return
	await _tap(actions.get_node_or_null("Visit%d" % GameState.Visits.pending(GameState)[0].id))
	await _tap(actions.get_node_or_null("VisitCat2"))
	await _tap(actions.get_node_or_null("AcceptVisit0"))
	_check(actions.has_node("GuideNext") and GameState.manager_xp() == 96,
		"The event inbox offers a next action after the last invitation")
	# A randomly rolled letter daily can replace the second play. Check
	# both variations without changing the XP of the minimum-path fixture.
	GameState.tasks.task_day.append("daily_letter")
	main.refresh_ui()
	_check(main.top_hud._step.action == "task" and GameState.Tasks.claimable(GameState.tasks, "daily_letter"),
		"Optional letter daily can be claimed immediately instead of waiting")
	GameState.tasks.task_day.erase("daily_letter")
	main.refresh_ui()
	await _tap(actions.get_node_or_null("GuideNext"))
	await _tap(main.cat_roster.find_child("PlayCat", true, false))
	await _tap(main.cat_roster.find_child("CareGuide", true, false))
	if not _check(main._page == "dispatch" and GameState.manager_level() == 6 and GameState.dispatches.is_empty(),
			"Dispatch opens before the first birth with no auto-selected cats"):
		return
	await _action("街区散步")
	_check(actions.get_child(0).disabled, "Even in the tutorial a team starts empty")
	await _action("团子")
	await _action("确认派遣")
	_check(GameState.dispatches.size() == 1 and GameState.get_cat(2).at_cafe and GameState.get_cat(2).dispatching,
		"The player can choose one working cat and keep it on shift")
	await _close()
	GameState.breeding.finish = 0
	main._process(1.0)
	await _tap(card)
	await _tap(actions.get_node_or_null("RevealKitten"))
	await _tap(actions.get_node_or_null("GuideNext"))
	await _tap(actions.get_node_or_null("CafeSlot1"))
	await _tap(actions.get_node_or_null("CafeAssign1"))
	_check(main._page == "shift" and main.top_hud._step.action == "album" and GameState.dispatches.size() == 1,
		"Continue the feature tour after staffing without waiting for the crew to return")
	await _close()
	for page in ["album", "bag", "manager", "market", "menu", "promo", "adoption"]:
		await _tap(card)
		_check(main._page == page, "Visit the next guide page: " + page)
		if page == "manager":
			GameState.manager.xp = GameState.Manager.threshold(10)
		await _close()
	await _tap(card)
	await _tap(main.cat_roster.find_child("CloseRoster", true, false))
	await _tap(card)
	_check(not GameState.guide_active() and main._page == "rescue_story" and actions.has_node("RescueStoryNext")
		and main._feature_icon.get_child_count() == 1, "Finish the guide and meet the rescue cat")
	# Prior releases stopped the guide at this point. Re-enable without
	# replacing the cats, resetting the cafe, or replaying the introduction.
	GameState.manager = GameState.Manager.restore({"guide": false, "birth": 1, "shift": 1, "collect": 40, "xp": 65}, 0)
	GameState.dispatches.clear()
	GameState.get_cat(2).dispatching = false
	main.open_action("manager")
	await _settle()
	await _tap(actions.get_node_or_null("ToggleGuide"))
	_check(card.is_visible_in_tree() and main.top_hud._step.action == "care", "Existing level-five players can enter the cattery chapter")
	await _tap(card)
	await _tap(actions.get_node_or_null("Inspect_care"))
	await _close()
	await _tap(card.get_node("Skip"))
	await _tap(buttons.manager)
	await _tap(actions.get_node_or_null("ToggleGuide"))
	_check(GameState.manager_xp() == 80 and main.top_hud._step.action == "house",
		"Reopening after a skip resumes at the first unfinished inspection")
	GameState.food_stock = 0
	GameState.toy_uses = 0
	GameState.coins = 0
	await _tap(card)
	await _tap(actions.get_node_or_null("ManagementLinks/clean"))
	await _tap(actions.get_node_or_null("Inspect_clean"))
	await _tap(actions.get_node_or_null("Inspect_clinic"))
	await _tap(actions.get_node_or_null("StartDecor"))
	await _tap(main._tools.get_node("Save"))
	await _tap(card)
	_check(main._page == "shop" and GameState.coins == 0, "The new shop stop requires no purchase")
	await _close()
	_check(GameState.manager_xp() == 120 and main.top_hud._step.action == "dispatch" and GameState.coins == 0,
		"A former level-five save can reach dispatch without stock, money or another kitten")
	GameState.manager = GameState.Manager.restore({"guide": true, "birth": 0, "shift": 0, "xp": 20, "collect": 1}, 0)
	GameState.remove_from_cafe(1)
	GameState.cats.resize(3)
	_check(GameState.start_breeding(1, 3), "Start the early-birth path")
	main.refresh_ui()
	await _tap(card)
	GameState.breeding.finish = 0
	main._process(1.0)
	_check(main._page == "care" and GameState.birth_unread, "Keep the player's page open when a kitten arrives")
	await _tap(actions.get_node_or_null("Inspect_care"))
	await _tap(actions.get_node_or_null("RevealKitten"))
	await _tap(actions.get_node_or_null("GuideNext"))
	await _tap(actions.get_node_or_null("CafeSlot1"))
	await _tap(actions.get_node_or_null("CafeAssign1"))
	await _tap(actions.get_node_or_null("GuideNext"))
	_check(main._page == "house" and main.scene_mode == "house" and GameState.manager.house_steps == ["care"],
		"Reveal and staff first, then return to the next unfinished cattery step")
	await _close()
	await _tap(card.get_node("Skip"))


func _type_name(value: String) -> void:
	for ch in value:
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = ch.unicode_at(0)
		get_viewport().push_input(key, true)
	await _settle()


func _rename() -> void:
	await _open("manager")
	var edit := main.feature_actions.find_child("RenameManager", true, false) as Button
	if not _check(edit != null and edit.size.y >= 84 and edit.get_node("Feather").size == Vector2(30, 30),
			"Manager name keeps a large touch target around a small feather"):
		return
	await _tap(edit)
	var dialog: Control = main._name_dialog
	if not _check(is_instance_valid(dialog), "Enter the shared name editor from settings"):
		return
	var field := dialog.find_child("NameInput", true, false) as LineEdit
	var save := dialog.find_child("SaveName", true, false) as Button
	_check(field.has_focus() and field.get_selected_text() == "店长" and save.disabled, "Preselect the current name")
	await _tap(dialog.find_child("ClearName", true, false))
	_check(field.text.is_empty() and save.disabled, "Clearing the field disables save")
	await _type_name("一二三四五六七")
	_check(save.disabled and field.text.length() == 7, "A long name is not silently truncated")
	field.select_all()
	await _type_name("小满")
	dialog._commit = func(_value: String) -> bool: return false
	await _tap(save)
	_check(dialog.visible and field.text == "小满" and "未能保存" in dialog._hint.text,
		"A failed write leaves the draft and an explanation for retry")
	await _tap(dialog.find_child("CancelName", true, false))
	_check(GameState.manager.name == "店长" and main._page == "manager", "Cancel discards the draft only")
	await _tap(edit)
	await _type_name("小满")
	await _tap(main._name_dialog.find_child("SaveName", true, false))
	_check(buttons.manager.get_node("ManagerLevel").text == "小满 Lv.1"
		and main.feature_actions.find_child("ManagerName", true, false).text == "小满",
		"Settings and HUD update immediately, preserving the manager level")
	await _close()
	await _tap(buttons.cats)
	var roster: Control = main.cat_roster
	await _tap(roster.find_child("CatRow1", true, false))
	edit = roster.find_child("RenameCat", true, false)
	var feather: Control = edit.get_node("Feather")
	var point := feather.get_global_rect().get_center()
	await _touch(point, true)
	await _touch(point, false)
	await _settle()
	dialog = main._name_dialog
	if not _check(is_instance_valid(dialog) and feather.size == Vector2(34, 34) and edit.size.y >= 88,
			"The cat's feather opens the editor with a comfortable touch target"):
		return
	await _drag(Vector2(440, 489), Vector2(-180, 0))
	_check(roster._current == 1 and dialog.visible, "A swipe inside the modal cannot switch cats")
	field = dialog.find_child("NameInput", true, false)
	field.select_all()
	await _type_name("奶油味小饼干")
	await _tap(dialog.find_child("SaveName", true, false))
	_check(roster.find_child("SelectedName", true, false).text == "奶油味小饼干"
		and roster.find_child("CatRow1", true, false).get_node("CatName").text == "奶油味小饼干"
		and not edit.get_global_rect().intersects(roster.find_child("ViewRecord", true, false).get_global_rect()),
		"Six characters fit the title and shelf and leave the record button free")
	await _tap(roster.find_child("ViewRecord", true, false))
	_check(roster.find_child("SelectedName", true, false).text == "奶油味小饼干 · 英短", "Record keeps the breed")
	await _tap(edit)
	var back := InputEventAction.new()
	back.action = "ui_cancel"
	back.pressed = true
	get_viewport().push_input(back, true)
	await _settle()
	_check(not is_instance_valid(main._name_dialog) and roster._profile.visible, "Back closes only the name editor")
	await _tap(roster.find_child("NextCat", true, false))
	_check(roster._current == 2 and roster.find_child("SelectedName", true, false).text.begins_with("团子"),
		"Restore gestures and keep the next cat's own name")


func _reset_progress() -> void:
	# The real game reloads main.tscn. Keep the test runner outside that
	# scene so we can also test the new login and the first autosave.
	var tree := get_tree()
	var runner := tree.current_scene
	tree.current_scene = main
	GameState.coins = 1320
	GameState.cafe_level = 4
	GameState.house_level = 3
	GameState.cafe_pending = 87
	main.cafe_service.totals.income = 409
	GameState.save_game()
	main.switch_scene("house")
	await _open("manager")
	await _tap(main.feature_actions.get_node("DeleteSave"))
	_check(main.feature_actions.get_node("ConfirmDeleteSave").disabled and
		not main.feature_actions.has_node("DeleteSave"), "Prevent double tapping to delete")
	await _tap(main.feature_actions.get_node("CancelDeleteSave"))
	_check(main.feature_actions.has_node("DeleteSave") and GameState.coins == 1320
		and FileAccess.file_exists(GameState.SAVE_PATH), "Cancel keeps the original save")
	await _tap(main.feature_actions.get_node("DeleteSave"))
	await tree.create_timer(0.5).timeout
	await _tap(main.feature_actions.get_node("ConfirmDeleteSave"))
	main = tree.current_scene
	tree.current_scene = runner
	main.set_process(false)
	buttons = main.top_hud.buttons
	_check(main.login_panel.visible and not main.logged_in and GameState.manager_level() == 1
		and GameState.cafe_level == 1 and GameState.house_level == 1 and GameState.coins == 320,
		"Reset from the cattery opens a new login without the former balance or levels")
	await _tap(main._enter)
	_check(main.scene_mode == "cafe" and main.top_hud.get_node("FirstSteps").visible and
		not buttons.shift.visible and not buttons.bag.visible and buttons.breed.disabled,
		"After deletion the guide and collapsed menus match the first login")
	_check(main.cafe_service.totals.income == 0 and GameState.cafe_pending == 0
		and GameState.cats.size() == 3 and GameState.cafe_slots == [2, -1, -1],
		"New service has its own totals and starter shift")
	main.cafe_service.tick(5.1)
	_check(GameState.load_game() and GameState.coins == 320 and GameState.manager_xp() == 0
		and GameState.guide_active() and GameState.cafe_operation.totals.income == 0,
		"Autosave cannot resurrect the deleted game")


func _run() -> void:
	# Run the new-player flow against a genuine first login. Recreate the room
	# afterwards so its receipts, guide state and meals cannot affect the rest.
	GameState.save_game()
	var baseline := FileAccess.get_file_as_string(GameState.SAVE_PATH)
	await get_tree().process_frame
	main = load("res://main.tscn").instantiate()
	get_tree().root.add_child(main)
	main.set_process(false)
	buttons = main.top_hud.buttons
	await _settle()
	await _tap(main.login_panel.find_children("*", "Button", true, false)[0])
	await _first_steps()
	await _reset_progress()
	await _rename()
	main.free()
	var file := FileAccess.open(GameState.SAVE_PATH, FileAccess.WRITE)
	file.store_string(baseline)
	file.close()
	_check(GameState.load_game(), "Restore the untouched starter roster for the full feature fixture")
	GameState.manager = GameState.Manager.legacy()
	GameState.settings = {"left": true, "right": true, "badges": true}
	GameState.room_layouts.house = {"litter_box": [12, 4]}
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _settle()
	buttons = main.top_hud.buttons
	_check(main.login_panel.visible and not main.top_hud.visible and not main.art_scene.visible,
		"Hide room controls until login")
	await _tap(main.login_panel.find_children("*", "Button", true, false)[0])
	main.set_process(false)
	if not _check(main.logged_in and not main.login_panel.visible and main.art_scene.visible, "Login opens the panorama"):
		return
	await _room("cafe")
	await _invitation()
	await _shift()
	await _pan()
	_lift_cat()
	await _income()
	await _folds()
	await _room("house")
	await _care()
	await _decorate()
	await _reminders()
	await _tap(buttons.switch)
	_check(main.scene_mode == "cafe" and buttons.income.visible and not buttons.care.visible, "Switch back to the cafe")
	await _open("cafe")
	var coins := GameState.coins
	await _action("扩张猫咖")
	_check(GameState.coins == coins - 650 and GameState.cafe_level == 2 and GameState.cafe_slots.size() == 4
		and main.cafe_service.seat_capacity() == 3, "Pay for one new shift slot and one seat")
	_check(buttons.manager.get_node("RoomLevel").text == "猫咖 Lv.2", "Show the new cafe level immediately")
	await _close()
	_room_navigation()
	_service_zones()
	_cat_stride()
	_living_rooms()
	await _shop()
	await _furniture()
	await _nursery()
	await _adoptions()
	await _basket_at_capacity()
	await _rotate_furniture()
	GameState.cafe_level = 10
	main.cafe_service.refresh_configuration()
	main.switch_scene("cafe")
	main.refresh_ui()
	_check(buttons.manager.get_node("RoomLevel").text == "猫咖 Lv.10" and main.top_hud._xp.size.x == 125
		and buttons.manager.tooltip_text.ends_with("猫咖已满级"), "Show the max cafe level in the cafe")
	await _settle()
	var seats: Array = main.room_cats._pairs
	var booked := []
	for pair in seats:
		if pair.size() == 2 and pair[0] not in booked:
			booked.append(pair[0])
	_check(booked.size() == 7, "Seven distinct guest and cat meeting spots in the level ten panorama")
	preload("res://tests/perch_rules.gd").run(main, _check)
	_quiet_room("house")
	_quiet_room("cafe")


func _adoptions() -> void:
	GameState.adoptions.clear()
	var id := GameState.last_kitten_id
	var before := GameState.coins
	var actions: Control = main.feature_actions
	await _open("adoption")
	_check(actions.get_child_count() == 6 and main._scroll.get_global_rect().encloses(actions.get_child(5).get_global_rect()),
		"Six requests fit the cattery view")
	await _tap(actions.get_node("Order0"))
	var key := "Candidate%d" % id
	_check(actions.has_node(key) and not actions.has_node("Candidate1"), "Filter to home-bred cats")
	await _tap(actions.find_child("AllCats", true, false))
	_check(actions.get_node("Candidate1").disabled, "Show why a cat is not eligible")
	await _tap(actions.find_child("MatchingCats", true, false))
	await _tap(actions.get_node(key))
	await _tap(actions.get_node("CancelAdoption"))
	_check(GameState.coins == before and GameState.last_kitten_id == id, "Cancelling keeps the kitten and balance intact")
	await _tap(actions.get_node(key))
	for i in 13:
		await get_tree().process_frame
	await _tap(actions.get_node("ConfirmAdoption"))
	_check(GameState.coins > before and GameState.free_cat_spaces() == 1 and GameState.get_cat(id).is_empty(), "Confirm a handover and free a slot")
	await _tap(actions.get_node("BackToOrders"))
	_check(actions.get_node("Order0").disabled, "Completed requests cannot be repeated")
	await _close()
	GameState.adoptions.orders[0].next_at = 0
	main._process(1.0)
	_check(buttons.adoption.get_node("Hint").visible, "A replacement lights the adoption shortcut")
	await _open("adoption")
	_check(not buttons.adoption.get_node("Hint").visible and not actions.get_node("Order0").disabled,
		"The new order opens without closing the game")
	await _tap(actions.get_node("Order0"))
	await _tap(actions.get_node("PreviewPair"))
	_check(main._page == "breed" and actions.has_node("ConfirmBreeding") and GameState.breeding.is_empty(),
		"The suggested pair opens a preview without starting a litter")
	await _close()
	GameState.events.clear()
	if not _check(GameState.adoption_mail.size() == 1, "The family will send a picture"):
		return
	GameState.adoption_mail[0].due = 0
	main._process(1.0)
	await _open("event")
	await _action("收下照片")
	_check(GameState.events.front().status == "已完成", "Read the family photo in the event list")
	await _close()
	GameState.house_level = 10
	var previous_room: String = main.scene_mode
	main.switch_scene("house")
	main.refresh_ui()
	_check(buttons.manager.get_node("RoomLevel").text == "猫舍 Lv.10" and main.top_hud._xp.size.x == 125
		and buttons.manager.tooltip_text.ends_with("猫舍已满级"), "Show the max house level in the cattery")
	main.switch_scene(previous_room)


func _basket_at_capacity() -> void:
	GameState.house_level = 1
	GameState.cats.append(GameState.make_cat(GameState.next_cat_id(), "团团", "三花", "普通", 1, "亲人"))
	var actions: Control = main.feature_actions
	if not _check(GameState.free_cat_spaces() == 0 and GameState.start_breeding(1, 2), "Start the basket test at capacity"):
		return
	GameState.breeding.finish = 0
	main._process(1.0)
	await _open("breed")
	await _tap(actions.get_node("RevealKitten"))
	_check(GameState.basket_ready() and actions.get_node("KeepKitten").disabled
		and buttons.breed.get_node("Hint").text == "待安置" and not GameState.start_breeding(1, 2),
		"Unplaced kitten remains visible and blocks a duplicate litter")
	var previous_coins := GameState.coins
	await _tap(actions.find_child("KittenCompareButton", true, false))
	await _tap(actions.get_node("KittenCompareList/CompareCat1"))
	_check(actions.has_node("KittenComparison") and not actions.get_node("KittenSwapButton").disabled,
		"A full house can compare the kitten with the selected resident")
	await _tap(actions.get_node("KittenSwapButton"))
	_check(actions.get_node("KittenSwapConfirm").disabled and GameState.coins == previous_coins,
		"Double taps cannot confirm a sale")
	await _tap(actions.get_node("KittenSwapCancel"))
	await _action("返回猫篮")
	_check(GameState.basket_ready() and GameState.cats.size() == 4 and GameState.coins == previous_coins,
		"Closing the comparison leaves every cat in place")
	await _tap(actions.get_node("AdoptKitten"))
	_check(main._page == "adoption" and actions.has_node("GoBreed"), "View adoption orders and return to the occupied basket")
	await _close()
	await _open("breed")
	await _tap(actions.get_node("SellKitten"))
	await _tap(actions.get_node("CancelSellKitten"))
	_check(GameState.basket_ready() and actions.has_node("KeepKitten"), "Cancelling a sale keeps the kitten")
	await _tap(actions.get_node("SellKitten"))
	var before := GameState.coins
	var price := GameState.CafeEconomy.sell_price(GameState.pending_kitten)
	await get_tree().create_timer(.4).timeout
	await _tap(actions.get_node("ConfirmSellKitten"))
	_check(not GameState.basket_ready() and GameState.coins == before + price and GameState.cats.size() == 4
		and not buttons.breed.get_node("Hint").visible, "Sell only the basket kitten and clear the reminder")
	await _close()
	GameState.house_level = 10

func _nursery() -> void:
	main.switch_scene("house")
	GameState.cats.assign([GameState.make_cat(1, "奶糖", "英短", "普通", 1, "好喂养"),
		GameState.make_cat(2, "小白", "英短", "普通", 1, "亲人"),
		GameState.make_cat(3, "橘宝", "橘猫", "普通", 1, "爱撒娇")])
	GameState.house_level = 1
	GameState.coat_misses = {"英短": 5}
	GameState.collected_coats.clear()
	GameState.cafe_slots.assign([-1, -1, -1])
	GameState.reconcile_cafe_slots()
	GameState.save_game()
	main.refresh_ui()
	var options: Control = main.feature_actions
	main._welcome.open(main, {"away_seconds": 1800, "income": 90, "served": 3, "fees": 15,
		"tips": 6, "capped": false, "trips": [], "letters": 0, "photos": 0, "cured": 0})
	await _settle()
	_check(main._welcome._suggestions.size() <= 3 and options.has_node("WelcomePair"),
		"Include a near-guaranteed breed among the three return suggestions")
	await _tap(options.get_node("WelcomePair"))
	_check(main._page == "breed" and options.has_node("ConfirmBreeding") and GameState.breeding.is_empty(),
		"The return shortcut previews a pair without locking either cat")
	await _close()
	await _open("breed")
	await _action("奶糖")
	await _action("小白")
	await _tap(options.find_child("Trait0_0", true, false))
	await _action("确认繁育")
	await _close()
	if not _check(GameState.load_game() and not GameState.breeding.is_empty(), "Reload a confirmed pair"):
		return
	GameState.breeding.finish = Time.get_unix_time_from_system() + 20
	main.refresh_ui()
	_check(buttons.breed.get_node("Hint").text == "可照护", "Breeding advertises a ready care action")
	await _open("breed")
	var finish := float(GameState.breeding.finish)
	await _tap(options.find_child("TendNest", true, false))
	_check(GameState.breeding.finish < finish and GameState.breeding.care_done == 1,
		"Free care shortens the timer once")
	await _close()
	GameState.breeding.odds.eyes = 100
	GameState.breeding.finish = 0
	main._process(1.0)
	GameState.load_game()
	main.refresh_ui()
	_check(GameState.birth_unread and buttons.breed.get_node("Hint").visible, "Persist birth hint until opened")
	await _open("breed")
	_check(main.feature_title.text == "小猫来啦" and GameState.birth_unread and GameState.cats.size() == 3
		and GameState.free_cat_spaces() == 0 and not GameState.pending_kitten.is_empty()
		and not options.find_child("Portrait", true, false), "Open the basket without showing the unrevealed kitten")
	await _close()
	await _open("breed")
	await _tap(options.get_node("RevealKitten"))
	_check(main.feature_title.text == "小猫出生啦" and not GameState.birth_unread
		and GameState.cats.size() == 4 and GameState.pending_kitten.is_empty() and "吸引力" in main.feature_body.text
		and not buttons.breed.get_node("Hint").visible and GameState.free_cat_spaces() == 0, "Reveal the kitten and its attraction score before showing a full house")
	_check("补上空位" in options.get_node("KittenChoice/Attraction").text
		and "金币" in options.get_node("KittenChoice/AdoptionValue").text
		and options.find_child("Discovery", true, false) != null, "See a vacancy, adoption offer and new coat at birth")
	var baby := GameState.get_cat(GameState.last_kitten_id)
	_check(baby.coat_variant == "星雾蓝" and baby.odd_eyes and baby.traits.has("好喂养"), "Both rolls can succeed alongside tag inheritance")
	await _tap(options.find_child("KittenCompareButton", true, false))
	await _tap(options.get_node("KittenCompareList/CompareCat1"))
	_check(options.has_node("KittenComparison") and not options.has_node("KittenSwapButton"),
		"A kitten already living at home can compare without a sale option")
	await _action("返回出生记录")
	await _action("查看小猫档案")
	var profile: Control = main.cat_roster.get_node("Profile")
	var note := profile.find_child("Keepsake0", true, false) as Label
	_check(profile.visible and profile.find_child("SpecialAppearance", true, false).text.contains("异瞳")
		and note.text.contains("奶糖传下好喂养") and not note.get_global_rect().intersects(
			profile.find_child("FeedCat", true, false).get_global_rect()), "The kitten's lineage and look remain readable on the profile")
	await _tap(profile.get_node("BackToList"))
	await _tap(main.cat_roster.find_child("CloseRoster", true, false))
	var best := GameState.Adoption.best_offer(GameState, GameState.adoption_board(), baby)
	await _tap(options.get_node("KittenChoice/ViewOffer"))
	_check(main._page == "adoption" and main.feature_title.text == best.family and options.has_node("Candidate%d" % baby.id)
		and GameState.cats.size() == 4, "The birth quote opens the best matching family without giving away the kitten")
	await _close()
	await _open("breed")
	await _action("查看上次出生记录")
	await _action("返回繁育室")
	await _action("奶糖")
	await _action("小白")
	_check(not options.get_node("ConfirmBreeding").disabled and GameState.breeding.is_empty(), "Full houses can breed into a temporary basket")
	await _tap(options.get_node("ConfirmBreeding"))
	_check(not GameState.breeding.is_empty() and GameState.free_cat_spaces() == 0 and GameState.cancel_breeding(),
		"Touch starts breeding at capacity without adding a permanent space")
	await _close()
	await _open("album")
	await _tap(options.get_node("RareAlbum"))
	_check(options.find_children("Rare_*", "Button", true, false).size() == 30, "List all 30 exclusive coats")
	await _tap(options.find_child("Rare_英短", true, false))
	_check(main.feature_title.text == "星雾蓝" and "预览" not in main.feature_body.text, "Open the discovered coat")
	await _action("返回限定图鉴")
	await _tap(options.find_child("Rare_橘猫", true, false))
	_check(main.feature_title.text == "蜜桃汽水" and "预览" in main.feature_body.text
		and not GameState.collected_coats.has("橘猫"), "Viewing the target art does not discover it")
	await _close()
