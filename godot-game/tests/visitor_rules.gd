extends RefCounted
## Exercise the same invitation and save paths as the live scene.
const State = preload("res://scripts/game_state.gd")
const Service = preload("res://scripts/cafe_service.gd")
const Visits = preload("res://scripts/visitor_events.gd")

static func _offer(state, key: String) -> int:
	Visits.invite(state, key)
	return int(state.events.front().id)

static func run(check: Callable) -> void:
	var state := State.new()
	state.cats.assign([state.make_cat(1, "奶糖", "英短", "普通", 1, "亲人"),
		state.make_cat(2, "团子", "布偶", "良好", 2, "亲人")])
	state.put_at_cafe(1, 0)
	var service := Service.new(state)
	service.start(100000)
	var op := state.cafe_operation
	op.open_seconds = 5000.0
	check.call(Visits.advance(state) == 0 and op.next_visit >= 5180 and op.next_visit <= 5360,
		"Older saves receive a fresh three to six minute wait")
	op.is_open = false
	service.tick(365)
	check.call(op.open_seconds == 5000 and Visits.advance(state) == 0, "Closing the cafe pauses visitor requests")
	op.is_open = true
	op.open_seconds = op.next_visit - 1
	check.call(Visits.advance(state) == 0, "No visitor before the due time")
	op.open_seconds += 1
	check.call(Visits.advance(state) == 1, "The first invitation arrives at the due time")
	state.queue_event("常客", "", 0, {"kind":"regular"})
	state.queue_event("照片", "", 0, {"kind":"adoption"})
	op.open_seconds += 43200
	check.call(Visits.advance(state) == 2 and Visits.pending(state).size() == 3 and state.events.size() == 5,
		"Offline trips fill only three slots and leave other letters untouched")
	var distinct := {}
	for event in Visits.pending(state):
		distinct[event.offer] = true
	check.call(distinct.size() == 3, "No offer repeats in the inbox")
	var refused := int(Visits.pending(state).front().id)
	var cash := state.coins
	check.call(not state.resolve_event(refused) and state.resolve_event(refused, false)
		and state.coins == cash and Visits.advance(state) == 0, "Generic accept never bypasses choices or queues a backlog")
	state.events.clear()
	var photo := _offer(state, "photo")
	var manager_xp := state.manager_xp()
	state.cats[0].odd_eyes = true
	state.cats[0].sick = true
	check.call(not Visits.finish(state, photo, [1]), "Recheck availability at confirmation")
	state.cats[0].sick = false
	check.call(Visits.finish(state, photo, [1]) and state.coins == cash + 105, "Odd eyes earn the photo bonus")
	check.call(state.load_game() and not Visits.finish(state, photo, [1]) and state.coins == cash + 105,
		"Reopening a completed photo cannot pay twice")
	check.call(state.manager_xp() == manager_xp + 5, "Only a successful photo pays manager experience once")
	cash = state.coins
	var birthday := _offer(state, "birthday")
	check.call(not Visits.finish(state, birthday, [1, 1]) and not Visits.finish(state, birthday, [2])
		and not Visits.finish(state, birthday, [1, 4]), "A party needs two distinct available cats")
	check.call(Visits.finish(state, birthday, [1, 2]) and state.coins == cash + 150, "Both friendly cats earn the bonus")
	var fan := _offer(state, "fan")
	state.cats[0].regular = {"stage": 1}
	cash = state.coins
	check.call(not Visits.finish(state, fan, [2]) and Visits.finish(state, fan, [1])
		and state.coins == cash + 100 and state.cats[0].bond == 4, "A fan needs a host and recognizes a regular")
	var play := _offer(state, "play")
	state.toy_uses = 0
	check.call(not Visits.finish(state, play, [2]), "Missing supplies leave the invitation pending")
	state.toy_uses = 1
	check.call(Visits.finish(state, play, [2]) and state.toy_uses == 0 and state.cats[1].bond == 8
		and state.cats[1].mood == 84, "Play consumes one toy and grants the promised mood and bond")
	state.tasks.wish_action = "play"
	state.tasks.wish_cat = 2
	state.toy_uses = 1
	check.call(Visits.finish(state, _offer(state, "play"), [2]) and state.cats[1].bond == 19
		and state.toy_uses == 0 and state.care_wish().is_empty(),
		"A matched play invitation consumes one toy and one care wish")
	var dessert := _offer(state, "dessert")
	cash = state.coins
	state.cafe_operation.is_open = false
	check.call(not Visits.finish(state, dessert, []), "Cannot serve dessert while closed")
	state.cafe_operation.is_open = true
	check.call(Visits.finish(state, dessert, []) and state.cafe_operation.menu == "dessert" and state.coins == cash + 75,
		"The dessert offer switches the operating menu")
	var rep := state.reputation
	state.coins = 0
	var table := _offer(state, "table")
	check.call(not Visits.finish(state, table, []) and Visits.finish(state, table, [], false, 1)
		and state.reputation == rep + 1, "A player can fix the table for free")
	state.coins = 165
	check.call(Visits.finish(state, _offer(state, "table"), []) and state.coins == 135
		and state.reputation == rep + 3, "A professional repair spends 30 coins")
	var market := _offer(state, "market")
	var stock := state.food_stock
	check.call(Visits.finish(state, market, [], false, 1) and not Visits.finish(state, market, [])
		and state.coins == 45 and state.toy_uses == 3 and state.food_stock == stock, "One deal per merchant")
	market = _offer(state, "market")
	check.call(not Visits.finish(state, market, [], false, 1) and Visits.finish(state, market, [])
		and state.food_stock == stock + 3 and state.coins == 0, "A failed purchase can be retried with a cheaper deal")
	var show := _offer(state, "show")
	var reward := int(state.dispatch_quote(state.cats[0], 2).reward) + 95
	check.call(Visits.finish(state, show, [1]) and state.coins == 0 and state.cats[0].at_cafe
		and state.cats[0].satiety == 61 and state.dispatches[0].minutes == 5, "Show leaves the shift intact and defers payment")
	check.call(not state.start_dispatch(2, 2) and state.process_dispatches() == 0, "An exhibition occupies its route")
	state.dispatches[0].finish = 0
	check.call(state.process_dispatches() == reward and state.coins == reward and state.process_dispatches() == 0
		and not state.cats[0].dispatching, "The show pays its dispatch and invitation bonus exactly once")
	state.cafe_level = 5
	var middle := _offer(state, "photo")
	var offer: Dictionary = state.events.front()
	check.call(offer.reward == 306 and "188 金币" in offer.description and Visits.quote(state, offer, [1]) == 494,
		"A developed cafe earns more for the invitation and the matching cat")
	state.cafe_level = 10
	state.save_game()
	cash = state.coins
	check.call(state.load_game() and Visits.finish(state, middle, [1]) and state.coins == cash + 494,
		"Saving and expanding the cafe do not reprice a pending offer")
	var late := _offer(state, "photo")
	check.call(Visits.quote(state, state.events.front(), [1]) == 11280 and Visits.finish(state, late, [1])
		and state.coins == cash + 494 + 11280, "New photo fees grow with the cafe and match the selection preview")
	state.queue_event("摄影师来访", "旧邀请", 65, {"kind": "visit", "offer": "photo"})
	check.call(Visits.quote(state, state.events.front(), [1]) == 105,
		"Pre-update invitations retain their original flat cat bonus")
	state.cafe_level = 5
	state.manager.xp = State.Manager.threshold(60)
	photo = _offer(state, "photo")
	offer = state.events.front()
	check.call(offer.reward == 383 and "236 金币" in offer.description and Visits.quote(state, offer, [1]) == 619,
		"A level-60 manager improves both parts of a level-five cafe photo fee by 25 percent")
	show = _offer(state, "show")
	state.manager.xp = State.Manager.threshold(160)
	state.save_game()
	cash = state.coins
	check.call(state.load_game() and Visits.finish(state, photo, [1]) and state.coins == cash + 619,
		"Manager growth after an invitation cannot change its saved fee or matching bonus")
	reward = int(state.dispatch_quote(state.cats[0], 2).reward) + 560
	check.call(Visits.finish(state, show, [1]) and state.dispatches.front().reward == reward,
		"The show combines its locked invitation with the updated dispatch quote at departure")
	state.free()
	_late_invitations(check)

