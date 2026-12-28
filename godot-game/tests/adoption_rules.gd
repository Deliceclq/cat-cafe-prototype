extends RefCounted
## Run in the isolated cafe acceptance project, never against a player's save.

const State = preload("res://scripts/game_state.gd")
const Economy = preload("res://scripts/cafe_economy.gd")
const Adoption = preload("res://scripts/adoption.gd")

static func _requests(board: Array) -> Array:
	var rows := []
	for order in board:
		rows.append([order.id, order.family, order.need, int(order.bonus), order.cat.is_empty()])
	return rows

static func run(check: Callable) -> void:
	var state := State.new()
	var parent := state.make_cat(1, "奶糖", "英短", "普通", 1, "好喂养")
	parent.traits = ["好喂养", "爱干净", "活泼"]
	parent.trait_ranks = {"好喂养": 1, "爱干净": 1, "活泼": 1}
	state.cats.assign([parent, state.make_cat(2, "团子", "布偶", "良好", 2, "亲人"),
		state.make_cat(3, "橘宝", "橘猫", "普通", 1, "亲人")])
	state.put_at_cafe(2, 0)
	var board := state.adoption_board()
	_check_pairs(state, check)
	var day := Time.get_date_string_from_system()
	var ids := {}
	for order in board:
		if order.has_all(["id", "family", "need", "bonus", "cat"]) and not order.family.is_empty() \
				and not order.need.is_empty() and order.bonus > 0 and order.cat.is_empty():
			ids[order.id] = true
	var valid: bool = board.size() == 6 and ids.size() == 6 and state.adoptions.day == day
	check.call(valid, "Generate six distinct open family requests with requirements and a bonus")
	if not valid:
		state.free()
		return
	var original := _requests(board)
	state.save_game()
	state.adoptions = {}
	check.call(state.load_game() and _requests(state.adoption_board()) == original, "The same day's requests survive reloading")
	board = state.adoption_board()
	var kitten_order := str(board[0].id)
	var friendly_id := str(board[1].id)
	var before := state.coins
	check.call(not state.adoption_reason(board[0], state.get_cat(1)).is_empty()
		and state.complete_adoption(kitten_order, 1) == 0, "A starter cat cannot satisfy a home-bred kitten request")
	check.call(state.adoption_reason(board[1], state.get_cat(3)).is_empty()
		and not state.adoption_reason(board[1], state.get_cat(1)).is_empty()
		and state.complete_adoption(friendly_id, 1) == 0, "Match the requested personality and reject unsuitable cats")
	check.call(state.complete_adoption("missing", 3) == 0 and state.complete_adoption(friendly_id, 99) == 0,
		"Missing requests and missing cats cannot be handed over")
	check.call(not state.adoption_reason(board[1], state.get_cat(2)).is_empty()
		and state.complete_adoption(friendly_id, 2) == 0 and state.cafe_slots[0] == 2,
		"Adoption cannot take a cat off its cafe shift")
	var friendly := state.get_cat(3)
	for flag in ["sick", "treatment", "dispatching", "breeding"]:
		friendly[flag] = true
		check.call(not state.adoption_reason(board[1], friendly).is_empty()
			and state.complete_adoption(friendly_id, 3) == 0, "Recheck %s before handing over a selected cat" % flag)
		friendly[flag] = false
	check.call(state.coins == before and state.cats.size() == 3 and _requests(state.adoption_board()) == original,
		"Rejected handovers preserve the roster, balance and requests")

	# Exercise the first full-house loop using a real litter with both rare features.
	state.start_breeding(1, 3)
	state.breeding.finish = 0
	state.breeding.odds.eyes = 100
	for outcome in state.breeding.odds.outcomes:
		outcome.rate = 100
	state.process_breeding()
	state.reveal_birth()
	var id := state.last_kitten_id
	var baby := state.get_cat(id)
	check.call(state.free_cat_spaces() == 0 and state.adoption_reason(board[0], baby).is_empty(),
		"The first newborn has a matching request even in a full house")
	state.upgrade_cat(id, 1)
	var amount := Economy.sell_price(baby) + int(board[0].bonus)
	before = state.coins
	check.call(state.complete_adoption(kitten_order, id) == amount and state.coins == before + amount
		and baby.upgrade_spent > 0, "Pay the sale value including the upgrade refund plus the family bonus once")
	check.call(state.free_cat_spaces() == 1 and state.get_cat(id).is_empty() and not state.birth_unread
		and state.last_kitten_id == -1 and state.cafe_slots[0] == 2, "Release the slot and birth hint while preserving shifts")
	check.call(state.load_game() and state.coins == before + amount and state.get_cat(id).is_empty()
		and state.adoption_board()[0].cat.get("name") == baby.name, "Resume with the completed request and its cat snapshot")
	check.call(state.collected_breeds.has(baby.breed) and state.collected_coats.has(baby.breed)
		and state.collected_eyes.has(baby.breed) and state.next_cat_id() > id,
		"Keep coat and eye discoveries and retire the adopted cat's ID")
	check.call(state.adoption_mail.size() == 1 and state.deliver_adoption_mail() == 0,
		"First household schedules a delayed photo, not an immediate letter")
	state.adoption_mail[0].due = 0
	check.call(state.deliver_adoption_mail() == 1 and state.load_game() and state.deliver_adoption_mail() == 0
		and state.events[0].kind == "adoption" and state.events[0].cat.odd_eyes
		and state.events[0].cat.coat_variant == baby.coat_variant, "A delayed photo retains the kitten's look and arrives exactly once")
	check.call(state.resolve_event(int(state.events[0].id)) and state.coins == before + amount
		and not state.resolve_event(int(state.events[0].id)), "Reading a thank-you card cannot pay twice")
	var reserved := state.start_breeding(1, 3)
	check.call(reserved, "The released slot can be reserved for another litter")
	if not reserved:
		state.free()
		return
	state.breeding.finish = 0
	state.process_breeding()
	state.reveal_birth()
	id = state.last_kitten_id
	before = state.coins
	check.call(not state.adoption_reason(state.adoption_board()[0], state.get_cat(id)).is_empty()
		and state.complete_adoption(kitten_order, id) == 0 and state.coins == before and not state.get_cat(id).is_empty(),
		"A second eligible kitten cannot claim a completed request after reloading")
	_check_refills(state, id, kitten_order, check)
	before = state.coins

	state.adoptions.day = "2000-01-01"
	board = state.adoption_board()
	check.call(board.size() == 6 and state.adoptions.day == day and board.all(func(order): return order.cat.is_empty()),
		"A new calendar day resets all six requests")
	var stale_id := friendly_id.replace(day, "2000-01-01")
	check.call(stale_id != friendly_id and state.complete_adoption(stale_id, 3) == 0 and state.coins == before,
		"Yesterday's selection cannot complete today's request")
	state.cats.assign([state.get_cat(3)])
	state.reconcile_cafe_slots()
	check.call(not state.adoption_reason(board[1], state.get_cat(3)).is_empty()
		and state.complete_adoption(board[1].id, 3) == 0 and state.cats.size() == 1 and state.coins == before,
		"Keep the last cat even when the family would otherwise match")
	state.free()
	_check_basket_adoption(check)
	_check_timed_reward(check)

