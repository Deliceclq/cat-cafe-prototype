extends Node

const State = preload("res://scripts/game_state.gd")
const Service = preload("res://scripts/cafe_service.gd")
const Customer = preload("res://scripts/cafe_customer.gd")
const Room = preload("res://scripts/cafe_room.gd")
const Economy = preload("res://scripts/cafe_economy.gd")
const Preferences = preload("res://scripts/cafe_preferences.gd")
var checks: int = 0
var failures: int = 0
var stores: Array[Node] = []
var capture_dir := ""

func _ready() -> void:
	# Running this scene directly in the editor must never replace a player's save.
	var project_name := String(ProjectSettings.get_setting("application/config/name"))
	if not project_name.begins_with("CafeAcceptance-") or OS.get_user_data_dir().get_file() != project_name:
		push_error("Run via scripts/verify-godot.ps1 with an isolated user:// directory.")
		get_tree().quit(2)
		return
	print("ISOLATED_SAVE ", OS.get_user_data_dir())
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			capture_dir = argument.trim_prefix("--capture-dir=")
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("PASS ", message)
	else:
		failures += 1
		print("FAIL ", message)

func fresh(working: bool = true) -> Node:
	var state: Node = State.new()
	state.cats.assign([
		state.make_cat(1, "测试奶糖", "英短", "良好", 2, "亲人"),
		state.make_cat(2, "测试团子", "布偶", "稀有", 3, "擅长猫咖")
	])
	state.coins = 1000
	state.cafe_operation = Service.default_operation()
	state.cafe_slots.assign([-1, -1, -1])
	state.last_saved_at = 100000
	if working:
		state.put_at_cafe(1, 0)
		state.put_at_cafe(2, 1)
	state.last_saved_at = 100000
	stores.append(state)
	return state

func model(state: Node, now: float = 100000.0):
	var service := Service.new(state)
	service.start(now)
	return service

func _run() -> void:
	if OS.get_cmdline_user_args().has("--recovery"):
		await _recovery_and_ui()
	elif OS.get_cmdline_user_args().has("--restart"):
		await _restart_and_ui()
		_seed_recovery()
	else:
		preload("res://tests/breeding_rules.gd").run(check)
		preload("res://tests/bond_rules.gd").run(check)
		preload("res://tests/adoption_rules.gd").run(check)
		preload("res://tests/regular_rules.gd").run(check)
		preload("res://tests/visitor_rules.gd").run(check)
		preload("res://tests/tasks_rules.gd").run(check)
		preload("res://tests/dispatch_rules.gd").run(check)
		preload("res://tests/market_rules.gd").run(check)
		preload("res://tests/care_rules.gd").run(check)
		preload("res://tests/manager_rules.gd").run(check)
		_roster_rules()
		_parent_shift_rules()
		_kitten_swap_rules()
		_economy_rules()
		_expansion_rules()
		_preference_rules()
		_interaction_rules()
		_run_rules()
		_return_rules()
		_seed_restart()
	for state in stores:
		state.free()
	print("GODOT_CAFE_ACCEPTANCE checks=", checks, " failures=", failures)
	get_tree().quit(0 if failures == 0 else 2)

func _roster_rules() -> void:
	var initial := get_node("/root/GameState")
	var main = load("res://main.tscn").instantiate()
	get_tree().root.add_child(main)
	var first_day = main.cafe_service
	first_day.tick(2)
	check(first_day.cat_actors.has(2) and first_day.customers.size() == 1, "new games show a working cat and the first guest within two seconds")
	main.logged_in = true
	check(initial.manager_xp() == 0 and not initial.unlocked("breed") and initial.feed(1) and initial.feed(3)
		and initial.manager_level() == 2, "Two first meals unlock breeding while the first guest is visiting")
	main.refresh_ui()
	main.open_action("breed")
	check(initial.breeding.is_empty() and main._page == "breed", "the breeding shortcut does not automatically pair cats")
	main.feature_actions.get_node("Parent1").pressed.emit()
	main.feature_actions.get_node("Parent3").pressed.emit()
	main.feature_actions.get_node("ConfirmBreeding").pressed.emit()
	check(initial.get_cat(1).breeding and initial.get_cat(3).breeding and initial.get_cat(2).at_cafe, "the two unassigned starter cats can still breed")
	main.free()

	var state := fresh(false)
	state.cafe_slots.assign([2, 2, 98])
	state.cats[0].at_cafe = true
	state.save_game()
	state.load_game()
	check(state.cafe_slots == [2, -1, -1] and state.cats[1].at_cafe and not state.cats[0].at_cafe, "valid slots restore missing flags and discard duplicate, missing and orphaned IDs")
	state.remove_from_cafe(0)
	state.save_game()
	state.load_game()
	check(state.cafe_slots == [-1, -1, -1] and not state.cats[1].at_cafe, "an explicitly empty roster survives loading")
	state.cats[1].sick = true
	var service = model(state)
	check(int(service.suggested_cat().id) == 1, "an available healthy cat is preferred over treatment")
	state.put_at_cafe(1, 0)
	state.cats[0].satiety = 0
	state.cats[0].health = 50
	state.tick_cat_needs()
	service.tick(.25)
	check(state.cafe_slots[0] == -1 and not state.cats[0].at_cafe and service.cat_actors.is_empty(), "illness on shift clears the slot, house flag and scene actor")
	state.start_treatment(2)
	check(not state.put_at_cafe(2, 1) and not state.treat_and_assign(2, -1), "invalid slots and ordinary assignment never bypass treatment")
	state.cats[1].treatment = false
	state.save_game()
	state.load_game()
	check(state.cats[1].treatment and state.treat_and_assign(2, 1) and state.treatment_slots.is_empty(), "a saved treatment can be accelerated and assigned without duplicating treatment")
	state.cats[0].breeding = true
	check(not state.treat_and_assign(1, 0) and state.cats[0].sick, "a shift cannot interrupt breeding")
	state.cats[0].breeding = false
	state.cats[0].satiety = 70
	check(state.start_dispatch(1, 0) and state.cats[0].sick and not state.start_dispatch(1, 1),
		"an ill cat can start one trip without clearing illness")
	check(state.treat_and_assign(1, 0) and state.cats[0].dispatching and state.cats[0].at_cafe,
		"treat and staff a dispatched cat without interrupting its trip")
	check(state.start_dispatch(2, 1) and state.load_game() and state.cafe_cat_at(1).get("dispatching", false)
		and state.sell_cat(2) == 0, "a dispatch never releases a shift or permits a sale on reload")
	var income: int = state.cafe_pending
	service = model(state, state.last_saved_at)
	service.tick(120)
	check(service.active_cats().size() == 2 and state.cafe_pending > income, "dispatched hosts still earn cafe income")
	for job in state.dispatches:
		job.finish = 0
	check(state.process_dispatches() > 0 and state.cafe_cat_at(1).id == 2 and state.sell_cat(2) > 0,
		"a completed trip unlocks selling without clearing the shift")

