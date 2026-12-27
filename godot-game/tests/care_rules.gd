extends RefCounted
## Run only in the isolated acceptance project.

const State = preload("res://scripts/game_state.gd")
const Service = preload("res://scripts/cafe_service.gd")

static func _group():
	var state := State.new()
	state.cats.assign([state.make_cat(1, "奶糖", "英短", "普通", 1, "亲人"),
		state.make_cat(2, "团子", "布偶", "良好", 2, "亲人"),
		state.make_cat(3, "橘宝", "橘猫", "普通", 1, "亲人")])
	state.cafe_slots[0] = 1
	state.cats[2].breeding = true
	state.reconcile_cafe_slots()
	return state

static func run(check: Callable) -> void:
	var group = _group()
	var working: Dictionary = group.cats[0]
	var resting: Dictionary = group.cats[1]
	var parent: Dictionary = group.cats[2]
	check.call(not group.tick_cat_needs(59.5) and group.tick_cat_needs(0.5)
		and working.satiety == 70 and working.mood == 72 and group.room_cleanliness == 100,
		"A minute online no longer costs a whole point of hunger, mood and cleanliness")
	for minute in 59:
		group.tick_cat_needs(60)
	check.call(working.satiety == 58 and working.mood == 66 and resting.satiety == 64
		and resting.mood == 68 and parent.satiety == 46 and parent.mood == 68 and group.room_cleanliness == 97,
		"An hour distinguishes active shifts, idle cats and breeding with a level-one litter box")
	var single = _group()
	single.tick_cat_needs(3600)
	check.call(single.cats.map(func(c): return [c.satiety, c.mood, c.health]) ==
		group.cats.map(func(c): return [c.satiety, c.mood, c.health]) and single.room_cleanliness == group.room_cleanliness,
		"Simulating one hour at once gives the same result as sixty one-minute steps")
	group.cafe_operation.is_open = false
	group.tick_cat_needs(600)
	check.call(working.satiety == 57, "Cats on a closed cafe's roster use the resting rate")
	group.free()
	single.free()

	var meals = _group()
	meals.premium_food = 2
	check.call(meals.feed(1, 20, true) and not meals.feed(1, 20, true) and meals.premium_food == 1
		and meals.cats[0].premium_seconds == 3600, "Only a successful premium meal grants protection")
	meals.tick_cat_needs(599.75)
	meals.save_game()
	check.call(meals.load_game() and meals.tick_cat_needs(0.25) and meals.cats[0].satiety == 99
		and meals.cats[0].premium_seconds == 3000, "Save and restore partial minutes and the meal's remaining time")
	meals.tick_cat_needs(3000)
	check.call(meals.cats[0].satiety == 94 and meals.cats[0].premium_seconds == 0 and meals.room_cleanliness == 97,
		"One premium meal halves an hour of shift hunger, retaining the room's partial cleaning interval")
	meals.tick_cat_needs(300)
	check.call(meals.cats[0].satiety == 93 and meals.feed(1, 20, true) and meals.start_dispatch(1, 0),
		"Regular consumption resumes after a premium meal expires")
	var departure: int = meals.cats[0].satiety
	meals.offline_care(4800)
	check.call(departure == 100 - meals.Dispatch.satiety_cost(0, meals.Dispatch.DEFAULT_MINUTES)
		and meals.cats[0].satiety == departure - 5,
		"Dispatch still costs full hunger at departure and a premium meal can expire while away")
	meals.free()

	var furnished = _group()
	furnished.coins = 10000
	furnished.cats[1].cafe_fatigue = 100.0
	furnished.buy_furniture("cat_tree", 3)
	furnished.buy_furniture("bed")
	furnished.tick_cat_needs(60)
	check.call(is_equal_approx(float(furnished.cats[1].cafe_fatigue), 43.0), "A cat taken off shift recovers with the bed's bonus")
	furnished.tick_cat_needs(3540)
	check.call(furnished.cats[0].mood == 67 and furnished.cats[1].mood == 69,
		"Level one tree reduces mood loss by ten percent regardless of duplicate purchases")
	for step in 4:
		furnished.upgrade_furniture("cat_tree")
		furnished.upgrade_furniture("litter_box")
	furnished.clean_room()
	furnished.tick_cat_needs(3600)
	check.call(furnished.cats[0].mood == 64 and furnished.cats[1].mood == 67 and furnished.room_cleanliness == 98,
		"Maximum litter and climbing upgrades halve the base loss rates, cleaning restarts the clock")
	var service := Service.new(furnished)
	furnished.furniture.merge({"plant": 5, "bed": 5, "coffee_table": 5, "window": 5}, true)
	var bonus := service.furniture_effects()
	check.call(is_equal_approx(bonus.price, 1.2) and is_equal_approx(bonus.rest, 2.35)
		and is_equal_approx(bonus.environment, 8.0) and is_equal_approx(bonus.photo_weight, 5.5),
		"Cafe furniture keeps price, rest, shared rating cap and photographer effects")
	furnished.room_cleanliness = 0
	furnished.cats[0].health = 50
	furnished.cats[0].satiety = 1
	furnished.offline_care(43200)
	check.call(furnished.cats[0].health == 50 and furnished.cats[0].satiety == 1 and not furnished.cats[0].sick,
		"Away protection still applies to dirty rooms and pre-existing low hunger")
	furnished.tick_cat_needs(60)
	check.call(furnished.cats[0].sick and furnished.cafe_slots[0] == -1,
		"A neglected cat still loses health and leaves its shift when sick online")
	furnished.free()
