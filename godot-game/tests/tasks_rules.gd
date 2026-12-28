extends RefCounted
## The acceptance runner uses a private user:// save for the restart checks.

const State = preload("res://scripts/game_state.gd")
const Tasks = preload("res://scripts/tasks.gd")

static func run(check: Callable) -> void:
	_unlocks(check)
	var store := State.new()
	var sunday := {"year": 2026, "month": 12, "day": 27, "weekday": Time.WEEKDAY_SUNDAY}
	var monday := {"year": 2026, "month": 12, "day": 28, "weekday": Time.WEEKDAY_MONDAY}
	var friday := {"year": 2027, "month": 1, "day": 1, "weekday": Time.WEEKDAY_FRIDAY}
	_reward_levels(monday, friday, check)
	store.house_level = 2
	store.tasks = {"daily_feed": 2, "daily_play": 1, "weekly_collect": 800, "market_day": "2026-12-27"}
	Tasks.roll(store, sunday)
	var day := Tasks.keys(store.tasks, false)
	var unique := {}
	for key in day:
		unique[key] = true
	check.call(day.size() == 5 and unique.size() == 5 and day[0] == "daily_feed",
		"Five distinct daily goals include a care activity")
	check.call(store.tasks.daily_feed == 2 and store.tasks.weekly_collect == 800 and not Tasks.ready(store.tasks, false),
		"Keep the legacy counters on the first board without granting unearned rewards")
	var peer := State.new()
	Tasks.roll(peer, sunday)
	check.call(day == Tasks.keys(peer.tasks, false), "A local date produces a stable daily board")
	peer.house_level = 9
	Tasks.roll(peer, monday)
	check.call(Tasks.target(peer.tasks, "weekly_collect") == 952000 and Tasks.target(peer.tasks, "weekly_breed") == 18,
		"A late-game collection target covers about eight half-day receipts")
	peer.tasks.erase("task_week_coins")
	peer.tasks.weekly_collect = 280000
	check.call(not Tasks.roll(peer, monday) and Tasks.claimable(peer.tasks, "weekly_collect"),
		"Older saves retain a finished but unclaimed collection target for the current week")
	for minutes in [1, 30, 120, 240]:
		Tasks.count_birth(peer.tasks, minutes)
	check.call(peer.tasks.daily_breed == 4 and peer.tasks.weekly_breed == 10, "One kitten per birth, one to four weekly points")
	peer.cats.assign([peer.make_cat(1, "小白", "尼伯龙猫", "普通", 9, "亲人"),
		peer.make_cat(2, "小黑", "英短", "普通", 1, "好喂养")])
	for cat in peer.cats:
		cat.satiety = 100
		cat.bond = 50
	peer.breed_boosts = 1
	check.call(peer.start_breeding(1, 2) and peer.breeding.odds.seconds < 240 * 60 and peer.accelerate_breeding(),
		"A well-cared pair can use a booster on a shortened four-hour litter")
	peer.breeding.finish = 0
	check.call(peer.process_breeding() and not peer.process_breeding() and peer.tasks.daily_breed == 5
		and peer.tasks.weekly_breed == 14, "Birth counts the original duration once even after boosts")
	peer.free()
	var food := store.food_stock
	store.tasks.daily_feed += 1
	check.call(Tasks.ready(store.tasks, false) and Tasks.claim(store, "daily_feed") and not Tasks.claim(store, "daily_feed")
		and store.food_stock == food + 3 and store.reputation == 1 and not Tasks.ready(store.tasks, false),
		"Claim the daily meal reward and its reputation exactly once")
	for key in Tasks.DAILY:
		if key not in day:
			store.tasks[key] = 500
			check.call(not Tasks.claim(store, key), "Cannot claim an unlisted daily goal")
			break
	Tasks.count(store.tasks, "dispatch", 2)
	Tasks.count(store.tasks, "breed")
	Tasks.count(store.tasks, "serve", 120)
	check.call(store.tasks.weekly_dispatch == 2 and store.tasks.weekly_breed == 1 and store.tasks.weekly_serve == 120,
		"Count teams, births and guests toward weekly goals before opening the panel")
	store.house_level = 4
	check.call(not Tasks.roll(store, sunday) and Tasks.target(store.tasks, "weekly_collect") == 70000,
		"An upgrade cannot move an existing weekly target")
	Tasks.roll(store, monday)
	check.call(store.tasks.daily_feed == 0 and not store.tasks.has("daily_feed_claimed")
		and store.tasks.weekly_dispatch == 0 and store.tasks.weekly_collect == 0 and store.tasks.market_day == "2026-12-27",
		"Monday resets both task periods without modifying the independent market schedule")
	check.call(Tasks.target(store.tasks, "weekly_dispatch") == 21 and Tasks.target(store.tasks, "weekly_serve") == 3000,
		"Lock the new week's targets to the new cattery level")
	Tasks.count(store.tasks, "breed", 13)
	var before := store.breed_boosts
	var coins := store.coins
	check.call(Tasks.ready(store.tasks, true) and Tasks.claim(store, "weekly_breed") and store.breed_boosts == before + 6
		and store.coins == coins + 2000 and store.reputation == 4, "Weekly items, coins and reputation reach the player's inventory")
	var restored := State.new()
	check.call(restored.load_game() and not Tasks.roll(restored, monday) and not Tasks.claim(restored, "weekly_breed")
		and restored.breed_boosts == before + 6 and restored.coins == coins + 2000, "Reloading does not reroll a board or pay twice")
	restored.house_level = 6
	Tasks.roll(restored, friday)
	check.call(restored.tasks.daily_breed == 0 and restored.tasks.weekly_breed == 13
		and restored.tasks.weekly_breed_claimed and Tasks.target(restored.tasks, "weekly_breed") == 13,
		"The new calendar year is not a weekly reset until Monday")
	restored.free()
	store.free()

