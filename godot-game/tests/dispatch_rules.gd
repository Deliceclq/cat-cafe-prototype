extends RefCounted
## Runs under the isolated cafe acceptance project.

const State = preload("res://scripts/game_state.gd")
const Dispatch = preload("res://scripts/dispatch.gd")

static func run(check: Callable) -> void:
	var state := State.new()
	for id in range(1, 4):
		var cat := state.make_cat(id, str(id), "英短", "普通", 1, "好喂养")
		cat.traits = ["好喂养", "安静", "独立"]
		state.cats.append(cat)
	var expected := {
		5: [1500, 2500, 4000], 30: [7500, 12500, 20000], 120: [24000, 40000, 64000],
		240: [42000, 70000, 112000], 480: [72000, 120000, 192000]
	}
	for minutes in expected:
		for line in 3:
			var previous := 0
			var rising := true
			for level in range(1, 11):
				state.house_level = level
				var jobs := []
				for cat in state.cats:
					jobs.append(state.dispatch_quote(cat, line, minutes))
				var total := Dispatch.crew_coins(jobs)
				rising = rising and total > previous and Dispatch.reward_text(jobs).begins_with("%d 金币" % total)
				previous = total
			check.call(rising and previous == expected[minutes][line],
				"Route %d for %d minutes grows smoothly to its exact three-cat quote" % [line, minutes])
	state.manager.xp = state.Manager.threshold(60)
	state.cats[0].mood = 90
	var before := state.coins
	var expected_total := roundi(12500 * 1.25 * (1.10 + 1 + 1) / 3.0)
	check.call(state.start_dispatch_team([1, 2, 3], 1, 30)
		and Dispatch.crew_coins(state.dispatches) == expected_total and state.cats[0].satiety == 58,
		"Apply manager pay to all cats, mood only to one and round once for the team")
	state.house_level = 1
	state.save_game()
	check.call(state.load_game() and Dispatch.crew_coins(state.dispatches) == expected_total,
		"Reloading at another cattery level preserves fractional crew pay")
	for job in state.dispatches:
		job.finish = 0
	check.call(state.process_dispatches() == expected_total and state.coins == before + expected_total
		and state.dispatch_history["1"].toys == 6 and state.process_dispatches() == 0,
		"The original team quote pays once with the same guaranteed items")
	state.house_level = 10
	var show := state.dispatch_quote(state.cats[1], 2)
	show.reward += 9669
	check.call(Dispatch.crew_coins([show]) == 9669 + roundi(4000 * 1.25 / 3.0)
		and Dispatch.crew_coins([{"reward": 110}]) == 110,
		"Invitation fees and old saved quotes bypass cattery and manager multipliers")
	state.free()
