extends Node

const REGIONS := preload("res://assets/ui/cat_roster/regions.gd").REGIONS
const CafeEconomy := preload("res://scripts/cafe_economy.gd")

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


func _mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = point
	event.pressed = down
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _swipe(point: Vector2, distance: Vector2, mouse := false) -> void:
	if mouse:
		await _mouse(point, true)
	else:
		await _touch(point, true)
	for step in 4:
		var drag = InputEventMouseMotion.new() if mouse else InputEventScreenDrag.new()
		if mouse:
			drag.button_mask = MOUSE_BUTTON_MASK_LEFT
		drag.relative = distance / 4
		point += distance / 4
		drag.position = point
		get_viewport().push_input(drag, true)
		await get_tree().process_frame
	if mouse:
		await _mouse(point, false)
	else:
		await _touch(point, false)
	await get_tree().process_frame


func _has_coat(container: Control, coat: String) -> bool:
	for image in container.find_children("*", "TextureRect", true, false):
		if image.texture is AtlasTexture and image.texture.region == REGIONS[coat]:
			return true
	return false


func _check_attraction(profile: Control, cat: Dictionary) -> void:
	var badge := profile.find_child("CafeAttraction", true, false) as Label
	_check(is_instance_valid(badge) and badge.is_visible_in_tree() and
		badge.text == "猫咖吸引力  %s" % CafeEconomy.attraction_text(cat),
		"Show the selected cat's cafe attraction in the profile for %s" % cat.name)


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
	GameState.coins = CafeEconomy.upgrade_cost(GameState.get_cat(8))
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
	if not await _press(roster.find_child("CatRow8", true, false), "Select the orange cat"):
		return
	var profile := roster.find_child("Profile", true, false) as Control
	var portrait := roster.find_child("OpenProfile", true, false) as BaseButton
	_check(not profile.is_visible_in_tree() and _has_coat(portrait, "orange"), "Avatar only switches the window portrait")
	var window_center := portrait.get_global_rect().get_center()
	await _swipe(window_center, Vector2(-120, 6))
	_check(not profile.visible and _has_coat(portrait, "brit"), "Swiping left on the portrait wraps around without opening a profile")
	await _swipe(window_center, Vector2(125, 10), true)
	_check(not profile.visible and _has_coat(portrait, "orange"), "Dragging right with a mouse selects the previous cat")
	await _swipe(window_center, Vector2(25, -95))
	_check(not profile.visible and _has_coat(portrait, "orange"), "Vertical drags are neither taps nor horizontal swipes")
	await _swipe(Vector2(205, 947), Vector2(34, 0))
	_check(GameState.food_stock == 2 and _has_coat(portrait, "orange"), "A short drag across the feed button neither feeds nor switches cats")
	if not await _press(roster.find_child("FeedCat", true, false), "Feed directly from the window"):
		return
	_check(GameState.get_cat(8).satiety == 68 and GameState.food_stock == 1, "One meal feeds the selected cat")
	_check(not profile.visible and "饱腹 +20" in roster.find_child("CareFeedback", true, false).text, "Show actual meal gains on the same page")
	if not await _press(roster.find_child("PlayCat", true, false), "Play directly from the window"):
		return
	var selected := GameState.get_cat(8)
	_check(selected.mood == 87 and selected.bond == 6 and GameState.toy_uses == 0, "Play consumes one toy use and raises mood and bond")
	_check(not profile.visible and "心情 +12" in roster.find_child("CareFeedback", true, false).text, "Stay at the window after playing")
	if not await _press(roster.find_child("ViewRecord", true, false), "Open the separate record from the window"):
		return
	if not _check(is_instance_valid(profile) and profile.is_visible_in_tree(), "Display the cat profile"):
		return
	_check(_has_coat(profile, "orange"), "Keep the orange cat in its profile")
	_check_attraction(profile, selected)
	var next_value := CafeEconomy.attraction_text(selected, 1)
	_check(profile.find_child("NextAttraction", true, false).text.ends_with(next_value),
		"Preview the selected cat's next attraction before spending")
	var balance := GameState.coins
	_check(selected.level == 1, "Feeding and play do not upgrade a cat")
	if not await _press(profile.find_child("UpgradeCat", true, false), "Upgrade this cat immediately"):
		return
	_check(GameState.coins == 0 and selected.level == 2 and GameState.get_cat(43).level == 1
		and profile.find_child("CatLevel", true, false).text == "Lv.2",
		"Charge the displayed price once without a second confirmation")
	_check_attraction(profile, selected)
	_check(CafeEconomy.attraction_text(selected) == next_value, "Match the preview after a fractional attraction gain")
	if not await _press(profile.find_child("UpgradeCat", true, false), "Try to upgrade with an empty wallet"):
		return
	_check(GameState.coins == 0 and selected.level == 2 and "金币不足" in roster.find_child("CareFeedback", true, false).text,
		"Give feedback without upgrading or overspending")
	await _swipe(Vector2(318, 658), Vector2(113, 12))
	_check(profile.visible and _has_coat(profile, "rag"), "Swipe right across the profile to view the previous cat")
	_check_attraction(profile, GameState.get_cat(43))
	await _swipe(portrait.get_global_rect().get_center(), Vector2(-110, -10))
	_check(profile.visible and _has_coat(profile, "orange"), "Swipe left across the profile portrait to return to the orange cat")
	if not await _press(roster.find_child("PrevCat", true, false), "Show the previous profile"):
		return
	_check(_has_coat(profile, "rag"), "Profile arrows update the coat before care")
	if not await _press(roster.find_child("NextCat", true, false), "Return to the orange cat"):
		return
	if not await _press(roster.find_child("PlayCat", true, false), "Try playing from the record without toys"):
		return
	_check(profile.visible and selected.mood == 87 and GameState.toy_uses == 0, "No free play in the record")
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
	GameState.get_cat(108).level = CafeEconomy.MAX_LEVEL
	GameState.get_cat(108).dispatching = true
	GameState.get_cat(108).sick = true
	GameState.food_stock = 5
	await _settle()
	if not await _press(nav, "Reopen from the cattery after acquiring cats"):
		return
	roster = main.get("cat_roster") as Control
	var scroll := roster.find_child("CatScroll", true, false) as Control
	if not _check(is_instance_valid(scroll) and scroll.is_visible_in_tree(), "Display a scrollable roster"):
		return
	var scene_position: Vector2 = main.art_scene.position
	var first := scroll.find_child("CatRow17", true, false) as BaseButton
	var last := scroll.find_child("CatRow108", true, false) as BaseButton
	var initial_x := first.global_position.x
	_check(first.global_position.y == last.global_position.y and last.global_position.x > scroll.size.x, "All twelve avatars share one horizontal shelf")
	await _swipe(Vector2(530, 1075), Vector2(-320, 36))
	_check(main.art_scene.position == scene_position, "A diagonal swipe in the roster leaves the background in place")
	if not _check(first.global_position.x < initial_x and not profile.visible and _has_coat(portrait, "brit"), "Swiping avatars scrolls without selecting or opening a profile"):
		return
	await _swipe(Vector2(670, 1070), Vector2(-630, 0), true)
	_check(scroll.get_global_rect().encloses(last.get_global_rect()), "A mouse drag exposes the last cat")
	await _swipe(Vector2(180, 1075), Vector2(245, 0))
	_check(last.global_position.x >= scroll.size.x, "The avatar shelf also scrolls to the right")
	await _swipe(window_center, Vector2(126, -4))
	_check(_has_coat(portrait, "tux") and scroll.get_global_rect().encloses(last.get_global_rect()), "The matching avatar follows a portrait swipe to the end")
	await _swipe(window_center, Vector2(-120, 9))
	_check(first.global_position.x == initial_x and not profile.visible, "Swiping past the last cat brings the first avatar back")
	await _swipe(Vector2(620, 1082), Vector2(-555, 0))
	await _swipe(Vector2(630, 1085), Vector2(-500, 0))
	var offset := last.global_position.x
	if not await _press(last, "Select the last acquired cat"):
		return
	_check(not profile.visible and _has_coat(portrait, "tux"), "Selecting the last avatar stays in the roster")
	if not await _press(portrait, "Open the selected cat from the portrait"):
		return
	_check(_has_coat(last, "tux") and _has_coat(profile, "tux"), "Show the black-and-white coat on both the row and profile")
	var title := last.find_child("CatName", true, false) as Label
	var labels := profile.find_children("*", "Label", true, false).map(func(node): return node.text)
	_check(title.text.ends_with("…") and labels.has("一只特别长名字的猫 · 奶牛猫"), "Shorten long names on the card only")
	_check(labels.has("生病待治") and labels.has("派遣中"), "Preserve concurrent states in the profile")
	_check_attraction(profile, GameState.get_cat(108))
	_check(profile.find_child("UpgradeCat", true, false) == null and profile.find_child("MaxLevel", true, false) != null,
		"Show the cap instead of a purchase action on a fully leveled cat")
	if not await _press(roster.find_child("BackToList", true, false), "Return to the right end of the roster"):
		return
	_check(last.global_position.x == offset and scroll.is_visible_in_tree(), "Preserve the scroll position across profile navigation")
	_check(_has_coat(portrait, "tux"), "Keep the active cat on return")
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
	GameState.get_cat(108).satiety = 95
	if not await _press(roster.find_child("FeedCat", true, false), "Feed when five points short of full"):
		return
	_check("饱腹 +5" in roster.find_child("CareFeedback", true, false).text and GameState.get_cat(108).satiety == 100, "Show capped gains")

	GameState.cats.assign([GameState.get_cat(108)])
	roster.refresh()
	await _swipe(window_center, Vector2(-115, 0))
	_check(not profile.visible and _has_coat(portrait, "tux"), "A swipe with one cat does not accidentally open the record")
	_check(not roster.find_child("NextCat", true, false).visible and not roster.find_child("PrevCat", true, false).visible, "Single-cat navigation hides both arrows")
	if not await _press(portrait, "A tap still opens the only cat's record"):
		return
	GameState.cats.clear()
	roster.refresh()
	await _swipe(window_center, Vector2(115, 0))
	_check(not profile.visible and not portrait.visible and not roster.find_child("FeedCat", true, false).is_visible_in_tree(), "An empty roster drops the previous profile and ignores swipes")
	roster.hide()
	main.set_process(false)
	await _expanded_breeds(main)


