extends Node

const Roster := preload("res://scripts/cat_roster.gd")
const CatVariant := preload("res://scripts/cat_variant.gd")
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


func _matches_portrait(texture: Texture2D, breed: String, rank: int) -> bool:
	var portrait := texture as AtlasTexture
	if portrait == null or portrait.atlas == null:
		return false
	var tier := GameState.breed_tier(breed)
	var row := GameState.breeds_at_tier(tier).find(breed)
	return row >= 0 and portrait.region == Rect2((rank - 1) * 384, row * 384, 384, 384) \
		and portrait.atlas.resource_path == "res://assets/ui/cat_roster/profiles/profile-%d.png" % (tier - 1) \
		and portrait.atlas.get_size() == Vector2(1920, 2688) and portrait.filter_clip


func _has_coat(container: Control, breed: String, rank := 1) -> bool:
	for image in container.find_children("*", "TextureRect", true, false):
		var still: Texture2D = image.neutral if image is Roster.Portrait else image.texture
		if _matches_portrait(still, breed, rank):
			return true
	return false


func _check_portraits() -> void:
	var portrait := Roster.Portrait
	for tick in 32:
		var slot := 7 if tick == 24 else tick % 8 - 1
		_check(portrait.pose_at(tick / 8.0) == slot and portrait.pose_at((tick + .999) / 8.0) == slot,
			"Every pose lasts 125ms with one blink in four seconds at tick %d" % tick)
	for breed in GameState.BREEDS:
		for rank in range(1, 6):
			var cat := {"breed": breed, "quality": GameState.quality_name(rank)}
			var still := Roster.portrait_for(cat)
			_check(_matches_portrait(still, breed, rank), "Portrait for %s %s" % [breed, cat.quality])
			var coat := int(Roster.coat_for(cat))
			_check(ResourceLoader.exists("res://assets/ui/cat_roster/idle/idle-%d.png" % coat)
				and CatVariant.IDLE_EYES[coat].size() == 8 and CatVariant.IDLE_EYES[coat][7] == Vector2(-1, -1),
				"Matching standing poses with closed eyelids for coat %d" % coat)
			for value in [rank, float(rank), str(rank)]:
				_check(Roster.coat_for({"breed": breed, "quality": value}) == Roster.coat_for(cat),
					"Market and owned portraits agree for %s %s" % [breed, cat.quality])
	_check(Roster.coat_for({"breed": "蓝猫"}) == "0" and Roster.coat_for({"breed": "奶牛", "quality": 5}) == "54",
		"Legacy breed names and missing quality use canonical portrait slots")
	for id in 4:
		_check(Roster.coat_for({"id": id}) == ["10", "50", "0", "5"][id], "Preserve legacy unnamed coat %d" % id)
	var kitten := {"breed": "金吉拉", "quality": "传说", "coat_variant": "月桂金", "odd_eyes": true}
	var special := Roster.portrait_for(kitten) as CatVariant
	_check(special != null and _matches_portrait(special.base, "金吉拉", 5)
		and special.rare == Color("eac455") and special.eye_region == Rect2(768, 2560, 192, 128)
		and Rect2(0, 0, 384, 384).encloses(special.eye_area),
		"Breeding overlays use the same breed and quality cell, including the final page")
	var standing := Roster.Portrait.new()
	add_child(standing)
	standing.setup(149, special.rare, 0)
	standing._process(.25)
	var turned := standing.texture as CatVariant
	_check(turned != null and turned.eye_region == Rect2(384, 768, 192, 128)
		and turned.eye_area.position == CatVariant.IDLE_EYES[149][1] and turned.rare_offset == Vector2(0, 384)
		and turned.rare == special.rare, "Idle portrait keeps both breeding layers aligned when turning")
	standing._process(.5)
	turned = standing.texture as CatVariant
	_check(turned.base.region == Rect2(384, 896, 384, 384) and turned.eye_region == Rect2(384, 1664, 192, 128)
		and turned.eye_area.position == CatVariant.IDLE_EYES[149][5], "Row two has its own coat and eye offsets")
	standing._process(2.25)
	_check((standing.texture as CatVariant).eye_region == Rect2(), "Blink hides even mismatched irises")
	standing._process(1.0)
	_check(standing.texture == standing.neutral, "Loop returns to the sharp neutral portrait")
	standing.queue_free()


func _check_attraction(profile: Control, cat: Dictionary) -> void:
	var badge := profile.find_child("CafeAttraction", true, false) as Label
	_check(is_instance_valid(badge) and badge.is_visible_in_tree() and
		badge.text == "猫咖吸引力  %s" % CafeEconomy.attraction_text(cat),
		"Show the selected cat's cafe attraction in the profile for %s" % cat.name)


