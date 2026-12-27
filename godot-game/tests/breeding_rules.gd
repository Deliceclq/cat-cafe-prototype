extends RefCounted
## Run from cafe_acceptance.gd in its disposable user:// directory.

const State = preload("res://scripts/game_state.gd")
const Breeding = preload("res://scripts/breeding.gd")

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
	check.call(state.process_breeding() and not state.process_breeding() and state.cats.size() == 3
		and state.coins == coins and state.last_kitten_id == 3 and state.birth_unread, "Resolve a saved litter exactly once")
	var kitten := state.get_cat(3)
	check.call(state.get_cat(2).dispatching and state.sell_cat(2) == 0, "An active dispatch prevents a sale after the birth")
	check.call(kitten.traits == expected.traits and kitten.quality == expected.quality and kitten.trait_ranks == expected.trait_ranks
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
	check.call(state.process_breeding() and state.coat_misses["英短"] == 1 and state.coat_misses["橘猫"] == 2,
		"Only the newborn's own breed advances its guarantee after a miss")
	state.breeding = {"first": 1, "second": 2, "finish": 0}
	check.call(state.process_breeding() and state.cats.back().parents.size() == 2, "Resolve pre-upgrade jobs with no forecast or seed")
	check.call(not state.start_breeding(1, 2) and state.breeding.is_empty(), "A full house cannot start a new litter")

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
	state.free()
