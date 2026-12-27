extends RefCounted
## The service clock selects one group for the entire visit. No save data or
## random rolls are needed to replay the same rotation during an absence.

const PERIOD := 45 * 60
const GROUPS := [
	{"id": "student", "name": "学生客", "target": "标准菜单", "menu": "standard", "bonus": 30},
	{"id": "couple", "name": "情侣客", "target": "甜点菜单", "menu": "dessert", "bonus": 40},
	{"id": "photo", "name": "摄影客", "target": "稀有色或异瞳", "bonus": 50},
	{"id": "family", "name": "亲子客", "target": "亲人或爱撒娇", "bonus": 35},
	{"id": "lover", "name": "爱猫客", "target": "亲密度 ≥60", "bonus": 40},
	{"id": "vip", "name": "贵宾客", "target": "稀有及以上", "bonus": 100}
]

static func at(clock: float) -> Dictionary:
	return GROUPS[floori(clock / PERIOD) % GROUPS.size()]

static func minutes_left(clock: float) -> int:
	return ceili((PERIOD - fmod(clock, PERIOD)) / 60.0)

static func matches(group: Dictionary, cat: Dictionary) -> bool:
	match group.get("id", ""):
		"photo":
			return cat.get("odd_eyes", false) or not cat.get("coat_variant", "").is_empty()
		"family":
			var tags: Array = cat.get("traits", [])
			return "亲人" in tags or "爱撒娇" in tags or cat.get("trait", "") in ["亲人", "爱撒娇"]
		"lover":
			return int(cat.get("bond", 0)) >= 60
		"vip":
			return cat.get("quality", "") in ["稀有", "臻品", "传说"]
	return false

static func bonus_label(group: Dictionary) -> String:
	if group.has("menu"):
		return "+%d%%" % group.bonus
	return "%s +%d%%" % ["小费" if group.id == "vip" else "互动", group.bonus]

static func extra(amount: int, group: Dictionary) -> int:
	return roundi(amount * int(group.bonus) / 100.0)