static func _check_timed_reward(check: Callable) -> void:
	var state := State.new()
	state.house_level = 10
	for id in range(1, 3):
		state.cats.append(state.make_cat(id, "阿金", "金吉拉", "良好", 10, "亲人"))
	var board := state.adoption_board()
	var order: Dictionary = board[0]
	state.breed_boosts = 1
	check.call(state.start_breeding(1, 2) and state.accelerate_breeding(), "Start a six-hour litter and apply a booster")
	state.breeding.finish = 0
	state.process_breeding()
	state.reveal_birth()
	var kitten := state.get_cat(state.last_kitten_id)
	var rate := Adoption.reward(order, kitten)
	check.call(kitten.birth_minutes == 360 and rate == 2208 + 359 * 150
		and Adoption.reward(board[3], kitten) == 8478 + 359 * 225
		and Adoption.reward(board[5], kitten) == int(board[5].bonus) + 359 * 300,
		"New family premiums use the original time and distinguish ordinary, advanced and rare requests")
	var old_order := order.duplicate()
	old_order.erase("minute_rate")
	var old_cat := kitten.duplicate()
	old_cat.erase("birth_minutes")
	check.call(Adoption.reward(old_order, kitten) == old_order.bonus and Adoption.reward(order, old_cat) == rate
		and Adoption.reward(order, state.get_cat(1)) == order.bonus, "Old orders keep their quote and market cats receive no breeding premium")
	var mixed := kitten.duplicate()
	mixed.tier = 1
	check.call(Adoption.reward(order, mixed) == 2208 + 359 * 75, "A low-tier mixed litter still receives time credit")
	var other := order.duplicate()
	other.id = "small-order"
	other.bonus = int(order.bonus) + 100
	other.erase("minute_rate")
	var offer := Adoption.best_offer(state, [other, order], kitten)
	var total := Economy.sell_price(kitten) + rate
	check.call(offer.order == order.id and offer.total == total and offer.bonus == rate,
		"The basket and return report rank eligible offers by the full quoted bonus")
	var before := state.coins
	state.save_game()
	check.call(state.load_game() and state.complete_adoption(order.id, kitten.id) == total
		and state.coins == before + total and state.adoptions.orders[0].paid == total
		and state.complete_adoption(order.id, kitten.id) == 0, "Reload and hand over at exactly the displayed price once")
	state.free()