static func _late_invitations(check: Callable) -> void:
	var state := State.new()
	state.manager.xp = State.Manager.threshold(5000)
	state.cafe_level = 10
	state.cats.assign([state.make_cat(1, "奶糖", "英短", "普通", 1, "亲人"),
		state.make_cat(2, "团子", "布偶", "良好", 2, "亲人")])
	var previous := 0
	for level in range(1, State.Progression.RELEASE_LEVEL + 1):
		var percent := State.Progression.visit_percent(level, state.manager_level())
		check.call(percent > previous, "Invitation fees rise at cafe level %d" % level)
		previous = percent
	check.call(State.Progression.visit_percent(1, 5) == 100 and State.Progression.visit_percent(3, 10) == 200,
		"Early invitations count only expansions already completed")
	var fees := {"photo": 10475, "birthday": 14504, "dessert": 12086, "fan": 9669, "show": 15309,
		"play": 0, "table": 0, "market": 0}
	for key in fees:
		_offer(state, key)
		check.call(state.events.front().reward == fees[key], "Late cafe base fee for " + key)
		if key == "photo":
			state.cats[0].odd_eyes = true
			state.cats[0].coat_variant = "限定色"
			check.call(Visits.quote(state, state.events.front(), [1]) == 16921,
				"Two matching appearance traits count only once")
	var party := _offer(state, "birthday")
	var cash := state.coins
	check.call(Visits.quote(state, state.events.front(), [1, 2]) == 24174
		and Visits.finish(state, party, [1, 2]) and not Visits.finish(state, party, [1, 2])
		and state.coins == cash + 24174, "A full late-game birthday pays both bonuses exactly once")
	state.free()