func _parent_shift_rules() -> void:
	var state := fresh()
	state.cats.append(state.make_cat(3, "替班", "橘猫", "普通", 1, "好喂养"))
	var xp := int(state.manager_xp())
	check(not state.start_breeding(1, 2, {"parent": 0, "tag": "invalid"}) and state.cafe_slots == [1, 2, -1],
		"A rejected pair leaves both shifts in place")
	check(state.start_breeding(2, 1) and state.cafe_slots == [-1, -1, -1]
		and not state.get_cat(1).at_cafe and not state.put_at_cafe(1, 0) and state.start_dispatch(1, 0),
		"Both hosts can become parents and dispatch independently")
	check(state.put_at_cafe(3, 1, false) and state.load_game() and state.cancel_breeding()
		and state.cafe_slots == [1, 3, -1] and state.get_cat(1).dispatching and not state.get_cat(2).at_cafe
		and state.manager_xp() == xp, "Reload and cancel restore the original free shift without moving a substitute or earning XP")
	check(state.start_breeding(1, 3), "Start a second litter after cancellation")
	state.get_cat(3).sick = true
	state.breeding.finish = 0
	check(state.process_breeding() and state.cafe_slots == [1, -1, -1] and not state.get_cat(3).breeding
		and not state.get_cat(3).at_cafe and state.pending_kitten.birth_minutes == 1, "Only eligible hosts return at birth")
	var old := fresh(false)
	old.start_breeding(1, 2)
	old.breeding.erase("return_slots")
	check(old.load_game() and old.cancel_breeding() and old.cafe_slots == [-1, -1, -1],
		"A legacy breeding job has no automatic shift")
	var away := fresh()
	away.start_breeding(1, 2)
	away.cafe_operation.last_settled_at = 100000.0
	away.breeding.finish = 100120.5
	var service := Service.new(away)
	service.start(100720.5, true)
	check(service.settling_offline and service.active_cats().is_empty(), "An empty cafe can reopen while the player is away")
	var report := {}
	while service.settling_offline:
		report = service.advance_settlement(1500)
	check(away.cafe_slots == [1, 2, -1] and away.birth_unread and report.income > 0
		and is_equal_approx(float(away.cafe_operation.open_seconds), 600.0),
		"Only time after the exact birth instant earns income when both parents return")
	var pending := int(away.cafe_pending)
	check(away.load_game() and not away.process_breeding() and away.birth_unread
		and Service.new(away).start(100720.5).is_empty() and away.cafe_pending == pending,
		"Resuming a second time cannot repeat the birth or replay the receipt")

func _kitten_swap_rules() -> void:
	var state := fresh()
	state.cats.append(state.make_cat(3, "留守", "三花", "普通", 1, "亲人"))
	state.cats.append(state.make_cat(4, "橘橘", "橘猫", "普通", 1, "好喂养"))
	state.upgrade_cat(1, 1)
	state.start_breeding(1, 3)
	state.breeding.finish = 0
	state.process_breeding()
	var id := int(state.last_kitten_id)
	var price := Economy.sell_price(state.get_cat(1))
	var before := int(state.coins)
	check(not state.swap_kitten(id, 1, price) and state.reveal_birth() and state.basket_ready(),
		"Unrevealed kittens cannot replace anyone")
	state.start_dispatch(2, 0)
	check(not state.swap_kitten(id, 2, Economy.sell_price(state.get_cat(2)))
		and not state.swap_kitten(id + 1, 1, price) and not state.swap_kitten(id, 1, price - 1)
		and state.coins == before and state.cafe_slots == [1, 2, -1] and state.basket_ready(),
		"Dispatch, stale IDs and price changes block the entire sale")
	state.house_level = 3
	check(not state.swap_kitten(id, 1, price), "Opening a new space never triggers an unnecessary sale")
	state.house_level = 1
	check(state.load_game() and state.swap_kitten(id, 1, price) and state.get_cat(1).is_empty()
		and state.cafe_slots == [id, 2, -1] and state.get_cat(id).at_cafe and state.cats.size() == 4
		and state.coins == before + price and price == 206, "An upgraded host's sale pays the refund and its replacement takes that shift")
	check(state.load_game() and not state.swap_kitten(id, 1, price) and state.coins == before + price
		and not state.basket_ready() and state.cafe_slots == [id, 2, -1], "Replacement is persisted and paid only once")

func _economy_rules() -> void:
	var state := fresh(false)
	var cat: Dictionary = state.get_cat(2)
	cat.erase("level")
	cat.quality = "良好"
	cat.tier = 2
	state.save_game()
	state.load_game()
	cat = state.get_cat(2)
	check(cat.level == 1 and cat.has("attraction_roll") and Economy.attraction(cat) > 0, "old saves start at level 1 with a stable rolled attraction")
	check(cat.get("traits", []).size() >= 3 and cat.get("traits", []).size() <= 6
		and cat.get("trait_ranks", {}).size() == cat.get("traits", []).size(), "cats carry three to six ranked personality tags")
	check(Economy.attraction(cat, 1) > Economy.attraction(cat), "next level increases the rolled attraction")
	state.coins = 99
	check(not state.upgrade_cat(2, 1) and not state.upgrade_cat(77, 1) and state.coins == 99, "insufficient funds and missing IDs are safe")
	state.coins = 550000
	state.put_at_cafe(2, 0)
	var service = model(state)
	var old_interval: float = service.arrival_interval()
	var original_fee := Economy.interaction_fee(cat)
	var original_sale := Economy.sell_price(cat)
	check(state.upgrade_cat(2, 1) and not state.upgrade_cat(2, 1) and state.coins == 549900, "stale confirmations cannot charge twice")
	check(service.arrival_interval() < old_interval and is_equal_approx(service.total_attraction(), Economy.attraction(cat)), "only working cats attract more visitors after upgrading")
	var direct := Economy.attraction(cat)
	var first_interval: float = service.arrival_interval()
	for level in range(1, 11):
		state.house_level = level
		check(is_equal_approx(service.total_attraction(), snappedf(direct * (1.0 + .03 * (level - 1)), .01))
			and is_equal_approx(Economy.attraction(cat), direct), "Apply house bonus once at level %d" % level)
	check(service.arrival_interval() < first_interval, "House-wide attraction affects actual arrivals")
	state.house_level = 1
	var remaining: int = state.coins
	for lvl in range(2, Economy.MAX_LEVEL):
		var cost := Economy.upgrade_cost(cat)
		remaining -= cost
		check(state.upgrade_cat(2, lvl) and cost > 0 and state.coins == remaining, "upgrade pricing for level %d" % (lvl + 1))
	check(not state.upgrade_cat(2, Economy.MAX_LEVEL) and state.coins == remaining, "max level has no further cost")
	state.load_game()
	cat = state.get_cat(2)
	check(cat.level == Economy.MAX_LEVEL and state.coins == remaining and state.cafe_slots[0] == 2, "upgrade, payment and assignment survive reloading")
	check(cat.upgrade_spent == 546800 and Economy.sell_price(cat) == original_sale + 273400,
		"selling refunds half the actual cost of training to level ten")
	var legacy_cat := cat.duplicate()
	legacy_cat.upgrade_spent = 8200
	check(Economy.sell_price(legacy_cat) == original_sale + 4100,
		"previously trained cats use actual spending instead of the new training prices")
	check(Economy.interaction_fee(cat) == original_fee + 9, "every upgrade adds one coin per completed interaction")
	var healthy_attraction := Economy.attraction(cat)
	cat.health = 49
	check(absf(Economy.attraction(cat) - healthy_attraction * 0.8) < 0.02, "low health scales the rolled score")
	cat.health = 50
	check(is_equal_approx(Economy.attraction(cat), healthy_attraction), "health boundary restores normal attraction")
	var basic: Dictionary = state.get_cat(1)
	basic.tier = 1
	basic.trait = "好喂养"
	var fees := [4, 6, 9, 13, 18]
	for i in fees.size():
		basic.quality = state.quality_name(i + 1)
		check(Economy.attraction(basic) > 0 and Economy.interaction_fee(basic) >= fees[i],
			"quality sets rolled attraction and independent fee: %s" % basic.quality)
	basic.bond = 100
	check(Economy.interaction_fee(basic) > fees.back() and Economy.level(basic) == 1, "bond changes fees independently of level")
	state.refresh_market(true)
	var preview: Dictionary = state.market_preview(state.market_cats[2])
	check(state.buy_market_cat(2) and Economy.attraction(preview) == Economy.attraction(state.cats.back()), "market attraction matches the adopted cat")
	var acquired: Dictionary = state.cats.back()
	var acquired_id := int(acquired.id)
	var sale_base := Economy.sell_price(acquired)
	check(state.sell_cat(acquired_id) >= sale_base and state.get_cat(acquired_id).is_empty(), "cats can be sold and leave the roster")
	var wallet: int = state.coins
	var payout := original_sale + 273400
	check(Economy.upgrade_refund(cat) == 273400 and state.sell_cat(2) == payout
		and state.coins == wallet + payout, "Pay the listed total including half of the recorded upgrade spend exactly once")
	check(state.load_game() and state.get_cat(2).is_empty() and state.sell_cat(2) == 0 and state.coins == wallet + payout,
		"Reloading the wallet preserves the sale and prevents a second upgrade refund")
	# Compare the cats at identical individual rolls, health and trait bonuses.
	var trained := {"quality": "普通", "tier": 1, "level": 5, "attraction_roll": 1.0}
	var newcomer := {"quality": "良好", "tier": 4, "level": 1, "attraction_roll": 1.0}
	check(is_equal_approx(Economy.attraction(trained), 19.6) and is_equal_approx(Economy.attraction(newcomer), 17.92)
		and Economy.interaction_fee(trained) > Economy.interaction_fee(newcomer),
		"a level-five starter remains competitive with a new tier-four good cat")
	var high := {"quality": "普通", "tier": 10, "level": 1}
	var limits := Economy.attraction_range(high)
	check(is_equal_approx(limits[0], 8.1) and is_equal_approx(limits[1], 11.9)
		and is_equal_approx(Economy.attraction(high), 13.6) and Economy.sell_price(high) == 516,
		"tier ten has its own attraction spread, bonus and sale price")
	check(Economy.attraction(trained) > Economy.attraction(high),
		"upgrading a starter outweighs a higher tier alone")
	var starter := _trial("团子", 1)
	var staffed := _trial("开局三只", 3)
	var common := _trial("普通", 3)
	var legendary := _trial("传说", 3)
	check(starter >= 650 and staffed > starter and legendary > common, "a staffed first half hour funds expansion and rewards stronger teams")

