extends RefCounted
## Shared by the profile, staffing preview and the live/offline cafe.

const Bond := preload("res://scripts/bond.gd")
const MAX_LEVEL := 10
const MAX_TIER := 10
const MATCH_SCORE := 0.12
const COSTS := [100, 200, 500, 1500, 4500, 13500, 40500, 121500, 364500]
const ATTRACT := {"普通": 10, "良好": 16, "稀有": 25, "臻品": 38, "传说": 55}
const FEES := {"普通": 4, "良好": 6, "稀有": 9, "臻品": 13, "传说": 18}
const ATTRACT_VARIANCE := {
	1: 0.08, 2: 0.10, 3: 0.12, 4: 0.13, 5: 0.14,
	6: 0.15, 7: 0.16, 8: 0.17, 9: 0.18, 10: 0.19
}
const SELL_BASE := {"普通": 140, "良好": 260, "稀有": 480, "臻品": 820, "传说": 1320}

static func level(cat: Dictionary) -> int:
	return clampi(int(cat.get("level", 1)), 1, MAX_LEVEL)

static func upgrade_cost(cat: Dictionary) -> int:
	var current := level(cat)
	return COSTS[current - 1] if current < MAX_LEVEL else 0

static func _tier(cat: Dictionary) -> int:
	return clampi(int(cat.get("tier", 1)), 1, MAX_TIER)

static func _tier_bonus(cat: Dictionary) -> int:
	return 4 * (_tier(cat) - 1)

static func _initial_roll(cat: Dictionary) -> float:
	# New cats store this value so their individual score stays stable after
	# reloads. Legacy cats without it keep the midpoint until they are saved.
	if cat.has("attraction_roll"):
		return clampf(float(cat.get("attraction_roll", 1.0)), 0.8, 1.2)
	return 1.0

static func initial_attraction(cat: Dictionary) -> float:
	if cat.is_empty():
		return 0.0
	return float(ATTRACT.get(cat.get("quality", "普通"), 10)) * _initial_roll(cat)

static func potential(cat: Dictionary) -> float:
	# The quality multiplier cancels when measuring a position within a tier.
	var spread := float(ATTRACT_VARIANCE[_tier(cat)])
	return clampf(inverse_lerp(1.0 - spread, 1.0 + spread, _initial_roll(cat)), 0.0, 1.0)

static func appearance_bonus(cat: Dictionary) -> int:
	var coat: bool = cat.get("coat_variant", "") != ""
	if cat.get("odd_eyes", false):
		return 25 if coat else 12
	return 8 if coat else 0

static func attraction_range(cat: Dictionary) -> Array[float]:
	if cat.is_empty():
		return [0.0, 0.0]
	var base := float(ATTRACT.get(cat.get("quality", "普通"), 10))
	var spread := float(ATTRACT_VARIANCE[_tier(cat)])
	return [snapped(base * (1.0 - spread), 0.01), snapped(base * (1.0 + spread), 0.01)]

static func attraction_range_text(cat: Dictionary) -> String:
	var values := attraction_range(cat)
	return "%s ～ %s" % [String.num(values[0], 2).trim_suffix(".0"), String.num(values[1], 2).trim_suffix(".0")]

static func upgrade_refund(cat: Dictionary) -> int:
	# Use the coins actually paid, even if upgrade prices have changed since.
	return roundi(int(cat.get("upgrade_spent", 0)) * 0.5)

static func sell_price(cat: Dictionary) -> int:
	if cat.is_empty():
		return 0
	var base := int(SELL_BASE.get(cat.get("quality", "普通"), 140))
	base += 80 * (_tier(cat) - 1)
	return maxi(1, roundi(base * 0.6) + upgrade_refund(cat))

static func _trait_list(cat: Dictionary) -> Array:
	var result: Array = []
	var raw = cat.get("traits", [])
	if raw is Array:
		for item in raw:
			var tag := String(item)
			if not tag.is_empty() and not result.has(tag):
				result.append(tag)
	var legacy := String(cat.get("trait", ""))
	if not legacy.is_empty() and not result.has(legacy):
		result.push_front(legacy)
	return result