func _check_trait_chips(roster: Control, profile: Control, cat: Dictionary) -> void:
	var saved := [cat.traits, cat.trait_ranks, cat.dispatching]
	var traits := ["擅长猫咖", "擅长繁育", "擅长派遣", "爱撒娇", "好喂养", "爱干净"]
	cat.trait_ranks = {"擅长猫咖": 5, "擅长繁育": 4, "擅长派遣": 3, "爱撒娇": 2, "好喂养": 1, "爱干净": 4}
	cat.dispatching = true
	for count in range(3, 7):
		cat.traits = traits.slice(0, count)
		roster.refresh()
		var group := profile.find_child("PersonalityTags", true, false) as Control
		if not _check(group != null and group.get_child_count() == count,
				"Draw one profile chip for each of %d traits" % count):
			continue
		var rects := []
		var colors := {}
		var readable := true
		for i in count:
			var target := group.get_child(i) as Button
			var chip := target.get_node("Caption") as Label
			var tag: String = cat.traits[i]
			var rank: int = cat.trait_ranks[tag]
			var style := chip.get_theme_stylebox("normal") as StyleBoxFlat
			var width := chip.get_theme_font("font").get_string_size(chip.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				chip.get_theme_font_size("font_size")).x
			readable = readable and style != null and chip.text == "%s  %d★" % [tag, rank] \
				and width <= chip.size.x - 8 and group.get_global_rect().encloses(chip.get_global_rect()) \
				and chip.mouse_filter == Control.MOUSE_FILTER_IGNORE and target.mouse_filter == Control.MOUSE_FILTER_STOP
			for other in rects:
				readable = readable and not target.get_rect().intersects(other)
			rects.append(target.get_rect())
			if style:
				colors[style.bg_color] = true
		_check(readable and colors.size() == mini(count, 5), "Keep trait names, stars and distinct fills readable at %d chips" % count)
	_check(profile.get_node("SellCat").disabled, "Disable selling during dispatch")
	var tip := roster.get_node("CloseTraitTip") as Button
	var group := profile.find_child("PersonalityTags", true, false)
	for i in 6:
		await _press(group.get_child(i), "Tap ranked trait %d" % i)
		_check(tip.visible and tip.get_node("TraitTitle").text.contains(traits[i]), "Show the correct trait")
		var text := tip.find_children("*", "Label", true, false).map(func(label): return label.text)
		if i == 0:
			_check("猫咖基础吸引力  +15%" in text and "基础互动收入  +30%" in text, "Show actual five-star cafe percentages")
		elif i == 1:
			_check("限定色概率提高 4 个百分点" in text, "Show the breeding bonus as percentage points")
		elif i == 2:
			_check("这只猫在所有派遣路线的金币  +15%" in text, "Show dispatch effects per cat")
		elif i == 3:
			_check("这只猫在广告拍摄的金币  +6%" in text, "Show the applicable route")
		elif i == 4:
			_check("当前星级没有数值加成" in text and "同名标签达到 3★ 时，基础吸引力 +1%" in text, "Explain the three-star threshold")
		elif i == 5:
			_check("猫咖基础吸引力  +1%" in text, "Show the active bonus after the threshold")
		await _press(tip, "Dismiss the trait without touching underlying actions")
	cat.traits = saved[0]
	cat.trait_ranks = saved[1]
	cat.dispatching = saved[2]
	roster.refresh()


func _check_care_effects(roster: Control, profile: Control, cat: Dictionary) -> void:
	var tip := roster.get_node("CloseTraitTip") as Button
	var cash := GameState.coins
	var titles := ["饱腹 %d   ·   互动效率 %d%%" % [cat.satiety, CafeEconomy.efficiency(cat)],
		"健康 %d   ·   吸引力 100%%" % cat.health,
		"心情 %d   ·   互动小费 %+d%%" % [cat.mood, CafeEconomy.tip_bonus(cat)],
		"亲密 %d   ·   基础互动收入 +%d%%" % [cat.bond, CafeEconomy.bond_fee(cat)]]
	for i in 4:
		await _press(profile.find_child("CareInfo%d" % i, true, false), "Inspect care gauge %d" % i)
		var captions := tip.find_children("*", "Label", true, false).map(func(node): return node.text)
		_check(tip.visible and captions.has(titles[i]) and captions.has("派遣金币 +5%")
			and captions.has("基础吸引力 +5%"), "Show the current care value, effects and bond milestones")
		await _press(tip, "Dismiss care effects")
	await _press(profile.find_child("CareEffects", true, false), "Open care effects from the profile footer")
	_check(tip.visible and GameState.coins == cash and CafeEconomy.level(cat) == 1,
		"Inspecting the care footer never upgrades the cat")
	await _press(tip, "Close care effects from the footer")


func _check_supplies(roster: Control, cat: Dictionary) -> void:
	cat.satiety = 50
	cat.mood = 45
	GameState.premium_food = 1
	GameState.premium_toys = 1
	GameState.toy_uses = 0
	roster.refresh()
	var tip := roster.get_node("CloseTraitTip") as Button
	var food := GameState.food_stock
	var meals := int(GameState.tasks.daily_feed)
	var plays := int(GameState.tasks.daily_play)
	await _press(roster.find_child("FeedCat", true, false), "Choose between regular and premium food")
	var captions := tip.find_children("*", "Label", true, false).map(func(node): return node.text)
	_check(tip.visible and captions.any(func(line): return "50 → 70" in line)
		and captions.any(func(line): return "50 → 90" in line), "Preview both meals before consuming one")
	await _touch(Vector2(49, 290), true)
	await _touch(Vector2(49, 290), false)
	await _settle()
	_check(not tip.visible and GameState.premium_food == 1 and GameState.food_stock == food and cat.satiety == 50,
		"Dismiss the chooser without consuming a meal")
	await _press(roster.find_child("FeedCat", true, false), "Reopen the food chooser")
	await _press(tip.get_node("UseSupply1"), "Serve premium food")
	_check(not tip.visible and GameState.premium_food == 0 and GameState.food_stock == food
		and GameState.tasks.daily_feed == meals + 1 and cat.satiety == 90 and CafeEconomy.efficiency(cat) == 110,
		"Spend just the chosen meal, gain 40 satiety and count one meal")
	await _press(roster.find_child("PlayCat", true, false), "Choose a premium toy")
	captions = tip.find_children("*", "Label", true, false).map(func(node): return node.text)
	_check(tip.visible and tip.get_node("UseSupply0").disabled and captions.any(func(line): return "48 → 72" in line),
		"Preview the premium toy and disable empty regular stock")
	await _press(tip.get_node("UseSupply1"), "Use the premium toy")
	_check(not tip.visible and GameState.premium_toys == 0 and GameState.toy_uses == 0
		and GameState.tasks.daily_play == plays + 1 and cat.mood == 72, "Spend one premium toy use for 24 mood")