func _expansion_rules() -> void:
	var state := fresh(false)
	var service = model(state)
	state.coins = 649
	check(not service.expand() and state.coins == 649 and state.cafe_level == 1, "insufficient funds leave the cafe unchanged")
	var prices := [650, 2200, 7200, 23250, 71400, 198900, 463950, 851800, 1263150]
	state.coins = 2882500
	for next_level in range(2, Service.MAX_LEVEL + 1):
		var cost: int = service.expansion_cost()
		var expected: int = prices[next_level - 2]
		var more_slots: bool = service.expansion_adds_slot()
		var slots: int = state.cafe_slots.size()
		var balance: int = state.coins
		check(cost == expected and service.expand() and state.coins == balance - cost
			and state.cafe_level == next_level and more_slots == (next_level % 2 == 0)
			and state.cafe_slots.size() == slots + int(more_slots) and service.seat_capacity() == 2 + floori(next_level / 2.0),
			"cafe expansion charges the preview and adds the advertised slots at level %d" % next_level)
	check(state.coins == 0 and service.expansion_cost() == 0 and not service.expand()
		and state.cafe_slots.size() == 8 and service.seat_capacity() == 7, "level 10 has eight hosts and seven guest seats")
	check(Service.Progression.cafe_shifts(12) == 9 and service.seats_at(12) == 8
		and Service.Progression.cafe_shifts(20) == 13 and service.seats_at(20) == 12,
		"Future levels keep expanding staff and seating")
	for base in [Service.Progression.HOUSE_BASE_COST, Service.Progression.CAFE_BASE_COST]:
		var total := 0
		var previous := 0
		for level in range(1, 21):
			var price := Service.Progression.expansion_price(base, level)
			total += price
			check(price > previous and price % 50 == 0, "Expansion prices increase in multiples of 50 at level %d" % level)
			if level == 9:
				check(price < total * .44, "The last upgrade takes less than 44% of current building costs")
			previous = price
	var future := Room.new(service.seats_at(20))
	var route := future.path(Room.ENTRANCE, Room.seat_position(11))
	check(future.capacity == 12 and not route.is_empty() and route.back() == Room.seat_position(11),
		"Expanded simulation reaches later rows of tables")
	var old_seats := fresh(false)
	old_seats.cafe_level = 5
	old_seats.cafe_operation.erase("legacy_seats")
	old_seats.save_game()
	old_seats.load_game()
	var migrated = model(old_seats, old_seats.last_saved_at)
	check(migrated.seat_capacity() == 6 and migrated.seats_at(6) == 6 and migrated.seats_at(10) == 7,
		"Keep purchased seating until the new schedule catches up")
	var house := fresh(false)
	house.house_level = 10
	house.save_game()
	house.load_game()
	check(house.house_capacity() == 8, "New level ten saves keep the new schedule on reload")
	var old_save: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(State.SAVE_PATH))
	old_save.erase("legacy_house_spaces")
	var file := FileAccess.open(State.SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(old_save))
	file.close()
	house.load_game()
	house.save_game()
	house.load_game()
	check(house.house_capacity() == 9 and house.house_capacity(11) == 9 and house.house_capacity(13) == 10,
		"Preserve even an unoccupied ninth space in old saves and resume normal expansion")
	var legacy := fresh()
	legacy.cafe_level = 7
	legacy.cafe_slots.assign([1, 2, -1, -1, -1, -1, -1, -1, -1])
	var existing: Array = legacy.cafe_slots.duplicate()
	var existing_service = model(legacy)
	legacy.coins = existing_service.expansion_cost()
	check(not existing_service.expansion_adds_slot() and existing_service.expand() and legacy.cafe_slots == existing,
		"legacy cafes keep all their purchased slots without double-counting capacity")

	# A developed cafe uses the same 30-minute settlement as the starting trials.
	service.preferences_enabled = false
	state.house_level = 10
	state.cats.clear()
	for index in state.cafe_slots.size():
		var cat: Dictionary = state.make_cat(index + 1, "猫", "金吉拉", "稀有", 10, "擅长猫咖")
		cat.level = 7
		cat.bond = 60
		state.cats.append(cat)
		state.put_at_cafe(index + 1, index)
	service.refresh_configuration()
	var full_rate: float = service.arrival_interval()
	state.house_level -= 1
	check(service.total_attraction() > 210 and service.arrival_interval() > full_rate,
		"A fully staffed cafe still benefits from the last house upgrade")
	state.house_level += 1
	state.cafe_level -= 1
	check(service.arrival_interval() > full_rate, "The last cafe level still increases demand")
	state.cafe_level += 1
	service.tick(1800)
	print("BALANCE 成熟猫咖 30min=", state.cafe_pending, " served=", service.daily.served, " fees=", service.daily.fees)
	check(state.cafe_pending > 0 and state.cafe_pending < int(prices.back()),
		"a developed cafe cannot fund the final expansion in half an hour")
	var away: Dictionary = service.resume(service.clock + 3600)
	print("BALANCE 成熟猫咖 offline60min=", away.income, " served=", away.served)
	check(away.served > 0 and away.income == away.sales + away.tips + away.fees,
		"Expanded cafe offline totals still match the receipt")

func _trial(label: String, count: int) -> int:
	var state := fresh(false)
	# Keep starter IDs and shift order aligned with the new-game save so the
	# random rolls match the ones a player actually receives.
	state.cats.assign([state.make_cat(2, "团子", "布偶", "良好", 2, "擅长猫咖"),
		state.make_cat(1, "奶糖", "英短", "普通", 1, "好喂养"),
		state.make_cat(3, "橘宝", "橘猫", "普通", 1, "亲人")])
	for i in count:
		if label in ["普通", "传说"]:
			state.cats[i] = state.make_cat(state.cats[i].id, "猫", "英短", label, 1, "好喂养")
		state.put_at_cafe(state.cats[i].id, i)
	state.last_saved_at = 100000
	var service = model(state)
	# An unchanged control keeps the starting-team benchmarks comparable over time.
	service.preferences_enabled = false
	var estimate: int = service.estimated_income()
	check(state.cafe_pending == 0 and service.customers.is_empty(), "forecast is side effect free for %s" % label)
	service.tick(1800)
	var income: int = state.cafe_pending
	print("BALANCE ", label, " estimated/min=", estimate, " 30min=", income, " visitors=", service.daily.visitors,
		" paid=", service.daily.served, " fees=", service.daily.fees, " interactions=", service.daily.interactions)
	if label in ["团子", "开局三只"]:
		_first_hour(count, label)
	return income