func _expanded_breeds(main) -> void:
	GameState.reconcile_cafe_slots()
	GameState.house_level = 1
	GameState.coins = 1000
	main.open_action("market")
	await _settle()
	var seen := {}
	for batch in 3:
		if batch > 0:
			if not await _press(main.feature_actions.get_child(0), "Refresh the market with coins"):
				return
		var offered := []
		for offer in GameState.market_cats:
			offered.append(offer.breed)
			seen[offer.breed] = true
		_check(offered.size() == 6 and offered.all(func(b): return GameState.breed_tier(b) <= GameState.house_level),
			"Six market offers stay within the cattery's unlocked tier")
		_check(GameState.market_cats.all(func(offer): return offer.tier == 1), "Market tiers respect a level-one cattery")
	_check(seen.size() <= 6 and seen.keys().all(func(b): return GameState.breed_tier(b) == 1),
		"Level-one market only offers canonical tier-one breeds")
	_check(GameState.coins == 700, "One free refresh followed by 100 and 200 coins")
	var rescue := main.feature_actions.get_child(2) as Button
	var rescue_preview := rescue.text
	if not await _press(rescue, "Adopt the day's stray after refreshing the market"):
		return
	var stray := GameState.cats.front() as Dictionary
	_check(rescue_preview.ends_with("吸引力 %s" % CafeEconomy.attraction_text(stray)), "Keep the displayed stray attraction after adoption")
	_check(GameState.BREEDS.has(stray.breed) and stray.health == 45 and stray.satiety == 25 and stray.mood == 30
		and GameState.coins == 700, "Rescue stays free and brings home a cat that needs care")
	_check(not main.feature_actions.get_children().any(func(node): return node is Button and node.text.contains("免费领养")),
		"Adoption removes the daily rescue offer")
	var bought: String = GameState.market_cats[0].breed
	if not _check(GameState.buy_market_cat(0), "Buy the first market cat"):
		return
	GameState.load_game()
	_check(GameState.cats.size() == 2 and GameState.cats[1].breed == bought and GameState.market_cats.size() == 5,
		"The purchased breed and remaining offers persist through reload")
	GameState.house_level = 3
	GameState.coins = 2000
	var has_tier_three := false
	for batch in 3:
		GameState.refresh_market(batch == 0)
		has_tier_three = has_tier_three or GameState.market_cats.any(func(offer): return offer.tier == 3)
		_check(GameState.market_cats.all(func(offer): return offer.tier == GameState.breed_tier(offer.breed)),
			"Market offer tier always matches its breed")
	_check(has_tier_three, "A full deck at level three includes tier-three breeds")
	await _legacy_market(main)
	GameState.cats.assign([
		GameState.make_cat(20, "雪团", "临清狮子猫", "普通", 1, "亲人"),
		GameState.make_cat(21, "星星", "孟加拉豹猫", "普通", 1, "亲人")
	])
	if not _check(GameState.start_breeding(20, 21), "New breeds can start breeding"):
		return
	GameState.breeding.finish = 0
	_check(GameState.process_breeding() and GameState.cats.back().breed in ["临清狮子猫", "孟加拉豹猫"],
		"A kitten inherits a parent's breed")
	main.open_action("album")
	await _settle()
	var tier_headers := []
	var grids := []
	for child in main.feature_actions.get_children():
		if child is Label and child.text.contains("阶猫咪"):
			tier_headers.append(child.text)
		if child is GridContainer:
			grids.append(child)
	_check(tier_headers.size() == 3 and tier_headers[0].begins_with("1 阶") and tier_headers[1].begins_with("2 阶")
		and tier_headers[2].begins_with("3 阶") and grids.size() == 3,
		"The album groups breeds into ordered tier sections")
	_check(main.feature_body.text.contains("2 / 13"),
		"The album shows thirteen breeds and counts each owned breed only once")