func _check_bond(roster: Control, cat: Dictionary) -> void:
	var tip := roster.get_node("CloseTraitTip") as Button
	cat.bond = 100
	cat.mood = 100
	cat.traits = ["亲人", "擅长派遣", "安静", "活泼", "独立", "好喂养"]
	cat.trait = "亲人"
	cat.trait_ranks = {"亲人": 1, "擅长派遣": 2, "安静": 1, "活泼": 1, "独立": 1, "好喂养": 1}
	GameState.premium_toys = 1
	roster.refresh()
	await _press(roster.find_child("PlayCat", true, false), "Play with a happy cat")
	_check(not tip.visible and GameState.premium_toys == 1, "Skip the toy picker at full mood")
	await _press(roster.find_child("CareInfo3", true, false), "Review bond rewards")
	await _press(tip.get_node("TrainTag"), "Open tag training")
	_check(tip.get_node("ConfirmBond").disabled and tip.has_node("BondChoice5"), "All six options fit before selection")
	await _press(tip.get_node("BondChoice0"), "Preview the first star upgrade")
	_check(cat.trait_ranks["亲人"] == 1, "Preview does not spend training")
	await _press(tip.get_node("ConfirmBond"), "Confirm the selected star")
	_check(cat.trait_ranks["亲人"] == 2 and not tip.visible, "Apply one star")
	await _press(roster.find_child("CareInfo3", true, false), "Reopen bond rewards")
	_check(tip.get_node("TrainTag").disabled, "Claimed training cannot be reused")
	await _press(tip.get_node("Specialize"), "Open personality specialties")
	await _press(tip.get_node("BondChoice1"), "Choose dispatch")
	await _press(tip.get_node("ConfirmBond"), "Confirm the permanent choice")
	_check(cat.get("specialty") == "擅长派遣" and not tip.visible, "Apply the specialty to this cat")


func _check_wish(main, roster, nav: BaseButton) -> void:
	var cat := GameState.get_cat(108)
	cat.sick = false
	cat.dispatching = false
	cat.trait = "亲人"
	cat.mood = 65
	cat.bond = 0
	GameState.toy_uses = 1
	GameState.tasks.wish_wait = 1
	GameState.tasks.wish_cat = 107
	GameState.tick_cat_needs(60)
	roster.hide()
	main.refresh_ui()
	_check(nav.get_node("Hint").visible, "Advertise the wish in My Cats")
	await _press(nav, "Open a wish from the cattery")
	var shelf := roster.find_child("CatScroll", true, false) as Control
	var row := roster.find_child("CatRow108", true, false) as Button
	var wish := roster.find_child("CareWish", true, false) as Label
	_check(row.has_node("WishHeart") and shelf.get_global_rect().encloses(row.get_global_rect())
		and wish != null and wish.text == "想和你玩", "Reveal the requesting cat and mark its avatar on a long shelf")
	await _press(roster.find_child("ViewRecord", true, false), "Inspect the requesting cat")
	wish = roster.find_child("CareWish", true, false) as Label
	_check(wish != null and wish.is_visible_in_tree(), "Keep the request visible in the profile")
	await _press(roster.find_child("PlayCat", true, false), "Fulfil the request from the profile")
	_check(not nav.get_node("Hint").visible and not row.has_node("WishHeart") and cat.bond == 7
		and "心愿达成" in roster.find_child("CareFeedback", true, false).text,
		"Clear wish badges and show the additional bond feedback")
	await _press(roster.find_child("BackToList", true, false), "Return from the fulfilled wish")
	await _press(roster.find_child("CloseRoster", true, false), "Leave the cats page")
	main.open_action("care")
	GameState.tasks.wish_wait = 1
	GameState.tasks.wish_cat = 107
	GameState.tick_cat_needs(60)
	main.house_actions.tick()
	await _settle()
	await _press(main.feature_actions.get_node("CareWish"), "Open the new wish from Today's Care")
	_check(roster.get_node("Profile").visible and roster._current == 108, "Care opens the requesting cat")
	GameState.toy_uses = 1
	await _press(roster.find_child("PlayCat", true, false), "Answer a request reached from care")
	_check(not main.feature_actions.has_node("CareWish") and cat.bond == 14, "Refresh the underlying care panel after a request")
	await _press(roster.find_child("BackToList", true, false), "Back to list after care")
	main._close_page()