func _first_hour(count: int, label: String) -> void:
	var state := fresh(false)
	state.coins = 320
	state.cats.assign([state.make_cat(1, "奶糖", "英短", "普通", 1, "好喂养"),
		state.make_cat(2, "团子", "布偶", "良好", 2, "擅长猫咖"),
		state.make_cat(3, "橘宝", "橘猫", "普通", 1, "亲人")])
	for i in count:
		state.put_at_cafe([2, 1, 3][i], i)
	state.last_saved_at = 100000
	var service = model(state)
	service.preferences_enabled = false
	var milestones := []
	for minute in range(1, 61):
		service.tick(60)
		state.tick_cat_needs(60)
		state.collect_income()
		if state.house_level == state.cafe_level and state.house_level < 3:
			if state.upgrade_house(state.house_level):
				milestones.append(minute)
		elif state.cafe_level < state.house_level and service.expand():
			milestones.append(minute)
	print("BALANCE ", label, " 60min=", service.totals.income, " milestones=", milestones, " left=", state.coins)
	check(milestones.size() == 4 and state.coins == 320 + service.totals.income - 5050,
		"Reach both level threes through business alone with natural care decay: %s" % label)

func _preference_rules() -> void:
	var period := Preferences.PERIOD
	var start := 6 * period
	var state := fresh()
	state.last_saved_at = start + period - 5
	var service = model(state, state.last_saved_at)
	check(service.preference().id == "student" and service.preference_page() == "menu"
		and Preferences.minutes_left(service.clock) == 1 and Preferences.minutes_left(start) == 45,
		"six guest preferences repeat on a fixed 45-minute schedule")
	var estimated: int = service.estimated_income()
	service.preferences_enabled = false
	check(service.estimated_income() < estimated, "a matching menu increases the estimate without running any guests")
	service.preferences_enabled = true
	service.tick(2.0)
	var first: Dictionary = service.customers.front()
	service.set_menu("dessert")
	service.tick(90.0)
	var base: Dictionary = service.quote(first.type, first.menu, first.interaction_score, first.waited,
		first.get("fee", 0), first.get("tip_bonus", 0))
	check(first.paid and first.preference.id == "student" and first.menu == "standard"
		and first.bill.sales == base.sales + roundi(base.sales * .3) and first.bill.tips == base.tips
		and service.preference().id == "couple", "a menu switch and a rotation never reprice an existing order")
	var next: Dictionary = service.completed[1]
	base = service.quote(next.type, next.menu, next.interaction_score, next.waited, next.get("fee", 0), next.get("tip_bonus", 0))
	check(next.preference.id == "couple" and next.menu == "dessert" and next.bill.preference_bonus == roundi(base.sales * .4)
		and service.quote("regular", "standard", .8, 0, 0, 0, next.preference).preference_bonus == 0,
		"couples reward dessert only")
	var family := Preferences.at(start + 3 * period)
	var photo := Preferences.at(start + 2 * period)
	check(Preferences.matches(family, {"traits": ["聪明", "爱撒娇"]}) and Preferences.matches(family, {"trait": "亲人"})
		and not Preferences.matches(family, {"trait": "活泼"}) and Preferences.matches(photo, {"coat_variant": "雪白"})
		and Preferences.matches(photo, {"odd_eyes": true}) and not Preferences.matches(photo, {"coat_variant": ""}),
		"family preferences include secondary and legacy traits, photographers accept rare coats or odd eyes")
	var lover := Preferences.at(start + 4 * period)
	var vip := Preferences.at(start + 5 * period)
	check(not Preferences.matches(lover, {"bond": 59}) and Preferences.matches(lover, {"bond": 60})
		and not Preferences.matches(vip, {"quality": "良好"}) and Preferences.matches(vip, {"quality": "稀有"}),
		"bond and quality thresholds are inclusive")
	for index in range(2, 6):
		var solo := fresh(false)
		var host: Dictionary = solo.get_cat(1)
		host.bond = 60
		host.odd_eyes = true
		host.quality = "稀有"
		solo.put_at_cafe(1, 0)
		solo.last_saved_at = start + index * period
		var live = model(solo, solo.last_saved_at)
		var forecast: int = live.estimated_income()
		live.preferences_enabled = false
		check(forecast > live.estimated_income() and solo.cafe_pending == 0, "host preference affects forecast %d" % index)
		live.preferences_enabled = true
		live.tick(120)
		var favorite: Dictionary = live.completed.front()
		var ordinary: Dictionary = live.quote(favorite.type, favorite.menu, favorite.interaction_score,
			favorite.waited, favorite.fee, favorite.tip_bonus)
		var bonus := roundi(ordinary.fees * [0, 0, .50, .35, .40, 0][index]) if index < 5 else int(ordinary.tips)
		check(live.preference_page() == "shift" and favorite.bill.income == ordinary.income + bonus
			and favorite.bill.preference_bonus == bonus and bonus > 0 and live.daily.preference_bonus >= bonus
			and live.daily.fees == live.cat_stats(1).fees and live.daily.income == solo.cafe_pending
			and live.daily.income == live.daily.fees + live.daily.sales + live.daily.tips,
			"paid host preference is included exactly once in the correct source %d" % index)
	var online := fresh()
	var away := fresh()
	var boundary := start + period - 150
	online.last_saved_at = boundary
	away.last_saved_at = boundary
	var online_service = model(online, boundary)
	online_service.tick(300)
	var offline_service := Service.new(away)
	var report := offline_service.start(boundary + 300)
	check(online_service.totals == offline_service.totals and report.preference_bonus > 0
		and report.preference_bonus == online_service.daily.preference_bonus and report.income == away.cafe_pending
		and report.income == report.fees + report.sales + report.tips,
		"online and offline preferences match across a rotation without double-crediting the subtotal")

func _interaction_rules() -> void:
	for interrupted in [true, false]:
		var state := fresh()
		var service = model(state)
		var guest := Customer.create(99, "regular", Room.seat_position(0), "standard")
		guest.cat_id = 1
		guest.interaction_score = .9
		service.cat_actors[1].customer_id = guest.id
		Customer.change(guest, "interacting", .25)
		if interrupted:
			state.remove_from_cafe(0)
			service.refresh_configuration()
		var fee := 0 if interrupted else Economy.interaction_fee(state.get_cat(1))
		service._tick_customer(guest, .25, true)
		check(guest.state == "consuming" and state.cafe_pending == 0, "interaction alone never grants coins")
		if not interrupted:
			state.get_cat(1).bond = 100
			state.remove_from_cafe(0)
			service.refresh_configuration()
		service._pay(guest)
		service._pay(guest)
		check(service.daily.served == 1 and service.daily.fees == fee and service.cat_stats(1).fees == fee
			and service.cat_stats(2).fees == 0 and state.cafe_pending == guest.spend,
			"only a completed visit credits its original host once after a shift change")