static func _trait_rank(cat: Dictionary, tag: String) -> int:
	var ranks = cat.get("trait_ranks", {})
	if ranks is Dictionary and ranks.has(tag):
		return clampi(int(ranks[tag]), 1, 5)
	return 1

static func _base_trait_bonus(cat: Dictionary, tag: String) -> int:
	# Values are percentage points at rank 5. Lower quality tags scale down.
	var maximum: int = {"擅长猫咖": 15, "活泼": 5, "聪明": 4, "亲人": 3, "爱撒娇": 3,
		"擅长派遣": 3, "擅长繁育": 2, "好喂养": 1, "爱干净": 1,
		"安静": 1, "独立": 1, "贪吃": 0}.get(tag, 0)
	return roundi(float(maximum) * _trait_rank(cat, tag) / 5.0)

static func trait_bonus(cat: Dictionary, tag: String) -> int:
	var value := _base_trait_bonus(cat, tag)
	if tag == Bond.CAFE:
		value += Bond.skill(cat, tag)
	if Bond.trained(cat, tag):
		value += Bond.TRAINED_ATTRACTION
	return value

static func _trait_total(cat: Dictionary, tags: Array) -> int:
	var total := 0
	for tag in tags:
		total += trait_bonus(cat, String(tag))
	return total

static func interaction_bonus(cat: Dictionary, tag: String) -> int:
	match tag:
		"亲人": return 5 + _base_trait_bonus(cat, tag)
		"爱撒娇": return _base_trait_bonus(cat, tag)
		"擅长猫咖": return 15 + _base_trait_bonus(cat, tag)
	return 0

static func preferred_guest(personality: String) -> String:
	if personality.contains("亲"):
		return "cat_lover"
	if personality.contains("猫咖"):
		return "photo"
	return ""

static func efficiency(cat: Dictionary) -> int:
	var value := int(cat.get("satiety", 70))
	if value >= 90: return 110
	if value >= 60: return 100
	if value >= 30: return 90
	return 75 if value > 0 else 60

static func tip_bonus(cat: Dictionary) -> int:
	var value := int(cat.get("mood", 72))
	if value >= 90: return 30
	if value >= 75: return 15
	if value >= 50: return 0
	return -10 if value >= 30 else -25

static func bond_fee(cat: Dictionary) -> int:
	return 10 * floori(clampf(float(cat.get("bond", 0)), 0, 100) / 20)

static func attraction(cat: Dictionary, extra_levels: int = 0) -> float:
	if cat.is_empty():
		return 0.0
	var base := initial_attraction(cat)
	var upgrades := clampi(level(cat) + extra_levels, 1, MAX_LEVEL) - 1
	var boost := 100 + _tier_bonus(cat) + 4 * upgrades
	if int(cat.get("bond", 0)) >= 80:
		boost += 5
	boost += Bond.specialty(cat, Bond.CAFE)
	boost += _trait_total(cat, _trait_list(cat))
	var health := 0.8 if int(cat.get("health", 100)) < 50 else 1.0
	# The flat part keeps training valuable for cats with a low starting score.
	var appearance := 1.0 + appearance_bonus(cat) / 100.0
	return snappedf((base * boost / 100.0 + 2 * upgrades) * health * appearance, 0.01)

static func attraction_text(cat: Dictionary, extra_levels: int = 0) -> String:
	return String.num(attraction(cat, extra_levels), 2).trim_suffix(".0")

static func interaction_fee(cat: Dictionary, extra_levels: int = 0) -> int:
	if cat.is_empty():
		return 0
	var base := int(FEES.get(cat.get("quality", "普通"), 4))
	var boost := 100 + _tier_bonus(cat) + bond_fee(cat)
	for tag in _trait_list(cat):
		boost += interaction_bonus(cat, tag)
	var fee := roundi(base * boost / 100.0) + clampi(level(cat) + extra_levels, 1, MAX_LEVEL) - 1
	return roundi(fee * efficiency(cat) / 100.0)