static func _check_basket_adoption(check: Callable) -> void:
	var state := State.new()
	for id in range(1, 5):
		state.cats.append(state.make_cat(id, "点点", "英短", "普通", 1, "亲人"))
	var order: Dictionary = state.adoption_board()[0]
	var pair := Adoption.recommend(state, order)
	check.call(state.free_cat_spaces() == 0 and not pair.is_empty() and state.start_breeding(pair.ids[0], pair.ids[1]),
		"A family recommendation can start a pair at full capacity")
	state.breeding.finish = 0
	state.breeding.odds.eyes = 100
	state.breeding.odds.outcomes[0].rate = 100
	state.process_breeding()
	var kitten := state.last_kitten_id
	var before := state.coins
	check.call(state.complete_adoption(order.id, kitten) == 0 and not state.adoption_reason(order, state.pending_kitten).is_empty()
		and state.reveal_birth() and state.basket_ready() and Adoption.recommend(state, order).is_empty(),
		"Do not offer an unopened kitten, or recommend another litter while this kitten is waiting")
	var price := Economy.sell_price(state.pending_kitten) + int(order.bonus)
	check.call(state.complete_adoption("expired", kitten) == 0 and state.complete_adoption(state.adoption_board()[3].id, kitten) == 0
		and state.coins == before and state.adoption_reason(order, state.pending_kitten).is_empty(),
		"A stale or non-matching request leaves the kitten safely in its basket")
	check.call(state.complete_adoption(order.id, kitten) == price and state.load_game() and state.coins == before + price
		and state.cats.size() == 4 and state.last_kitten_id == -1 and state.pending_kitten.is_empty()
		and state.tasks.daily_adopt == 1 and state.adoption_mail.size() == 1 and state.adoption_mail[0].cat.odd_eyes
		and state.collected_coats.has("英短") and state.collected_eyes.has("英短")
		and state.complete_adoption(order.id, kitten) == 0 and state.sell_cat(kitten) == 0 and state.start_breeding(1, 2),
		"A direct basket handover pays once, retains album, task and photo progress, and frees the basket")
	state.free()

static func _check_pairs(state, check: Callable) -> void:
	var parent: Dictionary = state.get_cat(3)
	var friendly: Dictionary = state.adoptions.orders[1]
	var pick := Adoption.recommend(state, friendly)
	check.call(pick.get("ids") == [1, 3] and pick.focus == {"parent": 1, "tag": "亲人"} and pick.chance == 100,
		"Recommend free parents and pin the requested personality without starting a litter")
	var host: Dictionary = state.get_cat(2)
	host.treatment = true
	parent.dispatching = true
	parent.odd_eyes = true
	var eyes := Adoption.recommend(state, {"breed": "橘猫", "eyes": true})
	var quality := Adoption.recommend(state, {"breed": "橘猫", "quality": 2})
	check.call(eyes.get("chance") == 5.0 and quality.get("chance") == 5.0 and state.breeding.is_empty(),
		"Respect active dispatch and combine the breed split with eye or quality odds")
	state.coat_misses = {"英短": 5, "橘猫": 5}
	check.call(Adoption.recommend(state, {"coat": true}).get("chance") == 100,
		"Recommendations use the existing rare coat guarantee")
	state.coat_misses.clear()
	parent.sick = true
	check.call(Adoption.recommend(state, friendly).is_empty(), "Exclude sick and recovering parents from pairing")
	host.treatment = false
	check.call(Adoption.recommend(state, friendly).get("on_shift") == 1 and host.at_cafe,
		"Suggest a working parent if needed, but leave the shift untouched until confirmation")
	parent.sick = false
	parent.dispatching = false
	parent.erase("odd_eyes")
	check.call(Adoption.recommend(state, {"breed": "三花"}).is_empty() and state.adoptions.completed == 0,
		"Never promise a breed neither available parent can produce")