func _run_rules() -> void:
	var empty := fresh(false)
	var empty_service = model(empty)
	empty_service.tick(180)
	check(empty_service.customers.is_empty() and empty.cafe_pending == 0 and empty_service.estimated_income() == 0, "no working cats means no visitors or revenue")
	var state := fresh()
	var service = model(state)
	var arrivals_valid := true
	var reservations_valid := true
	for index in 1000:
		var seating := {}
		for guest in service.customers:
			if guest["state"] == "seating":
				seating[guest["id"]] = int(guest["seat"])
		service.tick(.25)
		var seats := {}
		for guest in service.customers:
			if int(guest["seat"]) >= 0:
				if seats.has(int(guest["seat"])):
					reservations_valid = false
				seats[int(guest["seat"])] = true
			if seating.has(guest["id"]) and guest["state"] == "watching":
				if (guest["position"] as Vector2).distance_to(Room.seat_position(seating[guest["id"]])) > .01:
					arrivals_valid = false
	check(arrivals_valid, "seating changes state only after physically reaching the chair")
	check(reservations_valid, "a customer seat is never double-booked")
	check(not service.completed.is_empty(), "customers complete the full visit and leave")
	var full_visit := false
	for guest in service.completed:
		if guest["history"] == ["entering", "waiting", "seating", "watching", "interacting", "consuming", "checkout", "paying", "leaving"]:
			full_visit = true
	check(full_visit, "actual customer walks, meets a cat, consumes, checks out and leaves")
	check(int(service.totals["served"]) > 0 and int(service.totals["interactions"]) > 0, "cat meetings and completed orders are recorded")
	check(service.totals.fees > 0 and state.cafe_pending == int(service.totals.sales) + int(service.totals.tips) + int(service.totals.fees), "pending money equals menu sales, tips and paid interactions")
	check(service.cat_stats(1).fees + service.cat_stats(2).fees == service.totals.fees and
		service.cat_stats(1).visits + service.cat_stats(2).visits == service.totals.interactions, "per-cat attribution reconciles with cafe totals")
	var coins: int = state.coins
	var amount: int = state.collect_income()
	check(amount > 0 and state.coins == coins + amount and state.cafe_pending == 0, "collect transfers exactly the pending amount")
	check(state.collect_income() == 0 and state.coins == coins + amount, "repeated empty collect cannot create money")
	var visits: int = int(service.totals["visitors"])
	service.toggle_open()
	service.tick(120)
	check(int(service.totals["visitors"]) == visits and service.customers.is_empty(), "rest stops new guests and drains existing visitors")
	var rest_pending: int = state.cafe_pending
	service.tick(60)
	check(state.cafe_pending == rest_pending and service.estimated_income() == 0, "a resting cafe produces no continuing income")
	var unassigned := fresh()
	var unassigned_service = model(unassigned)
	unassigned_service.tick(25)
	unassigned.remove_from_cafe(0)
	unassigned.remove_from_cafe(1)
	var before: int = unassigned.cafe_pending
	unassigned_service.tick(60)
	check(unassigned_service.customers.is_empty() and unassigned.cafe_pending == before, "removing the final cat releases guests without unpaid phantom sales")
	var sick := fresh()
	sick.cats[0]["sick"] = true
	sick.cats[1]["treatment"] = true
	var sick_service = model(sick)
	sick_service.tick(60)
	check(sick_service.active_cats().is_empty() and sick.cafe_pending == 0, "sick and treated cats cannot serve or attract guests")
	var standard_interval: float = service.arrival_interval()
	service.set_menu("dessert")
	check(service.arrival_interval() > standard_interval, "dessert menu has higher prices and lower demand")
	var bill: Dictionary = service.quote("regular", "standard", .8)
	var dessert_bill: Dictionary = service.quote("regular", "dessert", .8)
	check(int(dessert_bill["income"]) > int(bill["income"]), "dessert pricing changes actual income")
	check(int(service.quote("vip", "standard", .8)["income"]) > int(bill["income"]), "VIP spending differs from regular guests")
	check(float(Customer.TYPES["vip"]["patience"]) < float(Customer.TYPES["cat_lover"]["patience"]), "VIP and cat lovers have different patience")
	var menu_interval: float = service.arrival_interval()
	var cash_before: int = state.coins
	check(service.start_promotion("photo_day") and state.coins == cash_before - 60, "promotion charges its stated cost once")
	check(service.arrival_interval() < menu_interval, "promotion increases arrivals instead of delaying them")
	check(not service.start_promotion("photo_day"), "active promotions cannot be accidentally bought twice")
	service.tick(601)
	check(service.promotion_definition().is_empty(), "promotion expires after ten minutes of simulated time")
	var context := fresh()
	var effect_service = model(context)
	var initial: Dictionary = effect_service.furniture_effects()
	context.furniture["cat_tree"] = 3
	context.furniture["bed"] = 3
	context.furniture["window"] = 3
	context.furniture["plant"] = 3
	context.furniture["coffee_table"] = 3
	var enhanced: Dictionary = effect_service.furniture_effects()
	for key in ["interaction", "rest", "environment", "photo_weight", "price", "demand"]:
		check(float(enhanced[key]) > float(initial[key]), "furniture effect works: " + key)
	effect_service.refresh_configuration()
	var cat: Dictionary = context.get_cat(1)
	cat["bond"] = 80
	var good: float = effect_service.interaction_score("cat_lover", cat)
	cat["health"] = 20
	cat["mood"] = 20
	cat["bond"] = 0
	var low: float = effect_service.interaction_score("cat_lover", cat)
	check(good > low and float(effect_service.quote("cat_lover", "standard", good)["rating"]) > float(effect_service.quote("cat_lover", "standard", low)["rating"]), "cat health, mood and bond change interaction ratings")
	var online := fresh()
	var online_service = model(online)
	online_service.tick(600)
	var offline := fresh()
	var offline_service := Service.new(offline)
	var offline_report: Dictionary = offline_service.start(100600)
	check(online.cafe_pending == offline.cafe_pending and online_service.totals == offline_service.totals, "online and offline run the same sales rules for equal elapsed time")
	check(online_service.daily.cats == offline_service.daily.cats and offline_report.fees == offline_service.daily.fees,
		"offline reporting credits the same cats")
	var reloaded := fresh(false)
	reloaded.load_game()
	check(reloaded.cafe_operation.daily.cats.get("1", {}).get("fees", 0) == offline_service.cat_stats(1).fees,
		"daily interaction income survives serialization")
	var paid_once: int = offline.cafe_pending
	offline_service.start(100600)
	var second_start := Service.new(offline)
	second_start.start(100600)
	check(offline.cafe_pending == paid_once, "restarting settlement does not grant the same offline income twice")
	check(int(offline_report.get("served", 0)) > 0, "offline report contains completed orders")
	var closed := fresh()
	closed.cafe_operation["is_open"] = false
	var closed_service := Service.new(closed)
	var closed_report: Dictionary = closed_service.start(100000 + 13 * 3600)
	check(int(closed_report["seconds"]) == 43200 and bool(closed_report["capped"]), "offline report applies the twelve-hour cap")
	check(closed.cafe_pending == 0 and int(closed_report["served"]) == 0, "closed cafes get no offline sales")
	check(service.customers.size() <= service.seat_capacity() + 4, "visible customers and queue remain bounded")
	var queued := fresh()
	var queue_service = model(queued)
	for index in 2:
		var occupant: Dictionary = Customer.create(800 + index, "regular", Room.seat_position(index), "standard")
		occupant["seat"] = index
		occupant["state"] = "consuming"
		occupant["timer"] = 100.0
		queue_service.customers.append(occupant)
	var impatient: Dictionary = Customer.create(900, "vip", Room.FOYER, "standard")
	impatient["state"] = "waiting"
	impatient["patience"] = 1.0
	queue_service.customers.append(impatient)
	queue_service.tick(25)
	check(bool(impatient["lost"]) and impatient["seat"] == -1 and not bool(impatient["paid"]), "a guest with no seat times out, leaves and does not pay")
	var before_day: Dictionary = queue_service.totals.duplicate()
	queue_service.clock = 172799.75
	queue_service.tick(.25)
	check(queue_service.daily["served"] == 0 and queue_service.daily.cats.is_empty() and queue_service.totals == before_day, "daily totals reset at day boundary while lifetime totals remain")

