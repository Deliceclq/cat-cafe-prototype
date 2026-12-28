extends RefCounted
## The current content release ends at level 10. None of the capacity or
## price calculations depend on the number of released levels or breeds.
const RELEASE_LEVEL := 10
const HOUSE_BASE_COST := 500
const CAFE_BASE_COST := 650
# Each 30,000 coins of cumulative cafe expansion adds one base fee.
const VISIT_COST_PER_POINT := 300.0
const BASE_SHIFTS := 3
# At this weight the rounded level-ten totals stay exactly the same for
# both buildings, while the last upgrade takes 43.8% instead of 52.5%.
const CURVE_WEIGHT := 489.81

static func expansion_price(base: int, level: int) -> int:
	# Start near triple growth and ease toward 3 / 2.7 as both rooms mature.
	var step := float(level - 1)
	var factor := (1.0 + step / 8.0) * pow(3.0, step)
	factor *= (CURVE_WEIGHT + 1.0) / (CURVE_WEIGHT + pow(2.7, step))
	return roundi(base * factor / 50.0) * 50

static func house_spaces(level: int) -> int:
	return 4 + floori((level - 1) / 2.0)

static func house_bonus(level: int) -> int:
	return 3 * (level - 1)

static func cafe_shifts(level: int) -> int:
	return BASE_SHIFTS + floori(level / 2.0)

static func cafe_seats(level: int) -> int:
	return 2 + floori(level / 2.0)

static func cafe_bonus(level: int) -> int:
	return 5 * (level - 1)

# Manager levels keep growing after the last feature unlock. Give both
# activities a shared, bounded bonus without scaling the initial tutorial.
static func manager_bonus(manager_level: int) -> int:
	var extra := maxi(0, manager_level - 10)
	return roundi(50.0 * extra / (50.0 + extra))

static func visit_percent(cafe_level: int, manager_level: int) -> int:
	var step := clampi(cafe_level, 1, RELEASE_LEVEL) - 1
	# Use completed upgrades only. Selling cats, collecting income or moving
	# furniture must not change the value of an invitation.
	var investment := 0
	for level in range(1, step + 1):
		investment += expansion_price(CAFE_BASE_COST, level)
	var cafe_percent := 100 + 25 * step + 10 * step * step + roundi(investment / VISIT_COST_PER_POINT)
	return roundi(cafe_percent * (100 + manager_bonus(manager_level)) / 100.0)