static func _check_refills(state, kitten_id: int, previous_id: String, check: Callable) -> void:
	var board: Array = state.adoption_board()
	var current := int(Time.get_unix_time_from_system())
	var due := int(board[0].next_at)
	var rest := _requests(board.slice(1))
	check.call(due > current and due <= current + 300 and not Adoption.refresh(state, due - 1),
		"An ordinary request waits five minutes from handover even after reload")
	var old: Dictionary = state.adoptions.duplicate(true)
	state.adoptions.erase("completed")
	board[0].erase("next_at")
	Adoption.refresh(state, current)
	check.call(state.adoptions.completed == 1 and board[0].id == previous_id and int(board[0].next_at) > current
		and _requests(board.slice(1)) == rest, "Migrate old snapshots without replacing open requests or repeating the first letter")
	state.adoptions = old
	state.adoptions.orders[0].next_at = current - 3600
	state.save_game()
	var before := int(state.coins)
	state.load_game()
	board = state.adoption_board()
	var new_id := str(board[0].id)
	check.call(new_id != previous_id and board[0].cat.is_empty() and _requests(board.slice(1)) == rest
		and not Adoption.refresh(state, current + 3600) and state.complete_adoption(previous_id, kitten_id) == 0
		and state.coins == before, "An offline refill replaces only the completed slot once and invalidates stale confirmations")
	check.call(state.complete_adoption(new_id, kitten_id) > 0 and state.adoptions.completed == 2
		and state.adoption_mail.all(func(item): return int(item.due) >= current + 1200),
		"Completing a replacement pays once and cannot trigger another guaranteed ten-minute photo")
	for i in range(1, 6):
		board[i].cat = {"name": "测试"}
		Adoption.complete(state, board[i], current)
	check.call(board[1].next_at == current + 300 and board[2].next_at == current + 300,
		"Both ordinary personality and breed slots use the same five-minute cooldown")
	var advanced_due := int(board[3].next_at)
	var rare_id: String = board[5].id
	Adoption.refresh(state, advanced_due - 1)
	check.call(advanced_due == current + 1800 and board[3].cat.has("name") and board[4].cat.has("name")
		and board[2].cat.is_empty(), "Advanced requests wait for thirty minutes independently of ordinary requests")
	Adoption.refresh(state, advanced_due + 3600)
	var families := {}
	for order in board:
		families[order.family] = true
	check.call(families.size() == 6 and board.slice(0, 5).all(func(order): return order.cat.is_empty() and order.born)
		and board[5].id == rare_id and board[5].cat.has("name"),
		"Refills rotate households, require homegrown kittens and preserve the daily rare request")
	var level := int(state.house_level)
	state.house_level = 10
	board[0].cat = {"name": "测试"}
	Adoption.complete(state, board[0], current)
	Adoption.refresh(state, current + 300)
	check.call(Adoption.reward(board[0], {"tier": 1, "birth_minutes": 1, "parents": [{}, {}]}) == 96 and int(board[0].round) == 3,
		"Easy repeat requests do not scale to a ten-tier payout for one-minute kittens")
	var high := Adoption.generate(state, "2027-01-01")
	var rare := 2916 if high.orders[5].has("eyes") else 1416
	check.call(high.orders[0].bonus == 96 * 23 and high.orders[3].bonus == 8478
		and high.orders[4].bonus == 10488 and high.orders[5].bonus == roundi(rare * 23 * 1.9),
		"Only advanced and rare new orders get the cattery premium")
	var old_offer: int = board[3].bonus
	board[4].cat = {"name": "测试"}
	Adoption.complete(state, board[4], current)
	Adoption.refresh(state, current + 1800)
	check.call(board[4].bonus == 1368 and board[4].stars == 5 and board[3].bonus == old_offer,
		"A repeat five-star requirement uses its difficulty limit without repricing other slots")
	state.house_level = level