func _return_rules() -> void:
	check(Service.away_traffic(1800) == 1.0 and Service.away_traffic(3600) < 1.0
		and Service.away_traffic(3600) > Service.away_traffic(43200) and Service.away_traffic(43200) >= 0.25,
		"Short trips keep full traffic and longer absences taper gradually to a floor")
	var away := fresh()
	var long_break := Service.new(away)
	var receipt := long_break.start(107200)
	check(receipt.reduced_traffic and receipt.income > 0 and receipt.income == away.cafe_pending
		and receipt.income == receipt.fees + receipt.sales + receipt.tips,
		"Only arrivals taper, every completed order still pays in full")
	var pending: int = away.cafe_pending
	away.save_game()
	away.load_game()
	var again := Service.new(away)
	again.start(107200)
	check(away.cafe_pending == pending, "A saved long settlement cannot be paid twice")
	var rested := fresh()
	rested.offline_care(599)
	check(rested.cats[0].satiety == 70 and rested.cats[0].mood == 72, "short absences retain fractional care intervals")
	rested.offline_care(301)
	check(rested.cats[0].satiety == 69 and rested.cats[0].mood == 71, "offline hunger and mood use separate 10 and 15 minute clocks")
	rested.cats[1].satiety = 5
	rested.cats[1].mood = 8
	rested.offline_care(43200)
	check(rested.cats[0].satiety == 30 and rested.cats[0].mood == 40 and not rested.cats[0].sick,
		"overnight care has floors and cannot cause illness")
	check(rested.cats[1].satiety == 5 and rested.cats[1].mood == 8, "the floors do not restore existing low needs")
	for row in [[100,110,30],[90,110,30],[75,100,15],[60,100,0],[50,90,0],[30,90,-10],[1,75,-25],[0,60,-25]]:
		var cat := {"mood":row[0], "satiety":row[0]}
		check(Economy.efficiency(cat) == row[1] and Economy.tip_bonus(cat) == row[2], "care brackets at %d" % row[0])
	var state := fresh()
	state.cafe_level = 4
	for id in [3, 4, 5]:
		state.cats.append(state.make_cat(id, "布丁%d" % id, "英短", "良好", 1, "亲人"))
		state.cafe_slots.append(id)
	state.last_saved_at = 100000
	var copy := fresh()
	copy.cafe_level = state.cafe_level
	copy.cats = state.cats.duplicate(true)
	copy.cafe_slots.assign(state.cafe_slots)
	copy.last_saved_at = state.last_saved_at
	var direct := Service.new(state)
	var full := direct.start(101800)
	var staged := Service.new(copy)
	var report := staged.start(101800, true)
	check(staged.settling_offline and report.is_empty() and staged.settlement_percent() == 0, "long returns defer simulation until the scene has drawn")
	var frames := 0
	while staged.settling_offline and frames < 100:
		report = staged.advance_settlement(1)
		frames += 1
	check(frames > 1 and full == report and state.cafe_pending == copy.cafe_pending and state.cats == copy.cats,
		"splitting a return into short frames preserves the complete report, income and cats")
	check(report.letters == 3 and copy.events.size() == 3 and copy.events.all(func(event): return event.status == "待处理"),
		"an extended absence queues at most three real letters without answering them")
	check(report.star.fees == staged.cat_stats(report.star.id).fees and report.star.visits > 0 and report.star.rating > 0,
		"the star uses actual completed interactions during this absence")
	var income: int = copy.cafe_pending
	check(staged.resume(101800).is_empty() and staged.advance_settlement().is_empty() and copy.cafe_pending == income,
		"a repeated resume at the same time cannot add pending revenue")
	var cross := fresh()
	var offset := int(Time.get_time_zone_from_system().bias) * 60
	var midnight := 172800
	cross.last_daily_reset = midnight + offset
	cross.last_weekly_reset = midnight + offset - 86400
	cross.last_saved_at = midnight - 300
	var late := Service.new(cross)
	var overnight := late.start(midnight + 300)
	check(cross.tasks.daily_serve == late.daily.served and cross.tasks.weekly_serve == overnight.served
		and cross.tasks.daily_serve < cross.tasks.weekly_serve, "overnight guests count in the correct task periods")

func _tap(control: Control) -> void:
	var position := control.get_global_rect().get_center()
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = position
	down.pressed = true
	get_viewport().push_input(down, true)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = position
	up.pressed = false
	get_viewport().push_input(up, true)
	# Let the newly opened sheet finish wrapping text and fitting its scroll area.
	for frame in 3:
		await get_tree().process_frame

func _capture(filename: String) -> void:
	if capture_dir.is_empty():
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var result := get_viewport().get_texture().get_image().save_png(capture_dir.path_join(filename))
	if result != OK:
		push_error("Screenshot failed: %s" % filename)

func _seed_restart() -> void:
	var state := fresh()
	state.cats[0].name = "奶糖"
	state.cats[1].name = "团子"
	# Keep the shared management badge free of the expansion reminder.
	state.coins = 577
	state.cafe_pending = 17
	state.cafe_operation = Service.default_operation()
	state.cafe_operation["menu"] = "dessert"
	state.cafe_operation["next_visit"] = 120.0
	state.cafe_operation["last_settled_at"] = Time.get_unix_time_from_system() - 180
	state.save_game()
	var file := FileAccess.open(state.SAVE_PATH, FileAccess.READ)
	var payload: Dictionary = JSON.parse_string(file.get_as_text())
	check(not payload.has("customers"), "runtime customer objects never enter the save file")
	# Exercise the actual pre-manager save format through a fresh Godot process.
	file.close()
	payload.erase("manager")
	file = FileAccess.open(state.SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(payload))
	file.close()
	print("RESTART_FIXTURE_READY")

