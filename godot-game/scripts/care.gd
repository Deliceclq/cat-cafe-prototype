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
const FIRST_WISH_MINUTES := 4
const WISH_INTERVAL := 15
const WISH_BONUS := 3
const BOND_GAINS := {"feed": 2, "play": 4}

# One optional request for the whole household. The timer and the last cat
# live alongside the other saved activities and do not advance while away.
static func _can_ask(cat: Dictionary, action: String) -> bool:
	if cat.is_empty() or cat.get("sick", false) or cat.get("treatment", false):
		return false
	if int(cat.bond) + int(BOND_GAINS[action]) >= 100:
		return false
	return int(cat.satiety if action == "feed" else cat.mood) < 100

static func _preference(cat: Dictionary) -> String:
	match cat.get("trait", ""):
		"贪吃", "好喂养": return "feed"
		"活泼", "亲人", "爱撒娇": return "play"
	return "play" if int(cat.id) % 2 == 0 else "feed"

static func wish_minute(data: Dictionary, cats: Array) -> void:
	data.wish_wait = int(data.get("wish_wait", FIRST_WISH_MINUTES)) - 1
	if data.wish_wait > 0:
		return
	data.erase("wish_action")
	var last := int(data.get("wish_cat", -1))
	var start := cats.find_custom(func(cat): return int(cat.id) == last) + 1
	for i in cats.size():
		var cat: Dictionary = cats[(start + i) % cats.size()]
		var preferred := _preference(cat)
		for action in [preferred, "play" if preferred == "feed" else "feed"]:
			if _can_ask(cat, action):
				data.wish_cat = int(cat.id)
				data.wish_action = action
				data.wish_wait = WISH_INTERVAL
				return
	# Try again after the next minute of natural consumption.
	data.wish_wait = 1

static func wish(data: Dictionary, cat: Dictionary) -> Dictionary:
	var action := str(data.get("wish_action", ""))
	if not BOND_GAINS.has(action) or not _can_ask(cat, action) or int(data.get("wish_cat", -1)) != int(cat.id):
		return {}
	return {"id": int(cat.id), "name": cat.name, "action": action,
		"text": "想吃猫粮" if action == "feed" else "想和你玩",
		"bonus": mini(WISH_BONUS, 100 - int(cat.bond) - int(BOND_GAINS[action]))}

# Called only after checking inventory and the relevant meter. All care
# paths, including bulk actions, consume the same single request.
static func reward_care(data: Dictionary, cat: Dictionary, action: String) -> void:
	var request := wish(data, cat)
	var gain := int(BOND_GAINS[action])
	if request.get("action", "") == action:
		gain += int(request.bonus)
		data.erase("wish_action")
		data.wish_wait = WISH_INTERVAL
	elif int(data.get("wish_cat", -1)) == int(cat.id) and action == "feed" and int(cat.mood) + 3 >= 100:
		# A meal can fill the mood gauge. Do not keep an impossible play request.
		data.erase("wish_action")
	cat.bond = mini(100, int(cat.bond) + gain)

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
