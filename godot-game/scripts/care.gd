extends RefCounted
## One set of rates for care, café service and the furniture previews.

const PREMIUM_SECONDS := 3600
const CLEANING_REDUCTION := 10
const MOOD_REDUCTION := 10
const TABLE_PERCENT := 4
const WINDOW_TRAFFIC := 3
const WINDOW_PHOTO := 0.65
const PLANT_TRAFFIC := 2.5
const PLANT_RATING := 1.2
const TREE_INTERACTION := 0.04
const TREE_PHOTO := 0.25
const BED_RATING := 0.5
const BED_RECOVERY := 0.35
const BASE_RECOVERY := 0.6
const RATING_CAP := 8.0

static func furniture_effects(furniture: Dictionary) -> Dictionary:
	var table := int(furniture.get("coffee_table", 0)) * TABLE_PERCENT
	var tree := int(furniture.get("cat_tree", 0))
	var bed := int(furniture.get("bed", 0))
	var window := int(furniture.get("window", 0))
	var plant := int(furniture.get("plant", 0))
	return {
		"demand": 1.0 + (table + window * WINDOW_TRAFFIC + plant * PLANT_TRAFFIC) / 100.0,
		"price": 1.0 + table / 100.0,
		"interaction": tree * TREE_INTERACTION,
		"rest": BASE_RECOVERY + bed * BED_RECOVERY,
		"environment": minf(RATING_CAP, plant * PLANT_RATING + bed * BED_RATING),
		"photo_weight": 1.0 + window * WINDOW_PHOTO + tree * TREE_PHOTO
	}

# Store integer fractions per cat. A change of activity, an upgrade or a
# premium meal only changes the rate for the time that follows.
static func advance(cat: Dictionary, seconds: int, away: bool, open: bool, furniture: Dictionary) -> void:
	var working := not away and open and bool(cat.get("at_cafe", false))
	var breeding := not away and bool(cat.get("breeding", false))
	var premium := clampi(int(cat.get("premium_seconds", 0)), 0, PREMIUM_SECONDS)
	if premium > 0:
		cat.premium_seconds = maxi(0, premium - seconds)
	# 1 point per 600 seconds resting, 300 on shift, 150 while breeding.
	# A premium meal halves only natural loss, never the price of a trip.
	var units := (seconds * 2 - mini(premium, seconds)) * (4 if breeding else (2 if working else 1))
	var hunger := int(cat.get("hunger_ticks", 0)) + units
	cat.hunger_ticks = hunger % 1200
	var satiety := int(cat.satiety)
	cat.satiety = maxi(mini(30, satiety) if away else 0, satiety - hunger / 1200)
	# 1 point per 900 seconds resting, 600 on shift, before tree bonuses.
	var rate := 100 - int(furniture.get("cat_tree", 0)) * MOOD_REDUCTION
	var mood := int(cat.get("mood_ticks", 0)) + seconds * (3 if working else 2) * rate
	cat.mood_ticks = mood % 180000
	var current := int(cat.mood)
	cat.mood = maxi(mini(40, current) if away else 0, current - mood / 180000)
	# The café updates its own actors on every simulation step. Cats resting
	# at home need the same recovery after being taken off a shift.
	if not cat.get("at_cafe", false) and float(cat.get("cafe_fatigue", 0)) > 0:
		var recovery := BASE_RECOVERY + int(furniture.get("bed", 0)) * BED_RECOVERY
		cat.cafe_fatigue = maxf(0.0, float(cat.cafe_fatigue) - seconds * recovery)