func _restart_and_ui() -> void:
	var state: Node = get_node("/root/GameState")
	check(state.coins == 577 and state.cafe_pending == 17, "a new Godot process restores coins and pending money")
	check(state.manager_level() >= 10 and not state.guide_active() and state.unlocked("adoption"),
		"Existing players keep their full set of features without a new-player prompt")
	check(String(state.cafe_operation["menu"]) == "dessert", "menu selection survives a real process restart")
	var main = load("res://main.tscn").instantiate()
	get_tree().root.add_child(main)
	main.set_process(false)
	var room = main.room_cats
	var actions: VBoxContainer = main.feature_actions
	var buttons: Dictionary = main.top_hud.buttons
	var close: Button = main.feature_panel.find_child("CloseFeature", true, false)
	var service = main.cafe_service
	await _tap(main.login_panel.find_children("*", "Button", true, false)[0])
	check(main._page == "return" and actions.has_node("WelcomeCollect"), "login shows the return receipt with a collect button")
	check(not main._back_management.visible and actions.has_node("WelcomeLetters") and state.Visits.pending(state).size() == 1,
		"Return receipt includes offline invitations and is independent of management")
	check(actions.has_node("WelcomeMarket") and actions.has_node("WelcomeHouse") and state.market_free()
		and state.market_cats.is_empty(), "Return shortcuts never generate or consume market stock before entry")
	var star := actions.find_child("WelcomeStar", true, false)
	if star:
		await _tap(star)
		check(main.cat_roster.visible and main.cat_roster.get_node("Profile").visible,
			"Touching the star opens its profile over the receipt")
		main.cat_roster.hide()
	main._room_urls = {"house": "unused"}
	main._room_request = HTTPRequest.new()
	main.add_child(main._room_request)
	main.open_house_action("market")
	check(main._pending_room == "house" and main._pending_action == "market" and main._page == "return",
		"Deferred house art preserves the requested destination")
	await _tap(close)
	check(main._pending_room.is_empty() and main._pending_action.is_empty() and main.scene_mode == "cafe",
		"Closing the receipt cancels its delayed room transition")
	main._room_request.queue_free()
	main._room_request = null
	main._room_urls = {}
	check(buttons.cafe.get_node("Hint").is_visible_in_tree(), "an unread offline report lights up the cafe shortcut after login")
	await _tap(buttons.cafe)
	check(actions.has_node("ManagementLinks/report/UnreadReport"), "Management keeps the unread report marked until opened")
	await _tap(actions.get_node("ManagementLinks/report"))
	check(main._page == "report" and main.feature_panel.visible and not state.cafe_operation.report_unread,
		"the management report opens the offline report and clears the unread flag")
	await _tap(main.feature_panel.find_child("BackToManagement", true, false))
	check(not actions.has_node("ManagementLinks/report/UnreadReport") and not buttons.cafe.get_node("Hint").visible,
		"Opening the report clears both reminders")
	check(main._page == "cafe" and room.is_visible_in_tree() and not actions.get_children().any(
		func(node): return node is Button and node.text.contains("查看店内客人")),
		"management keeps the live cafe in place with no duplicate visitor screen")
	check(state.cafe_pending > 17 and int(state.cafe_operation["last_report"]["served"]) > 0, "restart settles elapsed time into pending revenue")
	check(main.feature_body.text.contains("上岗 2 / 3") and main.feature_body.text.contains("在店 0 人")
		and main.feature_body.text.contains("等位 0 人") and main.feature_body.text.contains("客座 2 个"),
		"management shows staffing, live visits, queue and seat capacity")
	await _tap(actions.get_node("CafeToggle"))
	check(not bool(state.cafe_operation["is_open"]), "visible open/rest control is connected")
	await _tap(actions.get_node("CafeToggle"))
	check(bool(state.cafe_operation["is_open"]), "touch input can reopen the cafe")
	main._process(2.0)
	check(service.customers.size() == 1 and main.feature_body.text.contains("在店 1 人"),
		"live occupancy updates while management stays open")
	await _capture("cafe-management.png")
	await _tap(close)
	var previous_clock: float = service.clock
	service.clock = 6 * Preferences.PERIOD
	main.refresh_ui()
	await _tap(main.top_hud.get_node("GuestGroup"))
	check(main._page == "cafe" and actions.get_node("CafePreference").text.contains("学生客"),
		"the cafe's guest badge opens the current preference and today's extra income")
	await _tap(actions.get_node("CafePreference"))
	check(main._page == "menu" and actions.get_node("CafeMenu_standard").text.contains("+30%")
		and main.feature_body.text.contains("学生客"), "preference shortcut opens the matching menu")
	await _capture("cafe-student.png")
	service.clock += Preferences.PERIOD
	main.cafe_actions.tick(main)
	check(actions.get_node("CafeMenu_dessert").text.contains("+40%") and main.feature_body.text.contains("情侣客"),
		"open menu follows a guest rotation without changing the player's selection")
	await _tap(close)
	service.clock += 2 * Preferences.PERIOD
	main.refresh_ui()
	await _tap(buttons.cafe)
	await _tap(actions.get_node("CafePreference"))
	check(main._page == "shift" and actions.get_node("CafeSlot0/DetailsText").text.contains("亲子客喜欢"),
		"preference shortcut opens the shift and marks the matching cat")
	await _capture("cafe-family.png")
	await _tap(actions.get_node("CafeSlot2"))
	service.clock += 2 * Preferences.PERIOD
	main.cafe_actions.tick(main)
	check(actions.get_node("CafeAssign2").text.contains("贵宾客喜欢") and state.cafe_slots == [1, 2, -1],
		"rotation preserves an open assignment picker without auto-assigning any cat")
	await _capture("cafe-vip.png")
	service.clock = previous_clock
	main.refresh_ui()
	await _tap(close)
	await _tap(buttons.cafe)
	await _tap(actions.get_node("ManagementLinks/menu"))
	await _tap(actions.get_child(2))
	check(state.cafe_operation["menu"] == "cat_theme", "visible menu selector changes the operating menu")
	await _tap(main.feature_panel.find_child("BackToManagement", true, false))
	await _tap(actions.get_node("ManagementLinks/promo"))
	await _tap(actions.get_child(1))
	check(state.cafe_operation["promotion"] == "photo_day", "visible promotion button starts a paid activity")
	await _tap(close)
	main.set_process(true)
	var found_interaction := false
	for frame in 600:
		await get_tree().process_frame
		for guest in service.customers:
			if guest["state"] == "interacting" and float(guest.timer) < 3.5:
				found_interaction = true
				break
		if found_interaction:
			break
	main.set_process(false)
	check(found_interaction, "native scene receives a real interacting guest and cat")
	var scene_id: int = room.get_instance_id()
	main.refresh_ui()
	main.refresh_ui()
	check(main.room_cats.get_instance_id() == scene_id, "HUD refresh preserves the live cafe scene")
	check(buttons.income.get_global_rect().end.x <= 720 and buttons.income.get_global_rect().end.y <= 1140, "primary cafe controls fit the portrait viewport")
	await _capture("cafe-live.png")
	await _tap(buttons.cafe)
	await _tap(actions.get_node("ManagementLinks/report"))
	check(main.feature_panel.visible and main.feature_title.text == "营业报告", "touching report opens the actual report panel")
	await _capture("cafe-report.png")
	await _tap(close)
	var pending: int = state.cafe_pending
	var coins: int = state.coins
	await _tap(buttons.income)
	check(state.coins == coins + pending and state.cafe_pending == 0, "visible collect control transfers revenue exactly once")
	await _tap(buttons.shift)
	await _tap(actions.get_node("CafeSlot0/RemoveCat"))
	check(not state.get_cat(1)["at_cafe"] and not service.cat_actors.has(1), "visible cat removal releases its scene actor")
	service.clock = Time.get_unix_time_from_system() - 900
	state.cafe_operation.last_settled_at = service.clock
	main._process(900.0)
	check(service.settling_offline and main._settling.visible, "return progress covers the active panel until the receipt is ready")
	while service.settling_offline:
		main._process(.01)
	for frame in 3:
		await get_tree().process_frame
	check(main._page == "shift" and state.cafe_pending > 0, "resuming does not dismiss an active player choice")
	await _tap(close)
	main._process(0.0)
	check(main._page == "return" and int(state.cafe_operation.last_report.away_seconds) == 900,
		"a suspended browser gets one deferred report for the time not simulated")
	var due: int = state.cafe_pending
	for frame in 4:
		await get_tree().process_frame
	var receipt := actions.get_node("WelcomeCollect") as Button
	await _tap(receipt)
	await _tap(receipt)
	check(receipt.disabled and state.coins == coins + pending + due and state.cafe_pending == 0, "the receipt can credit the wallet only once")
	main._scroll.scroll_vertical = 10000
	for frame in 3:
		await get_tree().process_frame
	await _tap(actions.get_node("WelcomeMarket"))
	check(main.scene_mode == "house" and main._page == "market" and state.market_cats.size() == 6 and state.market_free(),
		"Touching the daily market takes the player to the house with a free refresh remaining")
	await _tap(close)
	main.switch_scene("cafe")
	main._process(.25)
	check(not main.feature_panel.visible and state.cafe_pending == 0, "closing a receipt does not repeat the settlement")
	state.start_dispatch_team([1, 2], 1, 30)
	for job in state.dispatches:
		job.finish = 0
	var wallet: int = state.coins
	service.clock = Time.get_unix_time_from_system() - 160
	state.cafe_operation.last_settled_at = service.clock
	main._process(.1)
	for frame in 4:
		await get_tree().process_frame
	var credited: int = state.coins
	check(credited > wallet and actions.has_node("WelcomeTrips") and state.cafe_pending > 0, "trips credit the wallet independently of cafe earnings")
	await _tap(actions.get_node("WelcomeTrips"))
	check(main.feature_title.text == "派遣收获" and state.coins == credited and state.process_dispatches() == 0,
		"opening a returned crew's breakdown from the cafe cannot pay the crew twice")
	main.queue_free()

