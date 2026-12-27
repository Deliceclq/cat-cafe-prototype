extends RefCounted
## The picker and the saved job use the same one-cat quote at departure.

const Economy = preload("res://scripts/cafe_economy.gd")
const LIMIT := 3
const GENERAL_PER_STAR := 5
const SPECIALTY_PER_STAR := 3
const ROUTES := [
	{"name": "街区散步", "minutes": 3, "cost": 5, "reward": 20, "food": 1, "toys": 0, "tag": "活泼"},
	{"name": "广告拍摄", "minutes": 10, "cost": 10, "reward": 115, "food": 0, "toys": 1, "tag": "爱撒娇"},
	{"name": "猫咪展会", "minutes": 30, "cost": 15, "reward": 480, "food": 1, "toys": 1, "tag": "亲人"}
]

static func tag_rank(cat: Dictionary, tag: String) -> int:
	if not cat.get("traits", []).has(tag) and cat.get("trait", "") != tag:
		return 0
	return clampi(int(cat.get("trait_ranks", {}).get(tag, 1)), 1, 5)

static func quote(cat: Dictionary, line: int) -> Dictionary:
	var route: Dictionary = ROUTES[line]
	var mood := int(cat.get("mood", 72))
	var bonus := 10 if mood >= 80 else (-10 if mood < 60 else 0)
	bonus += 4 * (Economy.level(cat) - 1)
	bonus += GENERAL_PER_STAR * tag_rank(cat, "擅长派遣") + SPECIALTY_PER_STAR * tag_rank(cat, route.tag)
	return {"cat_id": int(cat.id), "line": line, "food": route.food, "toys": route.toys,
		"reward": roundi(route.reward * (100 + bonus) / 100.0)}

static func reward_text(jobs: Array) -> String:
	var coins := 0
	var food := 0
	var toys := 0
	for job in jobs:
		coins += int(job.reward)
		food += int(job.get("food", 0))
		toys += int(job.get("toys", 0))
	var result := "%d 金币" % coins
	if food > 0:
		result += " · 猫粮 ×%d" % food
	if toys > 0:
		result += " · 玩具 ×%d" % toys
	return result
