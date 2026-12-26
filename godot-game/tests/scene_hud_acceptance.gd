extends Node

const SHARED := ["manager", "event", "bag", "album", "decor", "breed", "task", "shop"]
const CAFE := ["shift", "menu", "promo", "report", "cafe"]
const HOUSE := ["clinic", "dispatch", "market", "clean", "house"]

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
	await _tap(buttons[key])
	var icon := main._feature_icon.get_child(0) as TextureRect if main._feature_icon.get_child_count() else null
	return _check(main.feature_panel.is_visible_in_tree() and main._page == key and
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
	_check(main.room_cats.is_visible_in_tree() and _room_ids() == ([2] if cafe else [1, 3]),
		"Only show the cats present in " + room)
	_check(buttons.switch.get_node("Go").text == ("去猫舍" if cafe else "去猫咖"), "Show destination in " + room)
	var visible_keys := SHARED + ["switch", "cats"] + (CAFE + ["income"] if cafe else HOUSE + ["care"])
	var hidden_keys := HOUSE + ["care"] if cafe else CAFE + ["income"]
	for key in visible_keys:
		var button: BaseButton = buttons[key]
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
	await _tap(left)
	_check(not buttons.event.visible and buttons.shift.visible, "Collapse only the shared shortcuts")
	await _tap(right)
	_check(not buttons.shift.visible and buttons.income.visible and buttons.shop.visible, "Keep quick actions when folded")
	await _tap(buttons.switch)
	_check(main.scene_mode == "house" and not buttons.clinic.visible and not buttons.event.visible,
		"Retain folded sides on entering the cattery")
	await _tap(right)
	_check(buttons.clinic.visible and not buttons.shift.visible and not buttons.event.visible, "Expand only the cattery shortcuts")
	await _tap(left)
	_check(buttons.event.visible and buttons.clinic.visible, "Restore both sides")


func _pan() -> void:
	var start := get_viewport().get_visible_rect().get_center()
	var background: Vector2 = main.art_scene.position
	var shared: Vector2 = buttons.event.global_position
	var shortcut: Vector2 = buttons.report.global_position
	await _drag(start, Vector2(120, 0))
	_check(main.art_scene.position.x > background.x and buttons.event.global_position == shared and
		buttons.report.global_position == shortcut, "Pan the background while keeping both sets of buttons fixed")
	var anchor := start - Vector2(100, 0)
	await _touch(anchor, true)
	await _drag(start, Vector2(100, 0), 1)
	_check(main.art_zoom > 1.0 and buttons.report.global_position == shortcut, "Pinch only zooms the panorama")
	await _drag(start, Vector2(-75, 0), 1)
	await _touch(anchor, false)
	_check(main.art_zoom == 1.0 and main.art_scene.get_global_rect().encloses(get_viewport().get_visible_rect()),
		"Pinching inward never exposes the scene edges")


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
	await _tap(main.feature_actions.get_child(0))
	_check(GameState.food_stock == 0 and GameState.get_cat(1).satiety == 65, "Feed from today's care")
	_check(not hint.visible and GameState.cafe_pending == 63, "Clear care badge and leave income untouched")
	await _close()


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


func _shift() -> void:
	if not await _open("shift"):
		return
	await _tap(main.feature_actions.get_child(1))
	await _tap(main.feature_actions.get_child(1))
	_check(GameState.cafe_slots[1] == 1 and _room_ids() == [1, 2], "Show newly assigned cat in the cafe")
	await _close()
	await _tap(buttons.switch)
	_check(_room_ids() == [3], "No duplicate cat left at home")
	await _tap(buttons.switch)
	if not await _open("shift"):
		return
	await _tap(main.feature_actions.get_child(1))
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
	GameState.room_cleanliness = 12
	GameState.get_cat(1).sick = true
	main.refresh_ui()
	_check(buttons.event.get_node("Hint").visible and buttons.task.get_node("Hint").visible
		and buttons.clean.get_node("Hint").visible and buttons.clinic.get_node("Hint").visible,
		"Show outstanding events, rewards, low cleanliness and untreated illness")
	var coins := GameState.coins
	var reputation := GameState.reputation
	await _open("event")
	await _action("接受")
	await _close()
	_check(GameState.coins == coins + 45 and not buttons.event.get_node("Hint").visible,
		"Collect an event once and clear its reminder")
	await _open("task")
	await _action("领取奖励")
	_check(GameState.coins == coins + 95 and GameState.reputation == reputation + 1
		and not buttons.task.get_node("Hint").visible and main.feature_actions.get_child(1).disabled,
		"Claim a daily reward once and clear its reminder")
	await _close()
	coins = GameState.coins
	var cost := GameState.cleaning_cost()
	await _open("clean")
	await _action("清洁至")
	_check(GameState.coins == coins - cost and GameState.room_cleanliness == 100
		and not buttons.clean.get_node("Hint").visible, "Cleaning charges the displayed cost and clears its reminder")
	await _close()
	await _open("clinic")
	await _action("送治")
	_check(GameState.get_cat(1).treatment and _room_ids() == [3] and not buttons.clinic.get_node("Hint").visible,
		"Admitting a cat clears its reminder and removes it from the floor")
	await _action("免费加速")
	_check(not GameState.get_cat(1).sick and _room_ids() == [1, 3], "Return a recovered cat to the floor")
	GameState.coins = 2000
	await _action("增设")
	_check(GameState.coins == 1450 and GameState.treatment_capacity() == 4 and GameState.house_level == 1,
		"Adding a bed increases actual capacity without changing the cattery level")
	await _close()
	await _open("breed")
	await _action("奶糖")
	_check(main._scroll.get_global_rect().encloses(main.feature_actions.get_child(3).get_global_rect()),
		"Keep all three starter cats visible after the first selection")
	await _action("橘宝")
	await _action("确认繁育")
	_check(not GameState.breeding.is_empty() and buttons.breed.get_node("Hint").visible,
		"Show countdown after confirming both parents")
	await _action("取消本次繁育")
	_check(GameState.breeding.is_empty() and not buttons.breed.get_node("Hint").visible,
		"Cancel breeding and clear the countdown")
	await _close()
	await _open("dispatch")
	await _action("街区宣传")
	_check(main.feature_actions.get_child(0).disabled, "No cats selected on a new trip")
	await _action("奶糖")
	await _action("确认派遣")
	_check(GameState.dispatches.size() == 1 and _room_ids() == [3], "Send only the selected cat")
	await _close()
	for job in GameState.dispatches:
		job.finish = 0
	coins = GameState.coins
	main._process(1.0)
	_check(buttons.dispatch.get_node("Hint").visible and GameState.coins == coins + 80 and _room_ids() == [1, 3],
		"Return the cat with its reward and mark the trip complete")
	await _open("dispatch")
	_check(not buttons.dispatch.get_node("Hint").visible, "Opening dispatch clears the completion badge")
	await _close()


func _run() -> void:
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
	await _shift()
	await _pan()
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
	await _close()