func _seed_recovery() -> void:
	var state := fresh(false)
	state.cats[0].name = "奶糖"
	state.cats[1].name = "团子"
	state.cats[1].quality = "良好"
	state.cats.append(state.make_cat(3, "橘宝", "橘猫", "普通", 1, "亲人"))
	for cat in state.cats:
		cat.sick = true
		cat.health = 0
		cat.mood = 0
		cat.satiety = 0
		cat.at_cafe = false
	state.room_cleanliness = 0
	state.cafe_slots.assign([2, -1, -1])
	state.cafe_operation = {"is_open": true, "satisfaction": 0,
		"last_settled_at": Time.get_unix_time_from_system() - 1800,
		"last_report": {"seconds": 100, "served": 3, "income": 42, "tips": 4}}
	state.save_game()

func _recovery_and_ui() -> void:
	var state := get_node("/root/GameState")
	var cash: int = state.coins
	var pending: int = state.cafe_pending
	var food: int = state.food_stock
	var legacy_report: Dictionary = state.cafe_operation.last_report
	var main = load("res://main.tscn").instantiate()
	get_tree().root.add_child(main)
	var room = main.room_cats
	var actions: VBoxContainer = main.feature_actions
	var buttons: Dictionary = main.top_hud.buttons
	var close: Button = main.feature_panel.find_child("CloseFeature", true, false)
	var service = main.cafe_service
	await get_tree().process_frame
	await _tap(main.login_panel.find_children("*", "Button", true, false)[0])
	await _tap(buttons.cafe)
	check(state.cafe_slots == [-1, -1, -1] and state.cats.all(func(cat: Dictionary) -> bool: return cat.sick and not cat.at_cafe), "stale sick slots are cleared without silently curing or assigning any cat")
	check(service.cat_actors.is_empty() and service.customers.is_empty() and state.cafe_pending == pending, "an unstaffed save does not generate offline visitors or money")
	var quick: Button = actions.get_node("CafeQuickShift")
	check(quick.is_visible_in_tree() and quick.text.contains("治疗团子"), "a visible treatment action replaces the empty shop and is not obscured by an empty report")
	check(main.feature_body.text.contains("上岗 0 / 3") and room._visible_cats.is_empty(), "the roster does not claim that the sick cat is working")
	await _capture("cafe-recovery.png")
	await _tap(quick)
	check(state.get_cat(2).at_cafe and not state.get_cat(2).sick and state.cafe_slots[0] == 2 and state.treatment_slots.is_empty(), "one touch completes treatment and puts the selected cat on duty")
	check(state.coins == cash and state.food_stock == food and state.get_cat(1).sick and state.get_cat(3).sick, "recovery preserves coins, food and the other cats")
	check(service.cat_actors.has(2) and not actions.has_node("CafeQuickShift") and main.feature_body.text.contains("上岗 1 / 3"),
		"active actor, roster and recovery prompt agree after the touch")
	await _tap(close)

	# Leave main._process enabled: both the simulation and the drawing loop must run.
	var start_clock: float = service.clock
	var first_guest := -1.0
	var met_cat := false
	var entered := false
	var at_till := false
	var receipt := false
	var exited := false
	const Layout = preload("res://scripts/cafe_layout.gd")
	for frame in 600:
		await get_tree().process_frame
		if service.customers.is_empty():
			continue
		var guest: Dictionary = service.customers[0]
		var visitor: Dictionary = room._guests.get(guest.id, {})
		if visitor.is_empty() or room._visible_cats.is_empty() or not room.is_visible_in_tree():
			continue
		var cat: Dictionary = room._visible_cats[0]
		if first_guest < 0 and cat.id == 2:
			first_guest = service.clock - start_clock
		if not entered and visitor.mode == "entrance" and visitor.pos.x >= Layout.DOOR.x and room._door_open > .9:
			entered = true
			main._center_item(Layout.DOOR)
			await _capture("cafe-enter.png")
			main._center_item(main.PANORAMA_VIEW_SIZE * .5)
		if not at_till and visitor.action == "pay":
			at_till = visitor.pos == Layout.PAY_AT and visitor.facing > 0
			await _capture("cafe-checkout.png")
		if not receipt and guest.paid and not room._coins.is_empty():
			receipt = room._coins[0].pos == Layout.REGISTER and room._coins[0].amount == guest.spend
			await _capture("cafe-receipt.png")
		if not exited and visitor.mode == "exit" and visitor.pos.distance_to(Layout.DOOR) < 40 and room._door_open > .9:
			exited = true
			main._center_item(Layout.DOOR)
			await _capture("cafe-exit.png")
			main._center_item(main.PANORAMA_VIEW_SIZE * .5)
		if not met_cat and guest.state == "interacting" and cat.action == "pet" and visitor.action == "pet":
			met_cat = true
			var offset: Vector2 = cat.pos - visitor.pos
			check(cat.partner == guest.id and absf(offset.y) < 2 and absf(offset.x) >= 85 and absf(offset.x) < 108,
				"rendered actors meet side by side without covering one another")
			await _capture("cafe-recovered.png")
		if not service.completed.is_empty():
			break
	check(first_guest >= 0 and first_guest <= 2.0, "the normal scene loop displays both cat and guest within two seconds")
	check(entered and exited, "the first guest crosses the open door in both directions")
	check(at_till and receipt, "the guest faces the register to pay and the exact receipt appears over the till")
	check(met_cat and state.cafe_pending > pending and not service.completed.is_empty(), "the recovered shop completes an interaction, payment and departure in the normal scene loop")
	print("RECOVERY first_guest_seconds=", first_guest, " served=", service.daily.served, " pending_gain=", state.cafe_pending - pending)
	var restored := State.new()
	stores.append(restored)
	restored.load_game()
	check(restored.cafe_slots[0] == 2 and restored.get_cat(2).at_cafe and not restored.get_cat(2).sick, "recovery is saved and remains valid on reload")
	await _tap(buttons.shift)
	await _tap(actions.get_node("CafeFeed2"))
	check(state.food_stock == food - 1 and state.get_cat(2).satiety >= 15, "the working cat can be fed without leaving the cafe")
	var cleaning_price: int = state.cleaning_cost()
	await _tap(actions.get_node("CafeClean"))
	check(state.room_cleanliness == 100 and state.coins == cash - cleaning_price, "cleaning is a separate explicit purchase at the displayed price")
	check(not actions.has_node("CafeFeed2") and not actions.has_node("CafeClean"), "care shortcuts disappear when conditions recover")
	await _tap(close)
	state.cafe_operation.last_report = legacy_report
	await _tap(buttons.cafe)
	await _tap(actions.get_node("ManagementLinks/report"))
	check(main.feature_panel.visible and actions.get_child(1).text.contains("42 金币"), "legacy reports without sales and satisfaction fields can be opened")
	await _tap(close)
	await _tap(buttons.shift)
	await _tap(actions.get_node("CafeSlot1"))
	await _tap(actions.get_node("CafeAssign1"))
	check(state.cafe_slots[1] == 1 and service.cat_actors.has(1) and service.cat_actors.has(2), "an empty roster slot offers treatment for another sick cat")
	main.switch_scene("house")
	await get_tree().process_frame
	main.switch_scene("cafe")
	await get_tree().process_frame
	check(room.is_visible_in_tree() and room._visible_cats.any(func(cat): return cat.id == 2)
		and not main.feature_panel.visible, "returning from the house shows the recovered cat and the active shift")
	main.queue_free()
