extends RefCounted
## Run from cafe_acceptance.gd in its disposable user:// directory.

const State = preload("res://scripts/game_state.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Economy = preload("res://scripts/cafe_economy.gd")
const Nursery = preload("res://scripts/breeding_view.gd")
const ReturnView = preload("res://scripts/return_view.gd")
const Service = preload("res://scripts/cafe_service.gd")

static func run(check: Callable) -> void:
	var state := State.new()
	var a := state.make_cat(1, "奶糖", "英短", "普通", 1, "亲人")
	var b := state.make_cat(2, "橘宝", "橘猫", "普通", 1, "亲人")
	for parent in [a, b]:
		parent.traits = ["亲人", "独立", "活泼"]
		parent.trait_ranks = {"亲人": 1, "独立": 2, "活泼": 1}
	state.cats.assign([a, b])
	var focus := {"parent": 1, "tag": "独立"}
	var odds := Breeding.forecast(state, a, b)
	check.call(odds.eyes == 3 and odds.improve and odds.outcomes == [
		{"breed": "英短", "rate": 8}, {"breed": "橘猫", "rate": 8}
	], "Only the parents' breeds appear with independent baseline coat and eye odds")
	check.call(state.BREEDS.all(func(kind): return not Breeding.rare_name(kind).is_empty() and Breeding.rare_color(kind) != Color.WHITE),
		"All thirty breeds have a named rare coat and colour")
	_check_bonuses(state, check)
	_check_potential(check)
	_check_care(check)
	_check_goals(check)
	check.call(not state.start_breeding(1, 1) and not state.start_breeding(1, 2, {"parent": 1, "tag": "贪吃"})
		and not state.start_breeding(1, 2, {"parent": 2, "tag": "独立"}), "Reject self-pairs and forged focus tags")
	var coins := state.coins
	check.call(state.start_breeding(1, 2, focus) and not state.process_breeding() and state.free_cat_spaces() == 1
		and not state.put_at_cafe(1, 0) and state.start_dispatch(2, 0) and state.sell_cat(2) == 0,
		"Reserve space, lock parents out of shifts and allow a parallel dispatch")
	check.call(state.cancel_breeding() and not a.breeding and not b.breeding and state.coins == coins
		and b.dispatching and state.free_cat_spaces() == 2 and state.coat_misses.is_empty(), "Cancel without interrupting dispatch or advancing guarantees")

	b.breed = "布偶"
	a.breed = "缅因"
	check.call(not state.start_breeding(1, 2), "Two locked parent breeds cannot bypass the house unlock")
	a.breed = "英短"
	check.call(Breeding.forecast(state, a, b).outcomes == [{"breed": "英短", "rate": 8}],
		"A gifted higher-tier cat cannot pass down its locked breed")
	b.breed = "蓝猫"
	a.odd_eyes = true
	a.coat_variant = Breeding.rare_name("英短")
	a.traits.append("擅长繁育")
	a.trait_ranks["擅长繁育"] = 2
	odds = Breeding.forecast(state, a, b)
	check.call(odds.eyes == 10 and odds.outcomes == [{"breed": "英短", "rate": 30}],
		"Aliases count as the same breed and matching coat, skill and eyes improve the forecast")
	a.erase("odd_eyes")
	a.erase("coat_variant")
	state.coat_misses = {"英短": Breeding.GUARANTEE - 1, "橘猫": 2}
	check.call(state.start_breeding(1, 2, focus) and state.breeding.odds.outcomes[0].rate == 100,
		"Five misses for this breed guarantee the sixth coat")
	# Test the two independent appearance rolls together without relying on chance.
	state.breeding.odds.eyes = 100
	var expected := Breeding.newborn(state, 3, [a, b], state.breeding)
	state.save_game()
	check.call(state.load_game() and state.get_cat(2).dispatching and state.free_cat_spaces() == 1 and state.breeding.focus.tag == "独立",
		"Restore a running pair, reserved capacity and selected inheritance")
	state.breeding.finish = 0
	check.call(state.process_breeding() and not state.process_breeding() and state.cats.size() == 2
		and state.coins == coins and state.last_kitten_id == 3 and state.birth_unread and state.next_cat_id() > 3,
		"Resolve a saved litter exactly once and reserve its ID")
	check.call(state.load_game() and state.cats.size() == 2 and state.free_cat_spaces() == 1
		and not state.get_cat(1).breeding and not state.get_cat(2).breeding and state.birth_unread
		and state.coat_misses["英短"] == 5 and not state.collected_eyes.has("英短") and state.tasks.daily_breed == 1,
		"An unopened basket releases the parents without revealing the result on reload")
	check.call(Nursery.new_discoveries(state) == PackedStringArray(["限定色", "异瞳"])
		and ReturnView.litter_goal(state).key == "Birth" and not state.collected_coats.has("英短"),
		"Recommend opening the basket without publishing its two first-time album entries")
	check.call(not state.start_breeding(1, 2) and state.reveal_birth() and not state.reveal_birth()
		and state.cats.size() == 3 and not state.birth_unread and state.tasks.daily_breed == 1,
		"An unopened kitten cannot be overwritten or collected twice")
	var kitten := state.get_cat(3)
	check.call(Nursery.new_discoveries(state).is_empty() and ReturnView.litter_goal(state).is_empty(),
		"Opening the basket consumes its announcement, not the stored discoveries")
	check.call(state.get_cat(2).dispatching and state.sell_cat(2) == 0, "An active dispatch prevents a sale after the birth")
	check.call(kitten.traits == expected.traits and kitten.quality == expected.quality and kitten.trait_ranks == expected.trait_ranks
		and is_equal_approx(kitten.attraction_roll, expected.attraction_roll)
		and kitten.odd_eyes and kitten.coat_variant == Breeding.rare_name("英短"), "Reload never rerolls breeding results")
	check.call(kitten.parents.size() == 2 and kitten.parents[0].name == "橘宝" and kitten.parents[0].tag == "独立"
		and kitten.parents[1].name == "奶糖" and kitten.parents[1].tag != "独立" and kitten.trait_ranks["独立"] == 2
		and kitten.traits.size() == 3 and kitten.traits.has(kitten.parents[1].tag),
		"Keep the chosen parent's ranked tag and a different tag from the other parent")
	check.call(state.coat_misses["英短"] == 0 and state.coat_misses["橘猫"] == 2 and not state.get_cat(1).breeding
		and not state.get_cat(2).breeding, "Release parents and reset only the successful breed's counter")
	check.call(state.sell_cat(3) > 0 and state.load_game() and state.collected_coats.has("英短") and state.collected_eyes.has("英短")
		and not state.birth_unread and state.next_cat_id() > 3, "Preserve discoveries and never assign a sold kitten's ID again")
	check.call(state.start_breeding(1, 2), "Allow automatic inheritance without a focus tag")
	state.breeding.finish = 0
	state.breeding.odds.outcomes[0].rate = 0
	check.call(state.process_breeding() and state.reveal_birth() and state.coat_misses["英短"] == 1 and state.coat_misses["橘猫"] == 2,
		"Only the newborn's own breed advances its guarantee after a miss")
	state.breeding = {"first": 1, "second": 2, "finish": 0}
	check.call(state.process_breeding() and state.reveal_birth() and state.cats.back().parents.size() == 2, "Resolve pre-upgrade jobs with no forecast or seed")
	state.birth_unread = true
	state.save_game()
	check.call(state.load_game() and state.reveal_birth() and state.cats.size() == 4, "A legacy birth announcement does not duplicate its kitten")
	_check_basket(state, check)

	var high := state.make_cat(5, "小云", "金吉拉", "传说", 10, "擅长派遣")
	odds = Breeding.forecast(state, a, high)
	var child := Breeding.newborn(state, 6, [a, high], {"roll": 83, "odds": odds, "focus": {"parent": 1, "tag": "擅长派遣"}})
	check.call(odds.qualities == [1, 2] and not odds.improve and child.breed == "英短"
		and child.trait_ranks["擅长派遣"] == state.quality_rank(child.quality) + 1,
		"Cap both quality and inherited tag ranks when a legacy parent exceeds the house level")
	state.house_level = 10
	var other := state.make_cat(6, "朵朵", "沙特尔猫", "传说", 10, "擅长派遣")
	odds = Breeding.forecast(state, high, other)
	var valid := true
	var kinds := {}
	for roll in 32:
		child = Breeding.newborn(state, 7, [high, other], {"roll": roll, "odds": odds})
		kinds[child.breed] = true
		if child.quality != "传说" or child.traits.size() != 6 or child.trait_ranks.size() != 6:
			valid = false
	check.call(valid and not odds.improve and kinds.size() == 2 and kinds.has("金吉拉") and kinds.has("沙特尔猫"),
		"Both unlocked parent breeds can appear with six distinct tags and no quality overflow")
	state.cats.assign([high, other])
	check.call(state.start_breeding(5, 6) and not state.accelerate_breeding(), "An empty inventory cannot speed up a litter")
	state.breed_boosts = 4
	var finish := float(state.breeding.finish)
	var saved := roundi(int(state.breeding.odds.seconds) * .1)
	check.call(saved == 2160 and state.accelerate_breeding() and state.load_game() and absf(float(state.breeding.finish) - finish + saved) < .01
		and state.breed_boosts == 3 and state.breeding.boosts_used == 1, "Use ten percent of the confirmed duration and persist the charge")
	check.call(state.accelerate_breeding() and state.accelerate_breeding() and state.load_game()
		and not state.accelerate_breeding() and state.breed_boosts == 1 and absf(float(state.breeding.finish) - finish + 3 * saved) < .01,
		"Three equal reductions are the limit, including across reloads")
	check.call(state.cancel_breeding() and state.start_breeding(5, 6), "New parents can use their own three charges")
	state.breeding.finish = Time.get_unix_time_from_system() + 100
	check.call(state.accelerate_breeding() and state.breed_boosts == 0 and not state.accelerate_breeding()
		and state.breeding.is_empty() and state.reveal_birth(), "A speedup covers the final minutes without a second charge")
	var price := state.boost_price("breed")
	state.coins = price - 1
	check.call(price > state.BOOST_PRICES.breed and not state.buy_boost("breed") and not state.buy_boost("missing")
		and state.coins == price - 1 and state.boost_price("clinic") == state.BOOST_PRICES.clinic,
		"Only the breeding price scales with house level. Never charge an invalid or unaffordable purchase")
	state.coins = price
	check.call(state.buy_boost("breed") and state.coins == 0 and state.breed_boosts == 1,
		"The shop charge and the quoted house-level price agree")
	state.breeding = {"first": 5, "second": 6, "finish": Time.get_unix_time_from_system() + 600}
	state.save_game()
	check.call(state.load_game() and Breeding.boost_seconds(state.breeding) == 60 and state.accelerate_breeding()
		and state.load_game() and Breeding.boost_seconds(state.breeding) == 60,
		"Legacy jobs without a forecast take one snapshot and keep it after consuming a boost")
	state.free()

static func _check_potential(check: Callable) -> void:
	var state := State.new()
	state.house_level = 10
	var a := state.make_cat(1, "奶糖", "英短", "普通", 1, "亲人")
	var b := state.make_cat(2, "月亮", "金吉拉", "传说", 10, "安静")
	a.attraction_roll = 1.04
	b.attraction_roll = 1.095
	var high := Breeding.forecast(state, a, b)
	a.level = Economy.MAX_LEVEL
	b.coat_variant = "月桂金"
	b.odd_eyes = true
	check.call(is_equal_approx(high.parent_potential, 0.75)
		and is_equal_approx(Breeding.forecast(state, b, a).parent_potential, 0.75)
		and is_equal_approx(Economy.potential({"tier": 10}), 0.5),
		"Compare rolled attraction within each tier and quality, excluding training and special appearances")
	# Mutating live parents must not overwrite the first forecast.
	a.attraction_roll = 0.92
	b.attraction_roll = 0.81
	var low := Breeding.forecast(state, a, b)
	var in_range := true
	var high_quartile := 0
	var low_quartile := 0
	for roll in 128:
		var child := Breeding.newborn(state, 3, [a, b], {"roll": roll, "odds": high})
		var other := Breeding.newborn(state, 3, [a, b], {"roll": roll, "odds": low})
		var bounds := Economy.attraction_range(child)
		if Economy.initial_attraction(child) < bounds[0] - 0.001 or Economy.initial_attraction(child) > bounds[1] + 0.001:
			in_range = false
		high_quartile += int(Economy.potential(child) > 0.75)
		low_quartile += int(Economy.potential(other) > 0.75)
	check.call(in_range and high_quartile > low_quartile and low_quartile > 0 and high_quartile < 128,
		"Better parents improve upper-quartile odds within the child's range and even low rolls can be surpassed")
	var legacy := high.duplicate(true)
	legacy.erase("parent_potential")
	var old := Breeding.newborn(state, 3, [a, b], {"roll": 30, "odds": legacy})
	var current := Breeding.newborn(state, 3, [a, b], {"roll": 30, "odds": high})
	var original := state.make_cat(3, "小奶猫", old.breed, old.quality, old.tier, "亲人")
	check.call(old.attraction_roll == original.attraction_roll and old.quality == current.quality and old.breed == current.breed
		and old.traits == current.traits and old.coat_variant == current.coat_variant and old.odd_eyes == current.odd_eyes,
		"Legacy litters keep their original attraction and inheritance never shifts other random rolls")
	state.free()

	var cat := {"quality": "传说", "tier": 10, "level": 2, "health": 49}
	var base := (55 * 1.40 + 2) * 0.8
	var price := Economy.sell_price(cat)
	var fee := Economy.interaction_fee(cat)
	for bonus in [0, 8, 12, 25]:
		cat.coat_variant = "月桂金" if bonus in [8, 25] else ""
		cat.odd_eyes = bonus in [12, 25]
		check.call(Economy.appearance_bonus(cat) == bonus
			and is_equal_approx(Economy.attraction(cat), snappedf(base * (1.0 + bonus / 100.0), 0.01))
			and Economy.sell_price(cat) == price and Economy.interaction_fee(cat) == fee,
			"Appearance applies %d%% once to final attraction only" % bonus)

static func _check_goals(check: Callable) -> void:
	var state := State.new()
	state.house_level = 5
	var one := state.make_cat(1, "奶糖", "英短", "普通", 1, "安静")
	var two := state.make_cat(2, "团子", "布偶", "良好", 2, "亲人")
	var three := state.make_cat(3, "阿福", "英短", "稀有", 1, "安静")
	var baby := state.make_cat(4, "豆豆", "橘猫", "良好", 1, "独立")
	baby.parents = [{"name": "奶糖"}, {"name": "团子"}]
	state.cats.assign([one, two, three, baby])
	state.coat_misses = {"英短": Breeding.GUARANTEE - 1}
	var pair := ReturnView.litter_goal(state)
	check.call(pair.key == "Pair" and pair.ids == [1, 3] and pair.left == 1 and state.breeding.is_empty(),
		"Recommend a same-breed pair for a missing guaranteed coat without starting it")
	state.put_at_cafe(1, 0)
	state.put_at_cafe(3, 1)
	check.call(ReturnView.litter_goal(state).get("ids") == [1, 3] and one.at_cafe and three.at_cafe
		and state.breeding.is_empty(), "Suggest a guaranteed pairing without removing either host during preview")
	one.sick = true
	three.treatment = true
	check.call(ReturnView.litter_goal(state).is_empty(), "Never recommend sick or recovering hosts")
	one.sick = false
	three.treatment = false
	var cafe := Service.new(state)
	var before := cafe.total_attraction()
	var preview := cafe.staffing_preview(baby)
	check.call(preview.replaced.is_empty() and not baby.at_cafe and state.put_at_cafe(4, 2)
		and is_equal_approx(preview.delta, cafe.total_attraction() - before) and cafe.staffing_preview(baby).is_empty(),
		"Vacancy prediction includes the house bonus and does not double-count a staff cat")
	state.remove_from_cafe(2)
	state.put_at_cafe(2, 2)
	before = cafe.total_attraction()
	preview = cafe.staffing_preview(baby)
	check.call(preview.replaced.id == one.id and state.cafe_slots == [1, 3, 2], "A full shift compares to the weakest cat without unstaffing it")
	state.remove_from_cafe(0)
	check.call(state.put_at_cafe(4, 0) and is_equal_approx(preview.delta, cafe.total_attraction() - before),
		"Replacement prediction equals the change in displayed team attraction")
	var orders := [
		{"id": "closed", "family": "林叔", "cat": {"name": "牛奶"}, "bonus": 900},
		{"id": "rare", "family": "阿晴", "cat": {}, "eyes": true, "bonus": 888},
		{"id": "best", "family": "奶奶", "cat": {}, "breed": "橘猫", "bonus": 200},
		{"id": "other", "family": "小麦", "cat": {}, "born": true, "bonus": 96}]
	check.call(ReturnView.order_goal(state, orders).is_empty(), "Working cats have no available handover")
	state.remove_from_cafe(0)
	var offer := state.Adoption.best_offer(state, orders, baby)
	check.call(offer.count == 2 and offer.total == 200 + state.CafeEconomy.sell_price(baby)
		and ReturnView.order_goal(state, orders).order == "best", "Choose the highest valid family bonus and quote the full payout")
	baby.dispatching = true
	check.call(state.Adoption.best_offer(state, orders, baby).is_empty(), "Dispatch blocks an adoption quote")
	baby.bond = 77
	check.call(ReturnView.bond_goal(state).gap == 3 and ReturnView.bond_goal(state).id == 4, "Offer the closest bond milestone")
	two.bond = 100
	two.trained_tag = "亲人"
	check.call(ReturnView.bond_goal(state).gap == 0 and ReturnView.bond_goal(state).id == 2, "An unclaimed specialty outranks a future bond perk")
	state.free()

static func _check_basket(state, check: Callable) -> void:
	var total := int(state.cats.size())
	check.call(total == state.house_capacity() and state.start_breeding(1, 2) and not state.start_breeding(1, 2),
		"A full house may have exactly one litter")
	state.breeding.finish = 0
	state.breeding.odds.outcomes[0].rate = 0
	var kind := str(state.breeding.odds.outcomes[0].breed)
	var misses := int(state.coat_misses.get(kind, 0))
	check.call(state.process_breeding() and state.load_game() and state.birth_unread and not state.basket_ready(),
		"An unopened full-house birth persists without revealing the cat")
	var id := int(state.last_kitten_id)
	check.call(state.sell_cat(id) == 0 and not state.keep_kitten(id) and not state.start_breeding(1, 2)
		and state.reveal_birth() and not state.keep_kitten(id) and state.basket_ready() and state.cats.size() == total,
		"Only the revealed kitten can be placed, and only once space exists")
	check.call(state.load_game() and state.basket_ready() and not state.reveal_birth() and int(state.coat_misses[kind]) == misses + 1
		and state.next_cat_id() > id and not state.start_breeding(1, 2) and state.get_cat(id).is_empty()
		and not state.put_at_cafe(id, 0) and not state.start_dispatch(id, 1) and not state.upgrade_cat(id, 1),
		"The basket survives reload, credits one discovery and grants no staff, dispatch or training slot")
	var before := int(state.coins)
	var value := State.CafeEconomy.sell_price(state.pending_kitten)
	check.call(state.sell_cat(id) == value and state.load_game() and state.sell_cat(id) == 0 and state.coins == before + value
		and state.pending_kitten.is_empty() and state.last_kitten_id == -1 and state.cats.size() == total and state.start_breeding(1, 2),
		"A direct basket sale pays the standard price once and permits another pair without disturbing the roster")
	state.breeding.finish = 0
	state.process_breeding()
	state.reveal_birth()
	var next := int(state.last_kitten_id)
	check.call(next > id and state.sell_cat(int(state.cats.back().id)) > 0 and state.free_cat_spaces() == 0 and not state.keep_kitten(id)
		and state.keep_kitten(next) and state.load_game() and not state.keep_kitten(next) and state.cats.size() == total
		and state.pending_kitten.is_empty() and not state.get_cat(next).is_empty() and state.next_cat_id() > next,
		"A released spot stays reserved until the correct kitten moves in, including after reload")

static func _check_bonuses(state, check: Callable) -> void:
	var a: Dictionary = state.make_cat(8, "杏仁", "英短", "普通", 1, "安静")
	var b: Dictionary = state.make_cat(9, "粉团", "橘猫", "普通", 1, "亲人")
	var minutes := []
	for tier in range(1, 11):
		b.breed = state.breeds_at_tier(tier)[0]
		minutes.append(int(Breeding.forecast(state, b, a).seconds) / 60)
	check.call(minutes == [1, 3, 8, 15, 30, 60, 120, 180, 240, 360], "Always use the higher breed tier's wait time")
	b.breed = "橘猫"
	a.traits = ["安静", "独立", "活泼"]
	b.traits = ["亲人", "安静", "爱撒娇"]
	a.trait_ranks = {"安静": 1, "独立": 1, "活泼": 1}
	b.trait_ranks = {"亲人": 1, "安静": 1, "爱撒娇": 1}
	a.bond = 100
	a.satiety = 100
	a.mood = 100
	var odds := Breeding.forecast(state, a, b)
	check.call(odds.seconds == 60 and odds.quality_bonus == 0 and odds.outcomes[0].rate == 8, "One well-cared-for parent alone does not unlock shared bonuses")
	b.bond = 60
	b.mood = 90
	odds = Breeding.forecast(state, a, b)
	check.call(odds.seconds == 57 and odds.quality_bonus == 3 and odds.outcomes[0].rate == 11, "Both parents' mood and bond improve the forecast")
	b.satiety = 90
	b.bond = 100
	odds = Breeding.forecast(state, a, b)
	check.call(odds.seconds == 51 and odds.quality_bonus == 8 and odds.outcomes[0].rate == 14, "Both bonds at maximum and a full meal stack on the 60-second timer")
	var shared := 0
	for roll in 256:
		var child := Breeding.newborn(state, 10, [a, b], {"roll": roll, "odds": odds})
		if child.parents[0].tag == "安静":
			shared += 1
	check.call(shared > 105 and shared < 165, "A shared tag gets two entries among four for a random first inheritance")
	a.quality = "良好"
	odds = Breeding.forecast(state, a, b)
	check.call(odds.quality_bonus == 8 and not odds.improve and odds.qualities == [1, 2], "A mixed pair gets a better chance to inherit the higher quality")
	b.quality = "良好"
	odds = Breeding.forecast(state, a, b)
	check.call(odds.quality_bonus == 0 and not odds.improve, "Do not advertise a quality upgrade above the house cap")

static func _check_care(check: Callable) -> void:
	var state := State.new()
	state.house_level = 10
	state.cats.assign([state.make_cat(1, "点点", "英短", "普通", 1, "亲人"),
		state.make_cat(2, "米米", "橘猫", "普通", 1, "安静")])
	state.start_breeding(1, 2)
	var now := Time.get_unix_time_from_system()
	var job := state.breeding
	check.call(Breeding.boost_seconds(job) == 6 and state.boost_price("clinic") == state.BOOST_PRICES.clinic,
		"A one-minute birth has a six-second item boost without changing treatment prices")
	var seed_before := int(job.roll)
	var toys := state.toy_uses
	var status := Breeding.care_status(job, float(job.finish) - 60.0)
	check.call(status.total == 1 and status.wait == 20 and status.seconds == 3
		and not Breeding.tend(state, 0, "toy") and state.toy_uses == toys, "The first optional care unlocks after 20 seconds, with no early charges")
	job.finish = now + 39
	var rate := int(job.odds.outcomes[1].rate)
	job.odds.outcomes[0].rate = 100
	check.call(Breeding.care_ready(job) and Breeding.tend(state, 0, "toy") and state.load_game()
		and int(state.breeding.roll) == seed_before and int(state.breeding.odds.outcomes[0].rate) == 100
		and int(state.breeding.odds.outcomes[1].rate) == rate + 2 and not Breeding.care_ready(state.breeding)
		and not Breeding.tend(state, 0, "toy") and state.toy_uses == toys - 1,
		"One toy raises eligible coat rates once and keeps the guaranteed coat and seed across reload")
	state.cancel_breeding()
	state.get_cat(2).breed = "缅因"
	state.start_breeding(1, 2)
	job = state.breeding
	job.finish = now + 242
	state.toy_uses = 0
	var before := float(job.finish)
	check.call(Breeding.care_status(job).total == 2 and not Breeding.tend(state, 0, "toy") and not Breeding.tend(state, 0, "unknown")
		and Breeding.tend(state, 0, "nest") and absf(float(job.finish) - before + 24) < 0.1
		and Breeding.care_ready(job) and not Breeding.tend(state, 0, "nest"),
		"A medium litter has two opportunities. Free preparation saves 5%, advances the next milestone and resists double taps")
	job.finish = now + 10
	check.call(Breeding.tend(state, 1, "nest") and state.breeding.is_empty() and state.birth_unread
		and not Breeding.tend(state, 1, "nest") and state.reveal_birth(), "A late nest preparation finishes the litter once")
	state.get_cat(2).breed = "金吉拉"
	state.start_breeding(1, 2)
	job = state.breeding
	job.finish = now + 4000
	state.toy_uses = 1
	for outcome in job.odds.outcomes:
		outcome.rate = 100
	check.call(Breeding.care_status(job).total == 3 and Breeding.tend(state, 0, "toy") and job.odds.eyes == 4
		and Breeding.tend(state, 1, "nest") and Breeding.tend(state, 2, "nest")
		and job.care_saved == 600 and not Breeding.tend(state, 3, "nest"),
		"A long litter keeps three available steps, caps each reduction at five minutes and offers odd eyes on a guaranteed coat")
	state.cancel_breeding()
	state.start_breeding(1, 2)
	state.toy_uses = 1
	state.breeding.finish = 0
	var expected := Breeding.newborn(state, state.next_cat_id(), state.cats.slice(0, 2), state.breeding)
	check.call(not Breeding.tend(state, 0, "toy") and state.toy_uses == 1 and state.process_breeding()
		and state.pending_kitten.coat_variant == expected.coat_variant and state.pending_kitten.odd_eyes == expected.odd_eyes
		and state.pending_kitten.quality == expected.quality and state.pending_kitten.traits == expected.traits,
		"Skipping all care preserves automatic birth and the exact original results without charging stock")
	state.free()
