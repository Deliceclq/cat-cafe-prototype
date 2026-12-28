extends RefCounted
## The picker and the saved job use the same one-cat quote at departure.

const Economy = preload("res://scripts/cafe_economy.gd")
const Bond := preload("res://scripts/bond.gd")
const Tasks = preload("res://scripts/tasks.gd")
const LIMIT := 3
# Gross pay for a neutral three-cat crew at cattery level ten. The original
# five-minute prices and duration multipliers remain the level-one endpoint.
const LEVEL_TEN_CREW := {
	5: [1500, 2500, 4000],
	30: [7500, 12500, 20000],
	120: [24000, 40000, 64000],
	240: [42000, 70000, 112000],
	480: [72000, 120000, 192000]
}
const REWARD_UNITS := LIMIT * 100 * 100
const GENERAL_PER_STAR := 5
const SPECIALTY_PER_STAR := 3
const BOND_BONUS := 5
const TIER_BONUS := 4
const DURATIONS := {
	5: {"coins": 1, "items": 1, "cost": 5, "chance": 10, "extra_cap": 1},
	30: {"coins": 5, "items": 2, "cost": 10, "chance": 20, "extra_cap": 1},
	120: {"coins": 18, "items": 3, "cost": 18, "chance": 38, "extra_cap": 2},
	240: {"coins": 32, "items": 4, "cost": 26, "chance": 55, "extra_cap": 3},
	480: {"coins": 56, "items": 5, "cost": 36, "chance": 75, "extra_cap": 4}
}
const DEFAULT_MINUTES := 5
# The regular's photo invitation always uses the short walk.
const ROUTES := [
	{"name": "街区散步", "minutes": DEFAULT_MINUTES, "cost": 5, "reward": 32, "food": 1, "toys": 0, "tag": "活泼"},
	{"name": "广告拍摄", "minutes": DEFAULT_MINUTES, "cost": 7, "reward": 56, "food": 0, "toys": 1, "tag": "爱撒娇"},
	{"name": "猫咪展会", "minutes": DEFAULT_MINUTES, "cost": 9, "reward": 80, "food": 0, "toys": 0, "tag": "亲人"}
]
const EXTRAS := [
	["premium_food"],
	["breed_boosts"],
	["treatment_boosts", "premium_toys"]
]

static func extra_label(line: int) -> String:
	var labels := PackedStringArray()
	for key in EXTRAS[line]:
		labels.append(Tasks.ITEMS[key])
	return "或".join(labels)

static func extra_chance(minutes: int, manager_bonus: int) -> int:
	var increase := roundi(manager_bonus / 5.0) if minutes >= 120 else 0
	return int(DURATIONS[minutes].chance) + increase

static func extra_amount(cats: Array, minutes: int) -> int:
	# A trained starter can lead the team just as well as a rare cat.
	var level := 1
	for cat in cats:
		level = maxi(level, Economy.level(cat))
	return mini(int(DURATIONS[minutes].extra_cap), 1 + (level - 1) / 3)

static func duration_label(minutes: int) -> String:
	return "%d小时" % (minutes / 60) if minutes >= 60 and minutes % 60 == 0 else "%d分钟" % minutes

static func satiety_cost(line: int, minutes: int) -> int:
	return int(ROUTES[line].cost) + int(DURATIONS[minutes].cost) - int(DURATIONS[DEFAULT_MINUTES].cost)

static func tag_rank(cat: Dictionary, tag: String) -> int:
	if not cat.get("traits", []).has(tag) and cat.get("trait", "") != tag:
		return 0
	return clampi(int(cat.get("trait_ranks", {}).get(tag, 1)), 1, 5)

static func base_crew(line: int, minutes: int, house_level: int) -> int:
	var start := int(ROUTES[line].reward) * int(DURATIONS[minutes].coins) * LIMIT
	var target := int(LEVEL_TEN_CREW[minutes][line])
	var progress := clampf((house_level - 1) / 9.0, 0.0, 1.0)
	return roundi(start * pow(float(target) / start, progress))

static func base_reward(line: int, minutes: int, manager_bonus := 0, cat_bonus := 0, house_level := 1) -> Dictionary:
	var route: Dictionary = ROUTES[line]
	var time: Dictionary = DURATIONS[minutes]
	var units := base_crew(line, minutes, house_level) * (100 + manager_bonus) * (100 + cat_bonus)
	var coins := roundi(units / float(REWARD_UNITS))
	var job := {"food": route.food * time.items, "toys": route.toys * time.items, "reward": coins}
	# Preserve fractions as integers across saves. Level one retains its old
	# per-cat rounding. Invitation fees added to reward stay unscaled.
	if house_level > 1:
		job.round_delta = units - coins * REWARD_UNITS
	return job

static func quote(cat: Dictionary, line: int, minutes := DEFAULT_MINUTES, manager_bonus := 0, house_level := 1) -> Dictionary:
	var route: Dictionary = ROUTES[line]
	var mood := int(cat.get("mood", 72))
	var bonus := 10 if mood >= 80 else (-10 if mood < 60 else 0)
	bonus += 4 * (Economy.level(cat) - 1)
	bonus += TIER_BONUS * (clampi(int(cat.get("tier", 1)), 1, Economy.MAX_TIER) - 1)
	bonus += GENERAL_PER_STAR * tag_rank(cat, "擅长派遣") + SPECIALTY_PER_STAR * tag_rank(cat, route.tag)
	bonus += Bond.skill(cat, Bond.DISPATCH) + Bond.specialty(cat, Bond.DISPATCH)
	if int(cat.get("bond", 0)) >= 20:
		bonus += BOND_BONUS
	var job := base_reward(line, minutes, manager_bonus, bonus, house_level)
	job.cat_id = int(cat.id)
	job.line = line
	job.minutes = minutes
	return job

static func crew_coins(jobs: Array) -> int:
	var total := 0
	for job in jobs:
		total += int(job.reward) * REWARD_UNITS + int(job.get("round_delta", 0))
	return roundi(total / float(REWARD_UNITS))

# The first job in each crew holds one sealed bonus. A reload cannot reroll it.
static func crew_result(jobs: Array, names: PackedStringArray) -> Dictionary:
	var first: Dictionary = jobs.front()
	var result := {"line": int(first.line), "minutes": int(first.get("minutes", 0)),
		"names": "、".join(names), "reward": crew_coins(jobs), "food": 0, "toys": 0, "extra": "", "extra_key": "", "extra_amount": 0}
	for job in jobs:
		var key: String = job.get("extra", "")
		if key in EXTRAS[result.line]:
			result.extra_key = key
			result.extra_amount = int(job.get("extra_amount", 1))
			result.extra = "%s ×%d" % [Tasks.ITEMS[key], result.extra_amount]
		for field in ["food", "toys"]:
			result[field] += int(job.get(field, 0))
	return result

static func reward_text(jobs: Array) -> String:
	var food := 0
	var toys := 0
	for job in jobs:
		food += int(job.get("food", 0))
		toys += int(job.get("toys", 0))
	var result := "%d 金币" % crew_coins(jobs)
	if food > 0:
		result += " · 猫粮 ×%d" % food
	if toys > 0:
		result += " · 玩具 ×%d" % toys
	return result
