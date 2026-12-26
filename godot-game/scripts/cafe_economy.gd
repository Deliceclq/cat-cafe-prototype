extends RefCounted
## Shared by the profile, staffing preview and the live/offline cafe.

const MAX_LEVEL := 10
const COSTS := [100, 180, 300, 460, 680, 960, 1320, 1800, 2400]
const ATTRACT := {"普通": 10, "良好": 16, "稀有": 25, "臻品": 38, "传说": 55}
const FEES := {"普通": 4, "良好": 6, "稀有": 9, "臻品": 13, "传说": 18}

static func level(cat: Dictionary) -> int:
	return clampi(int(cat.get("level", 1)), 1, MAX_LEVEL)

static func upgrade_cost(cat: Dictionary) -> int:
	var current := level(cat)
	return COSTS[current - 1] if current < MAX_LEVEL else 0

static func _tier_bonus(cat: Dictionary) -> int:
	return 10 * (clampi(int(cat.get("tier", 1)), 1, 3) - 1)

static func attraction(cat: Dictionary, extra_levels: int = 0) -> float:
	if cat.is_empty():
		return 0.0
	var base := int(ATTRACT.get(cat.get("quality", "普通"), 10))
	var rank := clampi(level(cat) + extra_levels, 1, MAX_LEVEL)
	var boost := 100 + _tier_bonus(cat) + 2 * (rank - 1)
	if cat.get("trait", "") == "擅长猫咖":
		boost += 15
	var health := 0.8 if int(cat.get("health", 100)) < 50 else 1.0
	return roundi(base * boost * health) / 100.0

static func attraction_text(cat: Dictionary, extra_levels: int = 0) -> String:
	return String.num(attraction(cat, extra_levels), 2).trim_suffix(".0")

static func interaction_fee(cat: Dictionary) -> int:
	if cat.is_empty():
		return 0
	var base := int(FEES.get(cat.get("quality", "普通"), 4))
	var boost := 100 + _tier_bonus(cat) + 10 * floori(clampf(float(cat.get("bond", 0)), 0, 100) / 20)
	match cat.get("trait", ""):
		"亲人": boost += 5
		"擅长猫咖": boost += 15
	return roundi(base * boost / 100.0)