func _legacy_market(main) -> void:
	# Saved before star ranks and individual attraction were added.
	GameState.market_cats.assign([
		{"id": 100, "name": "云朵", "breed": "银渐层", "quality": 2, "tier": 1,
			"price": 180, "traits": ["亲人", "好喂养"]},
		{"id": 101, "name": "小麦", "breed": "英短", "quality": 1, "price": 260}
	])
	GameState.save_game()
	GameState.load_game()
	var balance := GameState.coins
	var refreshes := GameState.market_refreshes
	main.open_action("market")
	await _settle()
	var offers: Array = main.feature_actions.get_children().filter(func(child): return child is Button and "吸引力" in child.text)
	if not _check(offers.size() == 2 and GameState.market_cats.size() == 2 and GameState.coins == balance
			and GameState.market_refreshes == refreshes, "Open both old market offers without paying or refreshing"):
		return
	var preview := GameState.market_preview(GameState.market_cats[0])
	_check(preview.tier == 2 and preview.traits.has("好喂养") and preview.trait_ranks.size() == preview.traits.size()
		and offers[0].text.ends_with("吸引力 %s" % CafeEconomy.attraction_text(preview)), "Repair old offers without losing existing tags")
	if not await _press(offers[0], "Buy a restored market offer"):
		return
	GameState.load_game()
	var cat: Dictionary = GameState.cats.back()
	_check(GameState.coins == balance - 180 and GameState.market_cats.size() == 1 and cat.name == preview.name
		and cat.traits == preview.traits and cat.trait_ranks == preview.trait_ranks
		and is_equal_approx(cat.attraction_roll, preview.attraction_roll), "Persist exactly the cat previewed and charge once")