func _run() -> void:
	_check_portraits()
	# This fixture exercises the full market and album with a returning player's roster.
	GameState.manager = GameState.Manager.legacy()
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

	var first_row := roster.find_child("CatRow17", true, false) as Control
	GameState.get_cat(17).quality = "臻品"
	roster.refresh()
	_check(_has_coat(first_row, "英短", 4) and _has_coat(roster.find_child("OpenProfile", true, false), "英短", 4),
		"A quality-only change refreshes both the avatar and window")
	GameState.get_cat(17).quality = "普通"
	roster.refresh()
	_check(_has_coat(roster.find_child("CatRow8", true, false), "橘猫"), "Show an orange cat on the matching row")
	if not await _press(roster.find_child("PrevCat", true, false), "Wrap from the first cat to the last"):
		return
	_check(_has_coat(roster.find_child("OpenProfile", true, false), "橘猫"), "Show the selected cat in the window")
	if not await _press(roster.find_child("NextCat", true, false), "Wrap back to the first cat"):
		return
	_check(_has_coat(roster.find_child("OpenProfile", true, false), "英短"), "Restore the initial window portrait")
	if not await _press(roster.find_child("CatRow8", true, false), "Select the orange cat"):
		return
	var profile := roster.find_child("Profile", true, false) as Control
	var portrait := roster.find_child("OpenProfile", true, false) as BaseButton
	_check(not profile.is_visible_in_tree() and _has_coat(portrait, "橘猫"), "Avatar only switches the window portrait")
	_check(portrait.find_child("StandingCat", true, false) is Roster.Portrait
		and first_row.get_node("StandingCat") is Roster.Portrait
		and roster.find_child("Tier", true, false).text == "%d阶" % GameState.get_cat(8).tier
		and roster.find_child("Quality", true, false).text == GameState.get_cat(8).quality,
		"The roster uses standing portraits and separate tier and quality badges")
	var window_center := portrait.get_global_rect().get_center()
	await _swipe(window_center, Vector2(-120, 6))
	_check(not profile.visible and _has_coat(portrait, "英短"), "Swiping left on the portrait wraps around without opening a profile")
	await _swipe(window_center, Vector2(125, 10), true)
	_check(not profile.visible and _has_coat(portrait, "橘猫"), "Dragging right with a mouse selects the previous cat")
	var first_chip := roster.find_child("WindowTraits", true, false).get_child(0) as Button
	await _swipe(first_chip.get_global_rect().get_center(), Vector2(-110, 0))
	_check(not roster.get_node("CloseTraitTip").visible and _has_coat(portrait, "英短"), "Swiping from a window chip changes cats without opening a tip")
	await _swipe(window_center, Vector2(110, 0))
	await _swipe(window_center, Vector2(25, -95))
	_check(not profile.visible and _has_coat(portrait, "橘猫"), "Vertical drags are neither taps nor horizontal swipes")
	var kept_portrait := portrait.find_child("StandingCat", true, false)
	await _swipe(Vector2(205, 947), Vector2(34, 0))
	_check(GameState.food_stock == 2 and _has_coat(portrait, "橘猫"), "A short drag across the feed button neither feeds nor switches cats")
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
	_check(_has_coat(profile, "橘猫"), "Keep the orange cat in its profile")
	_check(is_instance_valid(kept_portrait) and profile.find_child("StandingCat", true, false) == kept_portrait,
		"Feeding, playing and opening the record preserve the running portrait clock")
	_check(profile.find_child("StandingCat", true, false) is Roster.Portrait
		and profile.find_child("Tier", true, false).text == "%d阶" % selected.tier
		and profile.find_child("Quality", true, false).text == selected.quality,
		"The profile also uses a standing portrait and its two matching badges")
	await _check_trait_chips(roster, profile, selected)
	await _check_care_effects(roster, profile, selected)
	_check_attraction(profile, selected)
	var next_value := CafeEconomy.attraction_text(selected, 1)
	var fee := CafeEconomy.interaction_fee(selected)
	_check(profile.find_child("NextFee", true, false).text == "互动 %d → %d 金币/次" % [fee, fee + 1],
		"Preview the cat's next interaction fee on its upgrade button")
	_check(profile.find_child("NextAttraction", true, false).text.ends_with(next_value),
		"Preview the selected cat's next attraction before spending")
	var balance := GameState.coins
	_check(selected.level == 1, "Feeding and play do not upgrade a cat")
	var sale := profile.get_node("SellCat") as Button
	var refund := sale.get_node("UpgradeRefund") as Label
	_check(not refund.visible, "Hide the refund line before the first upgrade")
	if not await _press(profile.find_child("UpgradeCat", true, false), "Upgrade this cat immediately"):
		return
	_check(refund.is_visible_in_tree() and refund.text == "含升级返还 50" and sale.get_node("SaleTotal").text == "出售  134",
		"Show the partial refund inside the updated quote immediately after upgrading")
	_check(GameState.coins == 0 and selected.level == 2 and GameState.get_cat(43).level == 1
		and profile.find_child("CatLevel", true, false).text == "Lv.2",
		"Charge the displayed price once without a second confirmation")
	_check_attraction(profile, selected)
	_check(CafeEconomy.attraction_text(selected) == next_value, "Match the preview after a fractional attraction gain")
	_check(CafeEconomy.interaction_fee(selected) == fee + 1, "The upgraded cat earns its advertised fee")
	if not await _press(profile.find_child("UpgradeCat", true, false), "Try to upgrade with an empty wallet"):
		return
	_check(GameState.coins == 0 and selected.level == 2 and "金币不足" in roster.find_child("CareFeedback", true, false).text,
		"Give feedback without upgrading or overspending")
	var profile_chip := profile.find_child("PersonalityTags", true, false).get_child(1) as Button
	await _swipe(profile_chip.get_global_rect().get_center(), Vector2(113, 12))
	_check(profile.visible and not roster.get_node("CloseTraitTip").visible and _has_coat(profile, "布偶", 2), "Swiping from a profile chip selects the previous cat without opening a tip")
	_check_attraction(profile, GameState.get_cat(43))
	await _swipe(portrait.get_global_rect().get_center(), Vector2(-110, -10))
	_check(profile.visible and _has_coat(profile, "橘猫"), "Swipe left across the profile portrait to return to the orange cat")
	if not await _press(roster.find_child("PrevCat", true, false), "Show the previous profile"):
		return
	_check(_has_coat(profile, "布偶", 2), "Profile arrows update the coat before care")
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
	if not _check(first.global_position.x < initial_x and not profile.visible and _has_coat(portrait, "英短"), "Swiping avatars scrolls without selecting or opening a profile"):
		return
	await _swipe(Vector2(670, 1070), Vector2(-630, 0), true)
	_check(scroll.get_global_rect().encloses(last.get_global_rect()), "A mouse drag exposes the last cat")
	await _swipe(Vector2(180, 1075), Vector2(245, 0))
	_check(last.global_position.x >= scroll.size.x, "The avatar shelf also scrolls to the right")
	await _swipe(window_center, Vector2(126, -4))
	_check(_has_coat(portrait, "奶牛猫", 5) and scroll.get_global_rect().encloses(last.get_global_rect()), "The matching avatar follows a portrait swipe to the end")
	await _swipe(window_center, Vector2(-120, 9))
	_check(first.global_position.x == initial_x and not profile.visible, "Swiping past the last cat brings the first avatar back")
	await _swipe(Vector2(620, 1082), Vector2(-555, 0))
	await _swipe(Vector2(630, 1085), Vector2(-500, 0))
	var offset := last.global_position.x
	if not await _press(last, "Select the last acquired cat"):
		return
	_check(not profile.visible and _has_coat(portrait, "奶牛猫", 5), "Selecting the last avatar stays in the roster")
	var window_tags := roster.find_child("WindowTraits", true, false)
	_check(window_tags != null and window_tags.get_child_count() == GameState.get_cat(108).traits.size()
		and roster.find_child("WindowLevel", true, false).text == "Lv.10", "Window displays the selected cat's tags and level")
	await _press(window_tags.get_child(0), "Inspect a tag on the window")
	await _press(roster.get_node("CloseTraitTip"), "Dismiss window details")
	if not await _press(portrait, "Open the selected cat from the portrait"):
		return
	_check(_has_coat(last, "奶牛猫", 5) and _has_coat(profile, "奶牛猫", 5), "Show the black-and-white coat on both the row and profile")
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
	_check(_has_coat(portrait, "奶牛猫", 5), "Keep the active cat on return")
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
	await _check_supplies(roster, GameState.get_cat(108))
	await _check_wish(main, roster, nav)

	roster.show_profile(8)
	var before_sale := GameState.coins
	_check(GameState.rename_cat(8, "小海盐"), "A leveled cat can take a new name")
	roster.refresh()
	await _press(sale, "Review the upgraded cat's sale")
	var preview := roster.get_node("CloseTraitTip") as Button
	_check(preview.find_children("*", "Label", true, false).any(func(line): return line.text.begins_with("小海盐 · "))
		and GameState.coins == before_sale and GameState.get_cat(8).name == "小海盐",
		"Show the latest name in the confirmation before selling the selected cat")
	await _press(preview.get_node("ConfirmSellCat"), "Confirm the quoted sale")
	var receipt := roster.get_node("CareFeedback") as Label
	_check(not profile.visible and receipt.is_visible_in_tree() and "到账 134 金币" in receipt.text
		and "含升级返还 50" in receipt.text and GameState.coins == before_sale + 134 and GameState.get_cat(8).is_empty(),
		"Keep the receipt visible after switching to the roster and pay exactly the advertised total")
	GameState.cats.assign([GameState.get_cat(108)])
	roster.refresh()
	await _swipe(window_center, Vector2(-115, 0))
	_check(not profile.visible and _has_coat(portrait, "奶牛猫", 5), "A swipe with one cat does not accidentally open the record")
	_check(not roster.find_child("NextCat", true, false).visible and not roster.find_child("PrevCat", true, false).visible, "Single-cat navigation hides both arrows")
	if not await _press(portrait, "A tap still opens the only cat's record"):
		return
	await _check_bond(roster, GameState.get_cat(108))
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
	GameState.collected_breeds.clear()
	main.open_action("market")
	await _settle()
	_check(GameState.market_free() and GameState.market_cats[0].highlight == "今日推荐", "Opening the daily batch leaves the free refresh available")
	var grid := main.feature_actions.get_node("MarketGrid") as GridContainer
	var catalog_rect: Rect2 = main._frame.get_global_rect()
	_check(grid.columns == 3 and grid.get_child_count() == 6 and main._scroll.get_global_rect().encloses(grid.get_global_rect()),
		"Six offers fit in two visible rows in a fixed market sheet")
	for card in grid.get_children():
		var sample := GameState.market_preview(GameState.market_cats[card.get_index()])
		_check(card.get_node("Portrait").size.x >= 156 and card.get_node("Quality").text == sample.quality
			and card.get_node("Tier").text == "%d阶" % sample.tier and card.get_node("Price").text == str(GameState.market_cats[card.get_index()].price)
			and card.get_node("Quality").get_theme_stylebox("normal").bg_color != card.get_node("Tier").get_theme_stylebox("normal").bg_color,
			"Card displays a larger cat, price, tier and quality on individual backgrounds")
	if not await _press(grid.get_node("Offer0"), "Inspect the daily recommended cat"):
		return
	_check(main._frame.get_global_rect() == catalog_rect and main.feature_actions.has_node("MarketPreview/Tier")
		and main.feature_actions.has_node("MarketPreview/Quality") and main.feature_actions.has_node("MarketPreview/Trait2"),
		"Detail shows rank chips and personality without moving the market window")
	_check(main.feature_actions.get_children().any(func(item): return item is Label and "至少 1 项" in item.text),
		"Daily recommendation shows its real star guarantee")
	if not await _press(main.feature_actions.get_node("BackToMarket"), "Return without buying or refreshing"):
		return
	var seen := {}
	var last_batch := []
	for batch in 4:
		if batch > 0:
			if not await _press(main.feature_tabs.get_node("Refresh"), "Refresh the market at the displayed price"):
				return
		var offered := []
		for offer in GameState.market_cats:
			offered.append(offer.breed)
			seen[offer.breed] = true
		_check(offered.size() == 6 and offered.all(func(b): return GameState.breed_tier(b) <= GameState.house_level),
			"Six market offers stay within the cattery's unlocked tier")
		_check(GameState.market_cats.all(func(offer): return offer.tier == 1), "Market tiers respect a level-one cattery")
		_check(offered != last_batch, "Even a deck of three rotates after paying for new listings")
		last_batch = offered
	_check(seen.size() == 3 and seen.keys().all(func(b): return GameState.breed_tier(b) == 1),
		"Level-one market only offers canonical tier-one breeds")
	_check(GameState.coins == 700, "One free refresh followed by 100 and 200 coins")
	if not await _press(main.feature_tabs.get_node("Rescue"), "View today's rescue"):
		return
	var rescue := main.feature_actions.get_node("Stray") as Button
	var rescue_preview: String = rescue.get_node("Attraction").text
	_check(main._frame.get_global_rect() == catalog_rect and not main.feature_tabs.has_node("Refresh") and rescue.has_node("Quality"),
		"Rescue has rank badges and a stable sheet without market refresh")
	if not await _press(rescue, "Inspect the stray before adopting it"):
		return
	if not await _press(main.feature_actions.get_node("AdoptStray"), "Adopt the day's stray after refreshing the market"):
		return
	var stray := GameState.cats.front() as Dictionary
	_check(rescue_preview.ends_with("吸引力 %s" % CafeEconomy.attraction_text(stray)), "Keep the displayed stray attraction after adoption")
	_check(GameState.BREEDS.has(stray.breed) and stray.health == 45 and stray.satiety == 25 and stray.mood == 30
		and GameState.coins == 700, "Rescue stays free and brings home a cat that needs care")
	await _press(main.feature_tabs.get_node("Rescue"), "Check the adopted stray is removed")
	_check(not main.feature_actions.has_node("Stray"),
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
		_check(GameState.refresh_market(), "Pay for a fresh listing after the tier unlock")
		has_tier_three = has_tier_three or GameState.market_cats.any(func(offer): return offer.tier == 3)
		_check(GameState.market_cats.all(func(offer): return offer.tier == GameState.breed_tier(offer.breed)),
			"Market offer tier always matches its breed")
	_check(has_tier_three, "A full deck at level three includes tier-three breeds")
	main.open_action("market")
	await _settle()
	if not await _press(main.feature_actions.get_node("MarketGrid/Offer5"), "Fifth paid refresh puts the guarantee in view"):
		return
	_check(main.feature_title.text == "精选保底" and main.feature_actions.get_children().any(
		func(item): return item is Label and "至少 2 项" in item.text), "Guarantee shows two high-rank tags")
	await _legacy_market(main)
	GameState.collected_breeds.clear()
	GameState.house_level = 5
	GameState.cats.assign([
		GameState.make_cat(20, "雪团", "临清狮子猫", "普通", 1, "亲人"),
		GameState.make_cat(21, "星星", "孟加拉豹猫", "普通", 1, "亲人")
	])
	if not _check(GameState.start_breeding(20, 21), "New breeds can start breeding"):
		return
	GameState.breeding.finish = 0
	_check(GameState.process_breeding() and GameState.reveal_birth() and GameState.cats.back().breed in ["临清狮子猫", "孟加拉豹猫"],
		"A kitten inherits a parent's breed")
	var kitten: Dictionary = GameState.cats.back()
	_check(kitten.tier == GameState.breed_tier(kitten.breed), "Kitten tier follows the chosen breed")
	GameState.cats.append(GameState.make_cat(23, "毛球", "美短", "普通", 1, "亲人"))
	GameState.save_game()
	GameState.sell_cat(23)
	GameState.load_game()
	main.open_action("album")
	await _settle()
	var tier_headers := []
	var grids := []
	for child in main.feature_actions.get_children():
		if child is Label and child.text.contains("阶猫咪"):
			tier_headers.append(child.text)
		if child is GridContainer:
			grids.append(child)
	_check(tier_headers.size() == 10 and grids.size() == 10,
		"The album groups breeds into ordered tier sections")
	for index in grids.size():
		var cards: Array = grids[index].get_children()
		_check(tier_headers[index].begins_with("%d 阶" % (index + 1)) and cards.size() == 3 and
			cards.map(func(card): return String(card.name).trim_prefix("Breed_")) == GameState.breeds_at_tier(index + 1),
			"Tier %d has exactly three named cards in catalogue order" % (index + 1))
	_check("3 / 30" in main.feature_body.text and "当前持有 2 种" in main.feature_body.text,
		"The album remembers sold breeds and ignores duplicate cats")
	var sold: Control = main.feature_actions.find_child("Breed_美短", true, false)
	var locked: Control = main.feature_actions.find_child("Breed_西伯利亚猫", true, false)
	_check(sold.find_children("*", "TextureRect", true, false)[0].self_modulate != Color.BLACK
		and locked.find_children("*", "TextureRect", true, false)[0].self_modulate == Color.BLACK,
		"Sharing a coat does not unlock another breed, and a sold breed stays lit")
	main._scroll.scroll_vertical = 10000
	await _settle()
	_check(main._scroll.get_global_rect().encloses(grids.back().get_global_rect()), "Tier ten is reachable on the portrait display")
	await _house_progression(main)
	_capacity_rules(main)


func _house_progression(main) -> void:
	GameState.house_level = 1
	var costs := [500, 1700, 5550, 17900, 54900, 153000, 356900, 655200, 971650]
	GameState.coins = 2200
	main.open_action("house")
	await _settle()
	for cost in costs.slice(0, 3):
		var upgrade: Button = main.feature_actions.get_children().filter(func(n): return n is Button and "升级猫舍" in n.text).front()
		var next := GameState.house_level + 1
		var list := "、".join(GameState.breeds_at_tier(next))
		_check(str(cost) in upgrade.text and main.feature_actions.get_children().any(func(n): return n is Label and list in n.text),
			"Show the next three breeds and the exact price before upgrading")
		if GameState.coins < cost:
			_check(upgrade.disabled and not GameState.upgrade_house(GameState.house_level),
				"Disable the unaffordable upgrade and refuse to spend beyond the balance")
			continue
		if not await _press(upgrade, "Request an upgrade from the house panel"):
			return
	_check(GameState.coins == 0 and GameState.house_level == 3 and GameState.house_capacity() == 5,
		"The first 2,200 coins reach level three but cannot buy another level")
	GameState.load_game()
	_check(GameState.coins == 0 and GameState.house_level == 3, "Cattery spending survives a reload")
	var capacities := [4, 4, 5, 5, 6, 6, 7, 7, 8, 8]
	_check(GameState.house_capacity(11) == 9 and GameState.house_capacity(15) == 11,
		"Future levels continue the cattery schedule without a fixed cat limit")
	var unique := {}
	var spent := 0
	for tier in range(1, 11):
		GameState.house_level = tier
		var breeds := GameState.breeds_at_tier(tier)
		_check(breeds.size() == 3 and GameState.house_capacity() == capacities[tier - 1]
			and GameState.unlocked_breeds().size() == tier * 3, "Stagger capacity while unlocking three breeds at level %d" % tier)
		for breed in breeds:
			unique[breed] = true
			var cat := GameState.make_cat(tier, "学徒", breed, "普通", 1, "亲人")
			var limits := CafeEconomy.attraction_range(cat)
			_check(cat.tier == tier and cat.traits.size() == [3,3,4,4,4,5,5,5,6,6][tier - 1]
				and cat.trait_ranks.size() == cat.traits.size() and cat.trait_ranks.values().max() <= 2
				and cat.attraction_roll * 10.0 >= limits[0] - 0.001 and cat.attraction_roll * 10.0 <= limits[1] + 0.001,
				"Breed, traits and initial attraction for " + breed)
		var deck := {}
		var valid := true
		GameState.market_refreshes = 0
		GameState.tasks.erase("market_day")
		GameState.coins = 5500
		for batch in 11:
			valid = valid and GameState.refresh_market(batch == 0) and GameState.market_cats.size() == 6
			for offer in GameState.market_cats:
				deck[offer.breed] = true
				var sample := GameState.market_preview(offer)
				valid = valid and sample.tier <= tier and offer.quality <= [2,2,3,3,3,4,4,4,5,5][tier - 1] \
					and CafeEconomy.sell_price(sample) < offer.price
		_check(valid and deck.size() == tier * 3 and GameState.coins == 0 and not GameState.refresh_market(),
			"Ten paid refreshes cover all eligible breeds, without instant resale profit, at level %d" % tier)
		if tier < GameState.MAX_TIER:
			var cost: int = costs[tier - 1]
			GameState.coins = cost - 1
			_check(GameState.house_upgrade_cost() == cost and not GameState.upgrade_house(tier) and GameState.coins == cost - 1,
				"All expansions follow the same curve and reject an underpayment")
			GameState.coins = cost
			_check(GameState.upgrade_house(tier) and not GameState.upgrade_house(tier) and GameState.coins == 0
				and GameState.house_level == tier + 1, "Charge one exact payment per expansion")
			spent += cost
	_check(spent == 2217300 and GameState.house_upgrade_cost() == 0 and not GameState.upgrade_house(10),
		"Current release offers ten house levels for 2,217,300 coins")
	_check(unique.size() == 30 and GameState.BREEDS.size() == 30 and GameState.breed_tier("蓝猫") == 1
		and GameState.breed_tier("银渐层") == 2 and GameState.breed_tier("奶牛") == GameState.breed_tier("奶牛猫"),
		"Thirty distinct breeds with stable legacy aliases")


func _capacity_rules(main) -> void:
	GameState.house_level = 1
	GameState.coins = 5000
	GameState.market_refreshes = 0
	GameState.tasks.erase("market_day")
	GameState.tasks.erase("stray_day")
	GameState.cats.assign([GameState.make_cat(1, "蓝蓝", "英短", "普通", 1, "安静"),
		GameState.make_cat(2, "团子", "布偶", "良好", 2, "擅长猫咖"),
		GameState.make_cat(3, "小黑", "奶牛猫", "普通", 1, "独立")])
	GameState.refresh_market(true)
	_check(not GameState.start_breeding(2, 3) and GameState.start_breeding(1, 2), "New litters need an unlocked parental breed")
	GameState.load_game()
	var today := Time.get_date_string_from_system()
	var stray: Dictionary = main.house_actions._rescue_cat(["云朵", "橘猫"])
	main.house_actions._rescue(today, stray)
	_check(GameState.free_cat_spaces() == 0 and GameState.cats.size() == 3 and not GameState.buy_market_cat(0)
		and GameState.coins == 5000 and not GameState.tasks.has("stray_day"), "Reserved kitten space blocks purchase and adoption after reload")
	GameState.breeding.finish = 0
	_check(GameState.process_breeding() and GameState.reveal_birth() and GameState.cats.back().breed == "英短" and GameState.cats.size() == 4
		and GameState.start_breeding(1, 2) and GameState.cancel_breeding(),
		"A gifted cat cannot pass a locked breed and a new litter can wait in a full house")
	main.open_action("market")
	_check(not main.feature_actions.get_node("MarketGrid/Offer0").disabled, "A full house can still inspect market listings")
	main.feature_actions.get_node("MarketGrid/Offer0").pressed.emit()
	_check(main.feature_actions.get_node("BuyMarketCat").disabled and not main.feature_actions.get_node("LockMarketCat").disabled,
		"Full houses may lock a cat without buying it")
	main.feature_actions.get_node("LockMarketCat").pressed.emit()
	_check(not GameState.market_lock().is_empty() and GameState.coins == 5000, "Locking a listing is free")
	GameState.cats.append(GameState.make_cat(5, "老猫", "暹罗", "稀有", 1, "亲人"))
	GameState.market_cats.assign([{"id": 44, "name": "小黑", "breed": "奶牛猫", "tier": 1, "quality": 1, "price": 180}])
	var old_cat := GameState.get_cat(5)
	old_cat.level = 9
	old_cat.upgrade_spent = 5800
	old_cat.tier = 1
	GameState.save_game()
	GameState.load_game()
	var saved := GameState.get_cat(5)
	_check(GameState.cats.size() == 5 and saved.tier == 4 and saved.level == 9 and saved.upgrade_spent == 5800
		and is_equal_approx(saved.attraction_roll, old_cat.attraction_roll) and GameState.free_cat_spaces() == 0,
		"Over-capacity saves keep all cats, their training and individual rolls")
	_check(GameState.market_cats.size() == 1 and GameState.market_cats[0].tier == 1 and GameState.market_refreshes == 0
		and GameState.coins == 5000, "Repair a reclassified listing without charging or refilling sold slots")
	GameState.cats.clear()
	GameState.save_game()
	GameState._ready()
	_check(GameState.cats.is_empty() and GameState.collected_breeds.has("暹罗"), "Reloading an empty roster never awards a second starter team")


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
	var offers: Array = main.feature_actions.get_node("MarketGrid").get_children()
	if not _check(offers.size() == 2 and GameState.market_cats.size() == 2 and GameState.coins == balance
			and GameState.market_refreshes == refreshes, "Open both old market offers without paying or refreshing"):
		return
	var preview := GameState.market_preview(GameState.market_cats[0])
	_check(preview.tier == 2 and preview.traits.has("好喂养") and preview.trait_ranks.size() == preview.traits.size()
		and offers[0].get_node("Attraction").text == "吸引力 %s" % CafeEconomy.attraction_text(preview), "Repair old offers without losing existing tags")
	if not await _press(offers[0], "Inspect a restored market offer"):
		return
	if not await _press(main.feature_actions.get_node("BuyMarketCat"), "Buy a restored market offer"):
		return
	GameState.load_game()
	var cat: Dictionary = GameState.cats.back()
	_check(GameState.coins == balance - 180 and GameState.market_cats.size() == 1 and cat.name == preview.name
		and cat.traits == preview.traits and cat.trait_ranks == preview.trait_ranks
		and is_equal_approx(cat.attraction_roll, preview.attraction_roll), "Persist exactly the cat previewed and charge once")
