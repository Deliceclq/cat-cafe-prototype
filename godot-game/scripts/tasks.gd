extends RefCounted
## Task progress lives with the save, including actions performed before the
## player first opens the panel. Only the local calendar rotates the board.

const DAILY := {
	"daily_feed": {"name": "喂食猫咪", "target": 3, "unit": "次", "icon": "bowl", "item": "food_stock", "amount": 3},
	"daily_play": {"name": "陪猫咪玩耍", "target": 2, "unit": "次", "icon": "wand", "item": "premium_toys", "amount": 1},
	"daily_breed": {"name": "繁育小猫", "target": 1, "unit": "只", "icon": "breed", "item": "breed_boosts", "amount": 1},
	"daily_dispatch": {"name": "完成派遣", "target": 2, "unit": "队", "icon": "dispatch", "item": "premium_food", "amount": 2},
	"daily_serve": {"name": "接待客人", "target": 100, "unit": "人", "icon": "cafe", "item": "coins", "amount": 120},
	"daily_adopt": {"name": "完成领养委托", "target": 1, "unit": "单", "icon": "heart_note", "item": "premium_food", "amount": 3},
	"daily_promo": {"name": "举办宣传活动", "target": 1, "unit": "场", "icon": "promo", "item": "toy_uses", "amount": 3},
	"daily_letter": {"name": "处理来信", "target": 1, "unit": "封", "icon": "event", "item": "treatment_boosts", "amount": 1}
}
const WEEKLY := {
	"weekly_breed": {"name": "繁育小猫", "target": 10, "step": 1, "unit": "点", "icon": "breed", "item": "breed_boosts", "amount": 4, "bonus": 18000},
	"weekly_dispatch": {"name": "完成派遣", "target": 15, "step": 2, "unit": "队", "icon": "dispatch", "item": "premium_food", "amount": 8, "bonus": 15000},
	"weekly_serve": {"name": "接待客人", "target": 1500, "step": 500, "unit": "人", "icon": "cafe", "item": "premium_toys", "amount": 5, "bonus": 12000},
	"weekly_collect": {"name": "收取猫咖收益", "target": 40000, "step": 30000, "unit": "金币", "icon": "income", "item": "breed_boosts", "amount": 3, "bonus": 20000}
}
const ITEMS := {
	"coins": "金币", "food_stock": "猫粮", "toy_uses": "玩具次数", "premium_food": "高级猫粮",
	"premium_toys": "高级玩具", "breed_boosts": "繁育加速", "treatment_boosts": "治疗加速"
}

const REQUIRES := {"daily_breed": "breed", "weekly_breed": "breed",
	"daily_dispatch": "dispatch", "weekly_dispatch": "dispatch", "daily_letter": "event",
	"daily_adopt": "adoption", "daily_promo": "promo"}

# Keep today's roll and earned progress stable as new features open.
static func available(store, weekly: bool) -> Array:
	if not store.unlocked("task"):
		return []
	return keys(store.tasks, weekly).filter(func(key): return store.unlocked(REQUIRES.get(key, "task")))

static func available_reward(store, weekly: bool) -> bool:
	return available(store, weekly).any(func(key): return claimable(store.tasks, key))

static func _daily_keys(day: int) -> Array:
	# Keep one approachable care goal, then sample four without replacement.
	var rng := RandomNumberGenerator.new()
	rng.seed = ("task-day-" + str(day)).hash()
	var pool := DAILY.keys()
	pool.erase("daily_feed")
	var result := ["daily_feed"]
	for i in 4:
		result.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return result

static func _reset(data: Dictionary, definitions: Dictionary) -> void:
	for key in definitions:
		data[key] = 0
		data.erase(key + "_claimed")

