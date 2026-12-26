extends Node

const REGIONS := preload("res://assets/ui/cat_roster/regions.gd").REGIONS

var checks := 0
var failures := 0


func _ready() -> void:
	# Run a copy of the project with an isolated user:// directory.
	var project_name := String(ProjectSettings.get_setting("application/config/name"))
	if not project_name.begins_with("cat-roster-test-") or OS.get_user_data_dir().get_file() != project_name:
		push_error("Use an isolated cat-roster-test- directory for user://")
		get_tree().quit(2)
		return
	await _run()
	print("GODOT_CAT_ROSTER_ACCEPTANCE checks=", checks, " failures=", failures)
	get_tree().quit(0 if failures == 0 else 2)


func _check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL " + message)
	return condition


func _settle() -> void:
	for frame in 3:
		await get_tree().process_frame


func _touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _press(button: BaseButton, label: String) -> bool:
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
		return _check(false, label + " (button unavailable)")
	var center := button.get_global_rect().get_center()
	var taps := []
	button.pressed.connect(func(): taps.append(true), CONNECT_ONE_SHOT)
	await _touch(center, true)
	await _touch(center, false)
	await _settle()
	return _check(not taps.is_empty(), label)


func _swipe_up(scroll: ScrollContainer) -> void:
	var point := scroll.get_global_rect().get_center() + Vector2(0, 300)
	await _touch(point, true)
	for step in 13:
		var drag := InputEventScreenDrag.new()
		drag.relative = Vector2(6, -30)
		point += drag.relative
		drag.position = point
		drag.velocity = Vector2(180, -900)
		get_viewport().push_input(drag, true)
		await get_tree().process_frame
	await _touch(point, false)
	await _settle()


func _has_coat(container: Control, coat: String) -> bool:
	for image in container.find_children("*", "TextureRect", true, false):
		if image.texture is AtlasTexture and image.texture.region == REGIONS[coat]:
			return true
	return false


