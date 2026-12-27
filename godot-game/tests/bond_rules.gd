extends RefCounted

const State := preload("res://scripts/game_state.gd")
const Bond := preload("res://scripts/bond.gd")
const Economy := preload("res://scripts/cafe_economy.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Genetics := preload("res://scripts/breeding.gd")

static func run(check: Callable) -> void:
	var state := State.new()
	var a := state.make_cat(1, "小茶", "英短", "普通", 1, Bond.CAFE)
	var b := state.make_cat(2, "芝士", "三花", "普通", 1, "安静")
	a.attraction_roll = 1.0
	a.traits = [Bond.CAFE, Bond.DISPATCH, Bond.BREED]
	a.trait_ranks = {Bond.CAFE: 1, Bond.DISPATCH: 2, Bond.BREED: 1}
	b.traits = ["安静", "亲人", "活泼"]
	b.trait_ranks = {"安静": 1, "亲人": 2, "活泼": 1}
	state.cats.assign([a, b])
	a.mood = 100
	var toys := state.toy_uses
	check.call(not state.play(1) and state.toy_uses == toys and a.bond == 0 and state.tasks.daily_play == 0
		and state.Visits.reason(state, "play", a) == "心情已满", "Full mood prevents wasting toys, farming bond or taking a play event")
	a.mood = 72
	a.bond = 39
	var base := Economy.attraction(a)
	var pay := int(Dispatch.quote(a, 2).reward)
	var coat := int(Genetics.forecast(state, a, b).outcomes[0].rate)
	a.bond = 40
	check.call(is_equal_approx(Economy.attraction(a), base + .3)
		and Dispatch.quote(a, 2).reward == pay + 4 and Genetics.forecast(state, a, b).outcomes[0].rate == coat + 1,
		"Bond 40 adds each matching specialty to actual attraction, dispatch pay and coat odds")
	a.bond = 59
	var old := Genetics.forecast(state, a, b)
	old.erase("favor_top")
	old.erase("parent_ranks")
	a.bond = 60
	var odds := Genetics.forecast(state, a, b)
	var focus := {"parent": 1, "tag": "安静"}
	var weighted := 0
	var normal := 0
	for roll in 256:
		for forecast in [old, odds]:
			var child := Genetics.newborn(state, 3, [a, b], {"roll": roll, "odds": forecast, "focus": focus})
			if child.parents[1].tag == Bond.DISPATCH:
				if forecast.has("favor_top"):
					weighted += 1
				else:
					normal += 1
	check.call(odds.favor_top == [true, false] and weighted > normal + 16,
		"One bonded parent passes a high-star trait more often, without changing old litters")
	a.bond = 79
	check.call(not Bond.train(state, 1, Bond.CAFE) and not Bond.specialize(state, 1, Bond.CAFE), "Reject premature training")
	a.bond = 80
	var cash := state.coins
	check.call(not Bond.train(state, 1, "安静") and not Bond.train(state, 1, Bond.DISPATCH)
		and Bond.train(state, 1, Bond.CAFE) and not Bond.train(state, 1, Bond.BREED)
		and a.trait_ranks[Bond.CAFE] == 2 and state.coins == cash,
		"Raise one owned tag once, within its quality ceiling, without spending coins")
	var job := {"odds": odds, "roll": 42, "focus": {"parent": 0, "tag": Bond.CAFE}}
	check.call(Genetics.newborn(state, 3, [a, b], job).trait_ranks[Bond.CAFE] == 1,
		"Later training does not change a confirmed litter's inheritance")
	a.bond = 100
	var attraction := Economy.attraction(a)
	check.call(not Bond.specialize(state, 1, "亲人") and Bond.specialize(state, 1, Bond.CAFE)
		and is_equal_approx(Economy.attraction(a), attraction + .8), "Choose a valid permanent specialty")
	b.bond = 100
	b.trait_ranks = {"安静": 2, "亲人": 2, "活泼": 2}
	check.call(Bond.train(state, 2, "安静") and b.trait_ranks["安静"] == 2
		and Economy.trait_bonus(b, "安静") == Bond.TRAINED_ATTRACTION,
		"A cat at its star ceiling can still earn the training benefit")
	check.call(Bond.specialize(state, 2, Bond.BREED) and Genetics.forecast(state, a, b).outcomes[0].rate == coat + 7,
		"Breeding specialization stacks with the existing shared bond and skill bonuses")
	check.call(state.load_game() and not Bond.specialize(state, 1, Bond.DISPATCH) and not Bond.train(state, 1, Bond.BREED)
		and state.get_cat(1).trait_ranks[Bond.CAFE] == 2 and state.get_cat(1).specialty == Bond.CAFE,
		"Reload preserves each cat's awarded rank and permanent specialty")
	state.free()