static func roll(store, date := Time.get_date_dict_from_system()) -> bool:
	var today := Time.get_unix_time_from_datetime_dict(date)
	var monday := today - posmod(int(date.weekday) - Time.WEEKDAY_MONDAY, 7) * 86400
	var data: Dictionary = store.tasks
	var day_changed: bool = store.last_daily_reset != today
	var week_changed: bool = store.last_weekly_reset != monday
	if not day_changed and not week_changed and data.has_all(["task_day", "task_day_level", "task_week_level"]):
		return false
	# Preserve same-period legacy counters and claimed flags. Other features
	# also use this dictionary for their own calendar entries.
	if day_changed and store.last_daily_reset > 0:
		_reset(data, DAILY)
	if week_changed and store.last_weekly_reset > 0:
		_reset(data, WEEKLY)
	if day_changed or not data.has("task_day"):
		data.task_day = _daily_keys(today)
	if day_changed or not data.has("task_day_level"):
		data.task_day_level = clampi(int(store.house_level), 1, 10)
	if week_changed or not data.has("task_week_level"):
		data.task_week_level = clampi(int(store.house_level), 1, 10)
		# An existing board without a locked quote keeps its original target
		# until next Monday, even if the player has yet to claim it.
		var step := int(data.task_week_level) - 1
		data.task_week_coins = WEEKLY.weekly_collect.target + step * WEEKLY.weekly_collect.step + step * (step - 1) * 12000
	store.last_daily_reset = today
	store.last_weekly_reset = monday
	return true

static func count(data: Dictionary, action: String, amount := 1) -> void:
	if amount <= 0:
		return
	var day_key := "daily_" + action
	var week_key := "weekly_" + action
	if DAILY.has(day_key):
		data[day_key] = int(data.get(day_key, 0)) + amount
	if WEEKLY.has(week_key):
		data[week_key] = int(data.get(week_key, 0)) + amount

static func birth_points(base_minutes: int) -> int:
	var points := 1
	for threshold in [30, 120, 240]:
		if base_minutes >= threshold:
			points += 1
	return points

static func count_birth(data: Dictionary, base_minutes: int) -> void:
	# Count actual kittens for dailies. Feeding, nest care and boosters
	# never lower the weekly credit.
	count(data, "breed")
	data.weekly_breed += birth_points(base_minutes) - 1

static func keys(data: Dictionary, weekly: bool) -> Array:
	return WEEKLY.keys() if weekly else data.get("task_day", [])

static func definition(key: String) -> Dictionary:
	return WEEKLY.get(key, DAILY.get(key, {}))

static func target(data: Dictionary, key: String) -> int:
	if key == "weekly_collect" and data.has("task_week_coins"):
		return int(data.task_week_coins)
	var task := definition(key)
	var level := clampi(int(data.get("task_week_level", 1)), 1, 10)
	return int(task.target) + (level - 1) * int(task.get("step", 0))

static func claimable(data: Dictionary, key: String) -> bool:
	if not WEEKLY.has(key) and not (DAILY.has(key) and key in keys(data, false)):
		return false
	return not data.get(key + "_claimed", false) and int(data.get(key, 0)) >= target(data, key)

static func ready(data: Dictionary, weekly: bool) -> bool:
	for key in keys(data, weekly):
		if claimable(data, key):
			return true
	return false

static func reward(data: Dictionary, key: String) -> Dictionary:
	# Daily and weekly snapshots are independent. Never use the live building
	# level when displaying or paying a board already in progress.
	var task := definition(key)
	var weekly := WEEKLY.has(key)
	var level := int(data.get("task_week_level" if weekly else "task_day_level", 1))
	var progress := clampf((level - 1) / 9.0, 0.0, 1.0)
	if task.item == "coins":
		return {"coins": roundi(lerpf(task.amount, 3000.0, progress * progress))}
	var amount := roundi(task.amount * (1.0 + progress * (1.5 if weekly else 1.0)))
	var result := {task.item: amount}
	if weekly and progress > 0.0:
		result.coins = roundi(task.bonus * progress * progress)
	return result

static func reward_text(key: String, data := {}) -> String:
	var gains := reward(data, key)
	var labels := PackedStringArray()
	for item in gains:
		labels.append("%d 金币" % gains[item] if item == "coins" else "%s ×%d" % [ITEMS[item], gains[item]])
	return " + ".join(labels)

static func reputation(key: String) -> int:
	return 3 if WEEKLY.has(key) else 1

static func claim(store, key: String) -> bool:
	if not claimable(store.tasks, key) or key not in available(store, WEEKLY.has(key)):
		return false
	var gains := reward(store.tasks, key)
	store.tasks[key + "_claimed"] = true
	for item in gains:
		store.set(item, int(store.get(item)) + int(gains[item]))
	store.reputation += reputation(key)
	store.manager_record("task", reputation(key))
	store.save_game()
	return true
