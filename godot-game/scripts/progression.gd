extends RefCounted
## The current content release ends at level 10. None of the capacity or
## price calculations depend on the number of released levels or breeds.
const RELEASE_LEVEL := 10
const HOUSE_BASE_COST := 500
const CAFE_BASE_COST := 650
const BASE_SHIFTS := 3

static func expansion_price(base: int, level: int) -> int:
	# Smoothly increase the saving period as more seats and cats earn income.
	# Use the same function at every level, including future expansions.
	var step := float(level - 1)
	var factor := (1.0 + step / 8.0) * pow(3.0, 7.0 * tanh(step / 7.0))
	factor *= 1.0 + 1.2 * pow(step / 8.0, 3.0)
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