func _run() -> void:
	# Use non-sequential IDs and names that don't appear in the sample artwork.
	GameState.cats.assign([
		GameState.make_cat(17, "米糕", "英短", "普通", 1, "好喂养"),
		GameState.make_cat(43, "拿铁", "布偶", "良好", 2, "擅长猫咖"),
		GameState.make_cat(8, "栗子糖", "橘猫", "普通", 1, "亲人")
	])
	GameState.cafe_slots.assign([43, -1, -1])
	GameState.reconcile_cafe_slots()
	GameState.get_cat(17).satiety = 100
	GameState.get_cat(43).satiety = 20
	GameState.get_cat(8).satiety = 48
	GameState.food_stock = 2
	GameState.toy_uses = 1
	GameState.save_game()
	GameState.load_game()

	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await _settle()
	var login := main.login_panel.find_children("*", "Button", true, false)[0] as Button
	if not await _press(login, "Enter the cafe"):
		return
	var nav := main.bottom_nav.get_child(0).get_child(0) as BaseButton
	if not await _press(nav, "Open cats from the first navigation button"):
		return
	var roster := main.get("cat_roster") as Control
	if not _check(is_instance_valid(roster) and roster.is_visible_in_tree(), "Roster opens above the cafe"):
		return
	for cat in GameState.cats:
		var row := roster.find_child("CatRow%d" % cat.id, true, false) as BaseButton
		if not _check(is_instance_valid(row), "Show owned cat %s, including working cats" % cat.name):
			return
		var title := row.find_child("CatName", true, false) as Label
		_check(is_instance_valid(title) and title.text == cat.name, "Read %s from the save" % cat.name)

	_check(_has_coat(roster.find_child("CatRow8", true, false), "orange"), "Show an orange cat on the matching row")
	if not await _press(roster.find_child("PrevCat", true, false), "Wrap from the first cat to the last"):
		return
	_check(_has_coat(roster.find_child("OpenProfile", true, false), "orange"), "Show the selected cat in the window")
	if not await _press(roster.find_child("NextCat", true, false), "Wrap back to the first cat"):
		return
	_check(_has_coat(roster.find_child("OpenProfile", true, false), "brit"), "Restore the initial window portrait")
	if not await _press(roster.find_child("CatRow8", true, false), "Open the selected cat"):
		return
	var profile := roster.find_child("Profile", true, false) as Control
	if not _check(is_instance_valid(profile) and profile.is_visible_in_tree(), "Display the cat profile"):
		return
	_check(_has_coat(profile, "orange"), "Keep the orange cat in its profile")
	if not await _press(roster.find_child("PrevCat", true, false), "Show the previous profile"):
		return
	_check(_has_coat(profile, "rag"), "Profile arrows update the coat before care")
	if not await _press(roster.find_child("NextCat", true, false), "Return to the orange cat"):
		return
	if not await _press(roster.find_child("FeedCat", true, false), "Feed the selected cat"):
		return
	_check(GameState.get_cat(8).satiety == 68 and GameState.food_stock == 1, "One meal feeds the selected cat")
	if not await _press(roster.find_child("PlayCat", true, false), "Play with the selected cat"):
		return
	var selected := GameState.get_cat(8)
	_check(selected.mood == 87 and selected.bond == 6 and GameState.toy_uses == 0, "Play consumes one toy use and raises mood and bond")
	if not await _press(roster.find_child("BackToList", true, false), "Return to the list"):
		return

	GameState.cafe_pending = 137
	var coins := GameState.coins
	if not await _press(roster.find_child("FeedAll", true, false), "Feed all while the cafe is visible"):
		return
	_check(GameState.food_stock == 0 and GameState.get_cat(43).satiety == 40 and selected.satiety == 68, "The last meal goes to the hungriest cat")
	_check(GameState.cafe_pending == 137 and GameState.coins == coins, "Feeding never collects cafe income")
	var meals := int(GameState.tasks.daily_feed)
	if not await _press(roster.find_child("FeedAll", true, false), "Try feeding with no food"):
		return
	_check(GameState.food_stock == 0 and GameState.tasks.daily_feed == meals and GameState.get_cat(43).satiety == 40, "An empty pantry gives no free meals or task credit")
	if not await _press(roster.find_child("CloseRoster", true, false), "Close the roster"):
		return
	_check(not is_instance_valid(roster) or not roster.is_visible_in_tree(), "Closing dismisses the roster")

	main.switch_scene("house")
	GameState.house_level = 8
	for id in range(100, 109):
		var extra := GameState.make_cat(id, "团子%d" % id, "英短", "良好", 2, "亲人")
		extra.satiety = 100
		GameState.cats.append(extra)
	GameState.get_cat(108).breed = "奶牛猫"
	GameState.get_cat(108).name = "一只特别长名字的猫"
	GameState.get_cat(108).quality = "传说"
	GameState.get_cat(108).dispatching = true
	GameState.get_cat(108).sick = true
	GameState.food_stock = 5
	await _settle()
	if not await _press(nav, "Reopen from the cattery after acquiring cats"):
		return
	roster = main.get("cat_roster") as Control
	var scroll := roster.find_child("CatScroll", true, false) as ScrollContainer
	if not _check(is_instance_valid(scroll) and scroll.is_visible_in_tree(), "Display a scrollable roster"):
		return
	var scene_position: Vector2 = main.art_scene.position
	await _swipe_up(scroll)
	_check(main.art_scene.position == scene_position, "A diagonal swipe in the roster leaves the background in place")
	if not _check(scroll.scroll_vertical > 0 and not profile.is_visible_in_tree(), "Swiping a row scrolls without opening a profile"):
		return
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await _settle()
	var offset := scroll.scroll_vertical
	var last := scroll.find_child("CatRow108", true, false) as BaseButton
	if not await _press(last, "Open the last acquired cat"):
		return
	_check(_has_coat(last, "tux") and _has_coat(profile, "tux"), "Show the black-and-white coat on both the row and profile")
	var title := last.find_child("CatName", true, false) as Label
	var labels := profile.find_children("*", "Label", true, false).map(func(node): return node.text)
	_check(title.text.ends_with("…") and labels.has("一只特别长名字的猫 · 奶牛猫"), "Shorten long names on the card only")
	_check(labels.has("生病待治") and labels.has("派遣中"), "Preserve concurrent states in the profile")
	if not await _press(roster.find_child("BackToList", true, false), "Return to the lower part of the roster"):
		return
	_check(offset > 0 and scroll.scroll_vertical == offset and scroll.is_visible_in_tree(), "Preserve the scroll position across profile navigation")
	if not await _press(roster.find_child("FeedAll", true, false), "Feed with spare food"):
		return
	_check(GameState.food_stock == 3 and GameState.get_cat(17).bond == 0, "Full cats consume no food and gain no bond")
	_check(GameState.get_cat(43).satiety == 60 and selected.satiety == 88, "Each hungry cat gets exactly one serving")
	for cat in GameState.cats:
		cat.satiety = 100
	main.refresh_ui()
	meals = int(GameState.tasks.daily_feed)
	if not await _press(roster.find_child("FeedAll", true, false), "Try feeding a completely full roster"):
		return
	_check(GameState.food_stock == 3 and GameState.tasks.daily_feed == meals, "A full roster consumes no food and earns no task credit")