static func _reward_levels(monday: Dictionary, friday: Dictionary, check: Callable) -> void:
	var store := State.new()
	Tasks.roll(store, monday)
	check.call(Tasks.reward(store.tasks, "daily_serve") == {"coins": 120}
		and Tasks.reward(store.tasks, "weekly_dispatch") == {"premium_food": 8},
		"Starter boards keep their original item and coin values")
	store.house_level = 10
	Tasks.roll(store, friday)
	check.call(Tasks.reward(store.tasks, "daily_serve") == {"coins": 3000}
		and Tasks.reward(store.tasks, "daily_feed") == {"food_stock": 6}
		and Tasks.reward(store.tasks, "weekly_dispatch") == {"premium_food": 8},
		"Friday uses the new daily rate without rerating Monday's tasks")
	store.tasks.task_day = ["daily_serve", "daily_feed"]
	store.tasks.daily_serve = 100
	store.tasks.daily_feed_claimed = true
	store.tasks.erase("task_day_level")
	check.call(Tasks.roll(store, friday) and store.tasks.daily_feed_claimed and store.tasks.daily_serve == 100
		and Tasks.reward_text("daily_serve", store.tasks) == "3000 金币", "Preserve progress while upgrading an old daily board")
	var coins := store.coins
	store.house_level = 1
	check.call(not Tasks.roll(store, friday) and Tasks.claim(store, "daily_serve") and store.coins == coins + 3000,
		"Pay the rate displayed at daily reset even after a building change")
	store.house_level = 10
	var next := {"year": 2027, "month": 1, "day": 4, "weekday": Time.WEEKDAY_MONDAY}
	Tasks.roll(store, next)
	store.tasks.weekly_dispatch = Tasks.target(store.tasks, "weekly_dispatch")
	check.call(Tasks.reward_text("weekly_dispatch", store.tasks) == "高级猫粮 ×20 + 15000 金币"
		and Tasks.claim(store, "weekly_dispatch") and store.coins == coins + 18000 and store.premium_food == 20
		and not Tasks.claim(store, "weekly_dispatch"), "A level-ten weekly awards its displayed items and coins once")
	store.free()

static func _unlocks(check: Callable) -> void:
	var store := State.new()
	store.manager = State.Manager.fresh()
	var board := ["daily_feed", "daily_dispatch", "daily_letter", "daily_promo", "daily_adopt"]
	store.tasks = {"task_day": board.duplicate(), "daily_feed": 3, "daily_dispatch": 2, "weekly_dispatch": 15}
	check.call(not Tasks.available_reward(store, false) and not Tasks.claim(store, "daily_feed"),
		"Earned progress stays pending while tasks are locked")
	store.manager.xp = State.Manager.threshold(3)
	check.call(Tasks.available(store, false) == ["daily_feed"] and Tasks.available_reward(store, false)
		and not Tasks.available_reward(store, true) and not Tasks.claim(store, "daily_dispatch"),
		"Level three offers only accessible daily and weekly rewards")
	var xp := store.manager_xp()
	check.call(Tasks.claim(store, "daily_feed") and not Tasks.claim(store, "daily_feed")
		and store.manager_xp() == xp + 5 and not Tasks.available_reward(store, false),
		"An accessible daily pays manager experience once, with no badge for a locked reward")
	store.manager.xp = State.Manager.threshold(6)
	xp = store.manager_xp()
	check.call(Tasks.available(store, false) == board.slice(0, 3) and Tasks.available_reward(store, true)
		and Tasks.claim(store, "weekly_dispatch") and not Tasks.claim(store, "weekly_dispatch")
		and store.manager_xp() == xp + 15 and store.tasks.daily_feed_claimed and store.tasks.task_day == board,
		"Newly available tasks retain their progress without rerolling or duplicating weekly experience")
	store.free()
