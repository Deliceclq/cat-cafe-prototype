extends Node

const CafeEconomy = preload("res://scripts/cafe_economy.gd")
const Care = preload("res://scripts/care.gd")
const Breeding = preload("res://scripts/breeding.gd")
const Adoption = preload("res://scripts/adoption.gd")
const Visits = preload("res://scripts/visitor_events.gd")
const Tasks = preload("res://scripts/tasks.gd")
const Manager = preload("res://scripts/manager_progress.gd")
const Names = preload("res://scripts/display_name.gd")
const Competition = preload("res://scripts/competition.gd")
const BOOST_PRICES := {"breed": 450, "clinic": 120}
const FOOD_PRICE := 30
const PREMIUM_FOOD_PRICE := 80
const TOY_PRICE := 60
const HEALTH_ITEM_PRICE := 90
## A small, active interaction for the quiet moments in the cafe. It is
## intentionally capped so tapping supplements the early game without
## replacing visitors, dispatches or breeding as the main income sources.
const TAP_INCOME_AMOUNT := 2
const TAP_INCOME_DAILY_LIMIT := 60
const TAP_INCOME_COOLDOWN := 1.0

const SAVE_PATH := "user://cat_cafe_save.json"
const APP_VERSION := "godot-0.1.0"
const Progression := preload("res://scripts/progression.gd")
const MAX_TIER := CafeEconomy.MAX_TIER
const CARE_MOOD := 60
const BREEDS_PER_TIER := 3
# Ordered in groups of three. This is the shared unlock order for every source.
const BREEDS := [
	"英短", "橘猫", "三花",
	"布偶", "金渐层", "银渐层",
	"缅因", "孟加拉豹猫", "土耳其梵猫",
	"暹罗", "奶牛猫", "玳瑁猫",
	"临清狮子猫", "美短", "俄罗斯蓝猫",
	"挪威森林猫", "波斯猫", "伯曼猫",
	"阿比西尼亚猫", "雪鞋猫", "英国长毛猫",
	"西伯利亚猫", "索马里猫", "土耳其安哥拉猫",
	"尼伯龙猫", "埃及猫", "褴褛猫",
	"沙特尔猫", "拉邦猫", "金吉拉"
]
const BREED_ALIASES := {
	"蓝猫": "英短", "橘狸": "橘猫", "奶牛": "奶牛猫", "黑白": "奶牛猫",
	"燕尾服": "奶牛猫", "玳瑁": "玳瑁猫", "临清狮子": "临清狮子猫",
	"缅因猫": "缅因", "孟加拉": "孟加拉豹猫", "土耳其梵": "土耳其梵猫"
}
const MARKET_NAMES := ["云朵", "小麦", "星河", "焦糖", "芝士", "薄荷"]
const MARKET_PRICES := [180, 980, 9800, 98000, 980000]
const MARKET_QUALITY_CAPS := [2, 2, 3, 3, 3, 4, 4, 4, 5, 5]
# Every cat carries three to six personality tags.  The first tag remains in
# `trait` for old scripts, while `traits` and `trait_ranks` hold the complete
# profile used by new UI and economy code.  Rank 1..5 maps to the five quality
# names and is rolled with a stronger high-rank chance for better cats.
const PERSONALITY_TAGS := [
	"擅长猫咖", "擅长繁育", "擅长派遣", "好喂养", "亲人", "爱干净",
	"活泼", "安静", "独立", "贪吃", "聪明", "爱撒娇"
]
const QUALITY_RANKS := {"普通": 1, "良好": 2, "稀有": 3, "臻品": 4, "传说": 5}

var coins: int = 320
var reputation: int = 0
var manager: Dictionary = Manager.legacy()
var house_level: int = 1
var _legacy_house_spaces := 0
var cafe_level: int = 1
var food_stock: int = 12
var toy_uses: int = 5
var premium_food := 0
var premium_toys := 0
var health_items := 0
var breed_boosts := 0
var treatment_boosts := 2
var needs_tick := 0.0
var _cleaning_ticks := 0
var cats: Array[Dictionary] = []
var collected_breeds: Dictionary = {}
var collected_coats: Dictionary = {}
var collected_eyes: Dictionary = {}
var coat_misses: Dictionary = {}
var last_kitten_id := -1
var birth_unread := false
var pending_kitten := {}
var _next_cat_id := 1
var cafe_slots: Array[int] = [-1, -1, -1]
var cafe_pending: int = 0
var cafe_operation: Dictionary = {}
var breeding: Dictionary = {}
var last_saved_at: int = 0
var market_refreshes: int = 0
var market_cats: Array[Dictionary] = []
var events: Array[Dictionary] = []
var adoptions := {}
var adoption_mail: Array[Dictionary] = []
var dispatches: Array[Dictionary] = []
var competition: Dictionary = {}
var competition_date := ""
var competition_uses := 0
var competition_history: Array[Dictionary] = []
## The first post-tutorial story keeps its temporary cat outside the roster
## until the player finishes caring for it. Stage 0 means not started, 5 done.
var rescue_story: Dictionary = {}
var furniture: Dictionary = {"litter_box": 1, "cat_tree": 0, "bed": 0, "coffee_table": 1, "window": 1, "plant": 0}
# All copies of a furniture type share a single level.
var furniture_counts: Dictionary = furniture.duplicate()
var treatment_slots: Array[Dictionary] = []
var clinic_beds := 3
var room_layouts := {"cafe": {"coffee_table": [8, 6], "window": [11, 5]}, "house": {"litter_box": [11, 3]}}
var settings := {"left": true, "right": true, "badges": true}
var tasks: Dictionary = {"daily_feed": 0, "daily_play": 0, "weekly_collect": 0}
var last_daily_reset: int = 0
var last_weekly_reset: int = 0
var room_cleanliness: int = 100
var room_clean_cost: int = 20
var tap_income_date := ""
var tap_income_count := 0
var tap_income_last_at: float = 0.0
var tap_income_intro_count := 0

func _ready() -> void:
	if not load_game():
		reset_for_new_game()
		_save_now()

func manager_xp() -> int:
	return int(manager.xp)

func manager_level() -> int:
	return Manager.level_for(manager_xp())

func rename_manager(value: String) -> bool:
	return _rename(manager, value)

func rename_cat(cat_id: int, value: String) -> bool:
	return _rename(get_cat(cat_id), value)

func _rename(record: Dictionary, value: String) -> bool:
	var display_name := Names.clean(value)
	if record.is_empty() or not Names.error(display_name).is_empty() or display_name == record.name:
		return false
	var original: String = record.name
	record.name = display_name
	# A live bracket follows this cat. Finished matches keep their original names.
	var in_match: bool = record.has("id") and int(competition.get("cat_id", -1)) == int(record.id) \
		and not competition.get("finished", false)
	if in_match:
		competition.cat_name = display_name
	if _save_now():
		return true
	record.name = original
	if in_match:
		competition.cat_name = original
	return false

func unlocked(key: String) -> bool:
	return manager.legacy or manager_level() >= Manager.required(key)

func guide_active() -> bool:
	return manager.guide

func guide_seen(key: String) -> bool:
	return Manager.guide_seen(manager, key)

func mark_guide(key: String) -> void:
	if not guide_active():
		return
	Manager.mark_guide(manager, key)
	_save_now()

func set_guide(active: bool) -> void:
	if manager.guide != active:
		manager.guide = active
		_save_now()

func delete_save() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH)) == OK

func reset_for_new_game() -> void:
	manager = Manager.fresh()
	coins = 320
	reputation = 0
	house_level = 1
	_legacy_house_spaces = 0
	cafe_level = 1
	food_stock = 12
	toy_uses = 5
	premium_food = 0
	premium_toys = 0
	health_items = 0
	breed_boosts = 0
	treatment_boosts = 2
	needs_tick = 0.0
	_cleaning_ticks = 0
	cats = [make_cat(1, "奶糖", "英短", "普通", 1, "好喂养"),
		make_cat(2, "团子", "布偶", "良好", 2, "擅长猫咖"),
		make_cat(3, "橘宝", "橘猫", "普通", 1, "亲人")]
	collected_breeds.clear()
	collected_coats.clear()
	collected_eyes.clear()
	coat_misses.clear()
	last_kitten_id = -1
	birth_unread = false
	pending_kitten = {}
	_next_cat_id = 4
	# Only a new game starts staffed. This assignment grants no manager XP.
	cafe_slots = [2, -1, -1]
	reconcile_cafe_slots()
	record_owned_breeds()
	cafe_pending = 0
	cafe_operation = {}
	breeding = {}
	last_saved_at = 0
	market_refreshes = 0
	market_cats.clear()
	events.clear()
	adoptions.clear()
	adoption_mail.clear()
	dispatches.clear()
	competition = {}
	competition_date = Time.get_date_string_from_system()
	competition_uses = 0
	competition_history.clear()
	rescue_story.clear()
	last_dispatch_results.clear()
	last_dispatch_reward = ""
	dispatch_history.clear()
	furniture = {"litter_box": 1, "cat_tree": 0, "bed": 0, "coffee_table": 1, "window": 1, "plant": 0}
	furniture_counts = furniture.duplicate()
	treatment_slots.clear()
	clinic_beds = 3
	room_layouts = {"cafe": {"coffee_table": [8, 6], "window": [11, 5]}, "house": {"litter_box": [11, 3]}}
	settings = {"left": false, "right": false, "badges": true}
	tasks = {"daily_feed": 0, "daily_play": 0, "weekly_collect": 0}
	last_daily_reset = 0
	last_weekly_reset = 0
	room_cleanliness = 100
	room_clean_cost = 20
	tap_income_date = Time.get_date_string_from_system()
	tap_income_count = 0
	tap_income_last_at = 0.0
	tap_income_intro_count = 0

func manager_record(key: String, amount := 1) -> void:
	Manager.record(manager, key, amount)

func add_cafe_pending(amount: int) -> void:
	if amount <= 0:
		return
	cafe_pending += amount

func save_game() -> void:
	_save_now()

func _roll_tap_income_day() -> bool:
	var today := Time.get_date_string_from_system()
	if tap_income_date == today:
		return false
	tap_income_date = today
	tap_income_count = 0
	tap_income_last_at = 0.0
	return true

## Returns the current active-income state for the HUD without granting coins.
## The date is checked here as well as when tapping so the counter refreshes
## after an overnight return even if the player never opened another page.
func tap_income_status() -> Dictionary:
	if _roll_tap_income_day():
		_save_now()
	var now := Time.get_unix_time_from_system()
	var wait := maxf(0.0, TAP_INCOME_COOLDOWN - (now - tap_income_last_at))
	return {"count": tap_income_count, "limit": TAP_INCOME_DAILY_LIMIT,
		"remaining": maxi(0, TAP_INCOME_DAILY_LIMIT - tap_income_count),
		"wait": wait, "amount": TAP_INCOME_AMOUNT}

## Give the player a tiny, explicit cafe interaction while the timed systems
## are running. The result includes a reason so the UI can explain why a tap
## did not pay out instead of making the button appear broken.
func tap_cafe_for_coins() -> Dictionary:
	if _roll_tap_income_day():
		_save_now()
	var now := Time.get_unix_time_from_system()
	if tap_income_count >= TAP_INCOME_DAILY_LIMIT:
		return {"ok": false, "reason": "limit", "count": tap_income_count,
			"limit": TAP_INCOME_DAILY_LIMIT, "remaining": 0, "amount": TAP_INCOME_AMOUNT}
	var wait := maxf(0.0, TAP_INCOME_COOLDOWN - (now - tap_income_last_at))
	# Let the three tutorial taps feel immediate. After the introduction,
	# retain a short cooldown so the prop supplements the economy.
	if tap_income_count >= 3 and wait > 0.0:
		return {"ok": false, "reason": "cooldown", "wait": wait,
			"count": tap_income_count, "limit": TAP_INCOME_DAILY_LIMIT,
			"remaining": TAP_INCOME_DAILY_LIMIT - tap_income_count,
			"amount": TAP_INCOME_AMOUNT}
	tap_income_last_at = now
	tap_income_count += 1
	tap_income_intro_count = mini(3, tap_income_intro_count + 1)
	coins += TAP_INCOME_AMOUNT
	_save_now()
	return {"ok": true, "reason": "paid", "count": tap_income_count,
		"limit": TAP_INCOME_DAILY_LIMIT,
		"remaining": TAP_INCOME_DAILY_LIMIT - tap_income_count,
		"amount": TAP_INCOME_AMOUNT}

func start_rescue_story() -> bool:
	# This is a guaranteed post-guide story reward. The cat stays temporary
	# outside the roster until the final scene, so a full starter cattery never
	# prevents the player from seeing the story.
	if not rescue_story.is_empty() or guide_active():
		return false
	var cat_id := next_cat_id()
	_next_cat_id = cat_id + 1
	var cat := make_cat(cat_id, "小灰团", "英短", "普通", 1, "亲人")
	cat.health = 34
	cat.satiety = 16
	cat.mood = 20
	cat.bond = 0
	cat.story_dirty = true
	cat.attraction_roll = 0.86
	rescue_story = {"stage": 1, "cat": cat}
	_save_now()
	return true

func rescue_story_step() -> int:
	return int(rescue_story.get("stage", 0))

func rescue_story_cat() -> Dictionary:
	var cat: Variant = rescue_story.get("cat", {})
	return cat if cat is Dictionary else {}

func advance_rescue_story() -> bool:
	var stage := rescue_story_step()
	var cat := rescue_story_cat()
	if cat.is_empty() or stage < 1 or stage > 4:
		return false
	match stage:
		1:
			cat.health = 48
			cat.mood = 27
			rescue_story.stage = 2
		2:
			cat.health = 70
			cat.mood = 40
			cat.story_dirty = false
			rescue_story.stage = 3
		3:
			cat.satiety = 82
			cat.health = 84
			cat.mood = 55
			rescue_story.stage = 4
		4:
			cat.satiety = 100
			cat.health = 100
			cat.mood = 88
			cat.bond = 18
			cat.quality = "良好"
			cat.story_dirty = false
			cat.attraction_roll = 1.08
			ensure_traits(cat)
			cats.append(cat)
			_record_discovery(cat)
			rescue_story.stage = 5
	rescue_story["cat"] = cat
	_save_now()
	return true

func make_cat(cat_id: int, cat_name: String, breed: String, quality: String, tier: int, personality: String) -> Dictionary:
	# `tier` is retained in the signature for save/script compatibility. The
	# breed table is authoritative so callers cannot create a mismatched tier.
	var canonical_tier := breed_tier(breed)
	var cat := {"id": cat_id, "name": cat_name, "breed": breed, "quality": quality, "tier": canonical_tier,
		"level": 1, "upgrade_spent": 0, "trait": personality, "health": 100, "satiety": 70, "mood": 72, "bond": 0,
		"sick": false, "at_cafe": false, "breeding": false, "dispatching": false,
		"last_update": Time.get_unix_time_from_system()}
	cat.attraction_roll = _roll_attraction(cat)
	ensure_traits(cat)
	return cat

func canonical_breed(breed: String) -> String:
	return BREED_ALIASES.get(breed, breed)

func breed_tier(breed: String) -> int:
	var index := BREEDS.find(canonical_breed(breed))
	return 1 + floori(float(maxi(0, index)) / BREEDS_PER_TIER)

func breeds_at_tier(tier: int) -> Array:
	if tier < 1 or tier > MAX_TIER:
		return []
	return BREEDS.slice((tier - 1) * BREEDS_PER_TIER, tier * BREEDS_PER_TIER)

func unlocked_breeds() -> Array:
	return BREEDS.slice(0, house_level * BREEDS_PER_TIER)

func record_owned_breeds() -> void:
	for cat in cats:
		_next_cat_id = maxi(_next_cat_id, int(cat.id) + 1)
		_record_discovery(cat)

func _record_discovery(cat: Dictionary) -> void:
	var breed := canonical_breed(String(cat.get("breed", "")))
	if breed in BREEDS:
		collected_breeds[breed] = true
		if cat.get("coat_variant", "") == Breeding.rare_name(breed):
			collected_coats[breed] = true
		if cat.get("odd_eyes", false):
			collected_eyes[breed] = true

func next_cat_id() -> int:
	# IDs in regulars' letters and birth cards must never refer to a replacement.
	record_owned_breeds()
	return _next_cat_id

func market_quality_limit(at_level: int = house_level) -> int:
	return MARKET_QUALITY_CAPS[mini(at_level, MARKET_QUALITY_CAPS.size()) - 1]

func house_capacity(at_level: int = house_level) -> int:
	return maxi(_legacy_house_spaces, Progression.house_spaces(at_level))

func free_cat_spaces() -> int:
	# A family keeps first claim on the next vacancy, even after a full-house birth.
	return maxi(0, house_capacity() - cats.size() - int(not breeding.is_empty()) - int(not pending_kitten.is_empty()))

func house_upgrade_cost() -> int:
	if house_level >= Progression.RELEASE_LEVEL:
		return 0
	return Progression.expansion_price(Progression.HOUSE_BASE_COST, house_level)

func upgrade_house(expected_level: int) -> bool:
	var cost := house_upgrade_cost()
	if house_level != expected_level or cost <= 0 or coins < cost:
		return false
	coins -= cost
	house_level += 1
	_save_now()
	return true

## Apply the breed rule to a cat loaded from an old save or created by a system flow.
func normalize_cat_tier(cat: Dictionary) -> void:
	if cat.is_empty():
		return
	cat.tier = breed_tier(String(cat.get("breed", "")))
	if not cat.has("attraction_roll"):
		cat.attraction_roll = _roll_attraction(cat)
	cat.upgrade_spent = maxi(0, int(cat.get("upgrade_spent", 0)))
	ensure_traits(cat)

func _roll_attraction(cat: Dictionary) -> float:
	var tier := clampi(int(cat.get("tier", 1)), 1, MAX_TIER)
	var spread := float(CafeEconomy.ATTRACT_VARIANCE.get(tier, 0.08))
	var rng := RandomNumberGenerator.new()
	rng.seed = (str(cat.get("id", 0)) + str(cat.get("name", "")) + str(cat.get("breed", "")) + str(cat.get("quality", ""))).hash()
	return snapped(rng.randf_range(1.0 - spread, 1.0 + spread), 0.001)

## Add or repair the personality profile on a cat. Old saves only had one
## `trait`, so it remains the first tag while the rest are generated locally.
func ensure_traits(cat: Dictionary) -> void:
	if cat.is_empty():
		return
	var saved: Array = []
	var raw = cat.get("traits", [])
	if raw is Array:
		for item in raw:
			var tag := String(item).strip_edges()
			if not tag.is_empty() and not saved.has(tag):
				saved.append(tag)
	var primary := String(cat.get("trait", "亲人")).strip_edges()
	if primary.is_empty():
		primary = "亲人"
	if not saved.has(primary):
		saved.push_front(primary)
	var quality := String(cat.get("quality", "普通"))
	var target := trait_count(cat)
	if saved.size() < target:
		saved = _generate_traits(cat, target, saved)
	elif saved.size() > 6:
		saved.resize(6)
	cat.traits = saved
	var ranks: Dictionary = {}
	var old_ranks = cat.get("trait_ranks", {})
	if old_ranks is Dictionary:
		for tag in saved:
			if old_ranks.has(tag):
				ranks[tag] = clampi(int(old_ranks[tag]), 1, 5)
	var base_rank := quality_rank(quality)
	for index in saved.size():
		var tag: String = saved[index]
		if not ranks.has(tag):
			ranks[tag] = base_rank if index == 0 else _trait_roll_rank(cat, index)
	cat.trait_ranks = ranks
	cat.trait = String(saved[0])

func quality_rank(quality: String) -> int:
	return clampi(int(QUALITY_RANKS.get(quality, 1)), 1, 5)

func trait_count(cat: Dictionary) -> int:
	if cat.is_empty():
		return 0
	var tier := breed_tier(String(cat.get("breed", "")))
	var extra := int(quality_rank(String(cat.get("quality", "普通"))) >= 4)
	return mini(6, 3 + int(tier >= 3) + int(tier >= 6) + int(tier >= 9) + extra)

func _trait_roll_rank(cat: Dictionary, index: int) -> int:
	var seed := (str(cat.get("id", 0)) + str(cat.get("breed", "")) + str(index)).hash()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var quality := quality_rank(String(cat.get("quality", "普通")))
	var rank := quality + rng.randi_range(-1, 1)
	var tier := breed_tier(String(cat.get("breed", "")))
	if rng.randf() < (tier - 1) * 0.08:
		rank += 1
	return clampi(rank, 1, mini(5, quality + 1))

func _generate_traits(cat: Dictionary, target: int, current: Array) -> Array:
	var result := current.duplicate()
	var pool := PERSONALITY_TAGS.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = (str(cat.get("id", 0)) + str(cat.get("name", "")) + str(cat.get("breed", ""))).hash()
	for index in range(pool.size() - 1, 0, -1):
		var swap := rng.randi_range(0, index)
		var value = pool[index]
		pool[index] = pool[swap]
		pool[swap] = value
	for tag in pool:
		if result.size() >= target:
			break
		if not result.has(tag):
			result.append(tag)
	return result

func quality_income(quality: String) -> int:
	return {"普通": 1, "良好": 2, "稀有": 4, "臻品": 8, "传说": 16}.get(quality, 1)

func get_cat(cat_id: int) -> Dictionary:
	for cat in cats:
		if int(cat.id) == cat_id:
			return cat
	return {}

func care_wish() -> Dictionary:
	if not tasks.has("wish_action"):
		return {}
	return Care.wish(tasks, get_cat(int(tasks.get("wish_cat", -1))))

func feed(cat_id: int, amount: int = 20, premium := false) -> bool:
	if premium and premium_food <= 0 or not premium and food_stock <= 0:
		return false
	var cat := get_cat(cat_id)
	if cat.is_empty() or int(cat.satiety) >= 100:
		return false
	if premium:
		premium_food -= 1
		amount = 40
		cat.premium_seconds = Care.PREMIUM_SECONDS
	else:
		food_stock -= 1
	Care.reward_care(tasks, cat, "feed")
	cat.satiety = mini(100, int(cat.satiety) + amount)
	cat.health = mini(100, int(cat.health) + 2)
	cat.mood = mini(100, int(cat.mood) + 3)
	tasks.daily_feed = int(tasks.get("daily_feed", 0)) + 1
	manager_record("feed", cat_id)
	_save_now()
	return true

func play(cat_id: int, premium := false) -> bool:
	if not _play_once(get_cat(cat_id), premium):
		return false
	_save_now()
	return true

func _play_once(cat: Dictionary, premium: bool) -> bool:
	if premium and premium_toys <= 0 or not premium and toy_uses <= 0:
		return false
	if cat.is_empty() or int(cat.mood) >= 100:
		return false
	if premium:
		premium_toys -= 1
	else:
		toy_uses -= 1
	Care.reward_care(tasks, cat, "play")
	cat.mood = mini(100, int(cat.mood) + (24 if premium else 12))
	tasks.daily_play = int(tasks.get("daily_play", 0)) + 1
	manager_record("play")
	return true

func play_needs() -> Array:
	return cats.filter(func(cat: Dictionary) -> bool: return int(cat.mood) < CARE_MOOD)

func play_all() -> String:
	var waiting := play_needs()
	if waiting.is_empty():
		return "没有心情低于 %d 的猫咪" % CARE_MOOD
	if toy_uses + premium_toys <= 0:
		return "玩具次数不足，请前往商店补充"
	waiting.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.mood) == int(b.mood):
			return int(a.id) < int(b.id)
		return int(a.mood) < int(b.mood))
	var played := 0
	for cat in waiting:
		if not _play_once(cat, toy_uses <= 0):
			break
		played += 1
	if played > 0:
		_save_now()
	if played < waiting.size():
		return "玩具不足，已陪玩 %d 只，还有 %d 只未陪玩" % [played, waiting.size() - played]
	return "已陪玩 %d 只猫咪，剩余玩具 %d 次" % [played, toy_uses + premium_toys]

# Only the primary activities block one another. Dispatch is a parallel job.
func cat_unavailable_reason(cat: Dictionary) -> String:
	if cat.is_empty():
		return "猫咪不存在"
	if bool(cat.get("breeding", false)):
		return "繁育中"
	if bool(cat.get("treatment", false)):
		return "治疗中"
	if bool(cat.get("sick", false)) or int(cat.get("health", 100)) <= 0:
		return "生病"
	return ""

func departure_reason(cat: Dictionary) -> String:
	if cat.get("dispatching", false):
		return "派遣中"
	var reason := cat_unavailable_reason(cat)
	if not reason.is_empty():
		return reason
	# Keep enough cats for a pair and a host. An extra kitten in a full basket can leave.
	if not unlocked("market") and cats.size() <= 3 and cats.has(cat):
		return "市场开放前需保留三只猫"
	return ""

func reconcile_cafe_slots() -> void:
	# Slots are authoritative. Derive the house flag from unique, eligible IDs.
	for cat in cats:
		cat.at_cafe = false
	while cafe_slots.size() < Progression.cafe_shifts(cafe_level):
		cafe_slots.append(-1)
	for slot in cafe_slots.size():
		if cafe_slots[slot] < 0:
			cafe_slots[slot] = -1
			continue
		var cat := get_cat(cafe_slots[slot])
		if not cat_unavailable_reason(cat).is_empty() or bool(cat.at_cafe):
			cafe_slots[slot] = -1
		else:
			cat.at_cafe = true

func cafe_cat_at(slot: int) -> Dictionary:
	if slot < 0 or slot >= cafe_slots.size() or cafe_slots[slot] < 0:
		return {}
	var cat := get_cat(cafe_slots[slot])
	if not bool(cat.get("at_cafe", false)) or not cat_unavailable_reason(cat).is_empty():
		return {}
	return cat

func put_at_cafe(cat_id: int, slot: int, manual := true) -> bool:
	if slot < 0 or slot >= cafe_slots.size() or cafe_slots[slot] != -1:
		return false
	var cat := get_cat(cat_id)
	if not cat_unavailable_reason(cat).is_empty() or bool(cat.at_cafe) or cafe_slots.has(cat_id):
		return false
	cafe_slots[slot] = cat_id
	cat.at_cafe = true
	if manual:
		manager_record("shift")
	_save_now()
	return true

func can_treat_for_cafe(cat: Dictionary) -> bool:
	if cat.is_empty() or bool(cat.get("at_cafe", false)) or bool(cat.get("breeding", false)):
		return false
	if treatment_boosts <= 0:
		return false
	if bool(cat.get("treatment", false)):
		return treatment_slots.any(func(job: Dictionary) -> bool: return int(job.get("cat_id", -1)) == int(cat.id))
	return bool(cat.get("sick", false)) and treatment_slots.size() < treatment_capacity()

func treat_and_assign(cat_id: int, slot: int) -> bool:
	if slot < 0 or slot >= cafe_slots.size() or cafe_slots[slot] != -1:
		return false
	var cat := get_cat(cat_id)
	if not can_treat_for_cafe(cat):
		return false
	# Use one boost, just as in the treatment room.
	if not bool(cat.get("treatment", false)) and not start_treatment(cat_id):
		return false
	if not use_treatment_boost(cat_id):
		return false
	process_treatments()
	return put_at_cafe(cat_id, slot)

func remove_from_cafe(slot: int) -> void:
	if slot < 0 or slot >= cafe_slots.size():
		return
	var cat_id := cafe_slots[slot]
	if cat_id != -1:
		var cat := get_cat(cat_id)
		if not cat.is_empty():
			cat.at_cafe = false
		cafe_slots[slot] = -1
		_save_now()

func start_breeding(first_id: int, second_id: int, focus: Dictionary = {}) -> bool:
	if not breeding.is_empty() or birth_unread or not pending_kitten.is_empty() or first_id == second_id:
		return false
	var first := get_cat(first_id)
	var second := get_cat(second_id)
	if not cat_unavailable_reason(first).is_empty() or not cat_unavailable_reason(second).is_empty():
		return false
	var odds := Breeding.forecast(self, first, second)
	if odds.outcomes.is_empty():
		return false
	if not focus.is_empty():
		var side := int(focus.get("parent", -1))
		if side not in [0, 1] or not [first, second][side].traits.has(focus.get("tag", "")):
			return false
	# Only leave the shift after every check succeeds. Keep the two indices
	# with this litter, including -1 for a parent who was already at home.
	var slots := [cafe_slots.find(first_id), cafe_slots.find(second_id)]
	first.breeding = true
	second.breeding = true
	reconcile_cafe_slots()
	breeding = {"first": first_id, "second": second_id, "finish": Time.get_unix_time_from_system() + int(odds.seconds),
		"return_slots": slots, "focus": focus.duplicate(), "odds": odds, "roll": randi()}
	_save_now()
	return true

func accelerate_breeding() -> bool:
	var now := Time.get_unix_time_from_system()
	var seconds := Breeding.boost_seconds(breeding)
	if breed_boosts <= 0 or seconds <= 0 or now >= float(breeding.finish):
		return false
	breed_boosts -= 1
	breeding.boosts_used = int(breeding.get("boosts_used", 0)) + 1
	breeding.finish = maxf(now, float(breeding.finish) - seconds)
	if not process_breeding():
		_save_now()
	return true

func cancel_breeding() -> bool:
	if breeding.is_empty():
		return false
	_release_parents()
	_save_now()
	return true

func _release_parents() -> void:
	var slots: Array = breeding.get("return_slots", [])
	var ids := [breeding.first, breeding.second]
	for i in ids.size():
		var id := int(ids[i])
		var parent := get_cat(id)
		if parent.is_empty():
			continue
		parent.breeding = false
		var slot := int(slots[i]) if i < slots.size() else -1
		if slot >= 0 and slot < cafe_slots.size() and cafe_slots[slot] == -1 \
				and not cafe_slots.has(id) and cat_unavailable_reason(parent).is_empty():
			cafe_slots[slot] = id
	breeding.clear()
	reconcile_cafe_slots()

func process_breeding(now := Time.get_unix_time_from_system(), persist := true) -> bool:
	if breeding.is_empty() or not pending_kitten.is_empty() or now < float(breeding.finish):
		return false
	var first := get_cat(int(breeding.first))
	var second := get_cat(int(breeding.second))
	if first.is_empty() or second.is_empty():
		_release_parents()
		if persist:
			_save_now()
		return false
	# Generate and persist once. The roster, album, floor and adoption board
	# only see the new kitten when the player opens its basket.
	pending_kitten = Breeding.newborn(self, next_cat_id(), [first, second], breeding)
	last_kitten_id = int(pending_kitten.id)
	_next_cat_id = last_kitten_id + 1
	birth_unread = true
	var minutes := int(breeding.get("odds", {}).get("base_minutes", Breeding.base_minutes(self, first, second)))
	pending_kitten.birth_minutes = minutes
	_release_parents()
	Tasks.count_birth(tasks, minutes)
	if persist:
		_save_now()
	return true

func reveal_birth() -> bool:
	if not birth_unread:
		return false
	# Old saves already added the kitten to the roster and updated its streak.
	if not pending_kitten.is_empty():
		var kind := str(pending_kitten.breed)
		coat_misses[kind] = int(coat_misses.get(kind, 0)) + 1 if pending_kitten.coat_variant == "" else 0
		_record_discovery(pending_kitten)
		if cats.size() < house_capacity():
			_move_in_kitten()
	birth_unread = false
	manager_record("birth")
	_save_now()
	return true

# A revealed kitten stays outside the roster while waiting for a home.
# Only the basket, handover and sale flows may resolve its ID before it moves in.
func basket_ready() -> bool:
	return not birth_unread and not pending_kitten.is_empty()

func _move_in_kitten() -> void:
	pending_kitten.last_update = Time.get_unix_time_from_system()
	cats.append(pending_kitten)
	pending_kitten = {}

func keep_kitten(cat_id: int) -> bool:
	if not basket_ready() or int(pending_kitten.id) != cat_id or cats.size() >= house_capacity():
		return false
	_move_in_kitten()
	_save_now()
	return true

func kitten_swap_reason(kitten_id: int, old_id: int) -> String:
	if not basket_ready() or int(pending_kitten.id) != kitten_id or not get_cat(kitten_id).is_empty():
		return "猫篮里的小猫已变更"
	if cats.size() < house_capacity():
		return "已有空位，可直接留养"
	if cats.size() > house_capacity():
		return "请先腾出更多猫位"
	var reason := cat_unavailable_reason(pending_kitten)
	if not reason.is_empty():
		return reason
	return departure_reason(get_cat(old_id))

func swap_kitten(kitten_id: int, old_id: int, expected_price: int) -> bool:
	# Recheck the confirmation and commit the sale, move and shift only once.
	if not kitten_swap_reason(kitten_id, old_id).is_empty():
		return false
	var old := get_cat(old_id)
	var price := CafeEconomy.sell_price(old)
	if price != expected_price:
		return false
	var slot := cafe_slots.find(old_id)
	_release_cat(old)
	coins += price
	_move_in_kitten()
	if slot >= 0:
		cafe_slots[slot] = kitten_id
		reconcile_cafe_slots()
	_save_now()
	return true

func departure_cat(cat_id: int) -> Dictionary:
	if basket_ready() and int(pending_kitten.id) == cat_id:
		return pending_kitten
	return get_cat(cat_id)

func upgrade_cat(cat_id: int, expected_level: int) -> bool:
	var cat := get_cat(cat_id)
	if cat.is_empty() or CafeEconomy.level(cat) != expected_level:
		return false
	var cost := CafeEconomy.upgrade_cost(cat)
	if cost <= 0 or coins < cost:
		return false
	coins -= cost
	cat.level = expected_level + 1
	cat.upgrade_spent = int(cat.get("upgrade_spent", 0)) + cost
	_save_now()
	return true

func sell_cat(cat_id: int) -> int:
	var cat := departure_cat(cat_id)
	if not departure_reason(cat).is_empty():
		return 0
	var price := CafeEconomy.sell_price(cat)
	_release_cat(cat)
	coins += price
	_save_now()
	return price

func _release_cat(cat: Dictionary) -> void:
	var cat_id := int(cat.id)
	if last_kitten_id == cat_id:
		last_kitten_id = -1
		birth_unread = false
	if not pending_kitten.is_empty() and int(pending_kitten.id) == cat_id:
		pending_kitten = {}
		return
	record_owned_breeds()
	preload("res://scripts/cafe_regulars.gd").on_sale(self, cat)
	for slot in cafe_slots.size():
		if cafe_slots[slot] == cat_id:
			cafe_slots[slot] = -1
	cat.at_cafe = false
	for index in range(cats.size() - 1, -1, -1):
		if int(cats[index].id) == cat_id:
			cats.remove_at(index)
			break

func adoption_board() -> Array:
	if Adoption.refresh(self):
		_save_now()
	return adoptions.orders

func adoption_reason(order: Dictionary, cat: Dictionary) -> String:
	if order.is_empty() or not order.get("cat", {}).is_empty():
		return "委托已完成"
	if not Adoption.matches(self, order, cat):
		return "不符合要求"
	var in_basket := not pending_kitten.is_empty() and int(cat.id) == int(pending_kitten.id)
	if in_basket and birth_unread:
		return "请先打开猫篮"
	var reason := departure_reason(cat)
	if not reason.is_empty():
		return reason
	if cat.at_cafe:
		return "猫咖营业中"
	if cats.size() <= 1 and not in_basket:
		return "需保留最后一只猫"
	return ""

func complete_adoption(order_id: String, cat_id: int) -> int:
	# Look up the active request again. Never trust the UI's cached bonus or
	# eligibility, and persist the payment and removal in a single save.
	var board := adoption_board()
	var cat := departure_cat(cat_id)
	for order in board:
		if order.id != order_id:
			continue
		if not adoption_reason(order, cat).is_empty():
			return 0
		var amount := CafeEconomy.sell_price(cat) + Adoption.reward(order, cat)
		order.cat = Adoption.keepsake(cat)
		order.paid = amount
		Adoption.complete(self, order)
		_release_cat(cat)
		coins += amount
		Tasks.count(tasks, "adopt")
		_save_now()
		return amount
	return 0

func deliver_adoption_mail() -> int:
	var now := int(Time.get_unix_time_from_system())
	var count := 0
	for i in range(adoption_mail.size() - 1, -1, -1):
		var mail := adoption_mail[i]
		if int(mail.due) > now:
			continue
		queue_event("%s的新家" % mail.cat.name, mail.message, 0,
			{"kind": "adoption", "family": mail.family, "cat": mail.cat, "glyph": mail.glyph})
		adoption_mail.remove_at(i)
		count += 1
	if count:
		_save_now()
	return count

func collect_income(_minutes: int = 1) -> int:
	var amount := maxi(0, cafe_pending)
	cafe_pending = 0
	if amount <= 0:
		return 0
	coins += amount
	tasks.weekly_collect = int(tasks.get("weekly_collect", 0)) + amount
	manager_record("collect", amount)
	_save_now()
	return amount

func assign_first_available_to_cafe() -> bool:
	for index in cats.size():
		if put_at_cafe(int(cats[index].id), cafe_slots.find(-1)):
			return true
	return false

func market_free() -> bool:
	return tasks.get("market_day", "") != Time.get_date_string_from_system()

func market_unseen() -> bool:
	return tasks.get("market_stock_day", tasks.get("market_day", "")) != Time.get_date_string_from_system()

func upcoming_market() -> Array[Dictionary]:
	# Preview the same deterministic batch without opening the market, changing
	# a locked offer or marking the day's recommendation as seen.
	var old_day: String = tasks.get("market_stock_day", tasks.get("market_day", ""))
	if (old_day.is_empty() and market_cats.is_empty()) or (not old_day.is_empty() and market_unseen()):
		return _stock_with_lock(true)
	return market_cats

func ensure_market() -> void:
	var today := Time.get_date_string_from_system()
	if tasks.get("market_stock_day", "") == today:
		return
	# Older saves only dated the first refresh. Preserve that day's stock,
	# including an empty shelf, and never silently spend the free refresh.
	market_cats = upcoming_market()
	if market_free():
		market_refreshes = 0
	tasks.market_stock_day = today
	_save_now()

func market_lock() -> Dictionary:
	for offer in market_cats:
		if offer.get("locked", false):
			return offer
	return {}

func toggle_market_lock(offer: Dictionary) -> bool:
	if market_unseen() or not market_cats.has(offer):
		return false
	var current := market_lock()
	var unlock := current == offer
	current.erase("locked")
	if not unlock:
		market_cats[market_cats.find(offer)].locked = true
	_save_now()
	return true

func _stock_with_lock(daily: bool) -> Array[Dictionary]:
	var held := market_lock().duplicate(true)
	var batch := _market_batch(daily)
	if not held.is_empty():
		# Keep the featured listing and the top-quality slot available.
		var original := MARKET_NAMES.find(held.name)
		var slot := clampi(original, 1, MARKET_NAMES.size() - 2)
		if original >= 0 and original != slot:
			batch[original].name = MARKET_NAMES[slot]
		if daily and held.get("highlight", "") == "今日推荐":
			held.highlight = ""
		batch[slot] = held
	return batch

func refresh_market(free_refresh: bool = false) -> bool:
	ensure_market()
	if free_refresh != market_free() or market_refreshes >= 10:
		return false
	if free_refresh:
		tasks.market_day = Time.get_date_string_from_system()
	else:
		var cost := 100 * (market_refreshes + 1)
		if coins < cost:
			return false
		coins -= cost
		market_refreshes += 1
	market_cats = _stock_with_lock(false)
	_save_now()
	return true

func _market_batch(daily := false) -> Array[Dictionary]:
	# Deal six from a daily shuffle. Even with only three available breeds
	# each refresh rotates the names and generates six new individual rolls.
	var breeds := unlocked_breeds()
	var rng := RandomNumberGenerator.new()
	var day := Time.get_date_string_from_system()
	rng.seed = day.hash()
	for i in range(breeds.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: String = breeds[i]
		breeds[i] = breeds[j]
		breeds[j] = swap
	var batch_id := 0 if daily else market_refreshes + 1
	var offset := batch_id * MARKET_NAMES.size()
	rng.seed = (day + ":" + str(batch_id)).hash()
	var highest := market_quality_limit()
	var qualities := [1, 1, 1, 2, maxi(2, highest - 1), highest]
	var batch: Array[Dictionary] = []
	for index in MARKET_NAMES.size():
		var position := (index + batch_id) % MARKET_NAMES.size()
		var breed: String = breeds[(offset + position) % breeds.size()]
		var tier := breed_tier(breed)
		var quality: int = qualities[index]
		var price: int = MARKET_PRICES[quality - 1] + 100 * (tier - 1) ** 3
		var id := rng.randi_range(100, 1000000)
		var tag: String = PERSONALITY_TAGS[rng.randi_range(0, PERSONALITY_TAGS.size() - 1)]
		var sample := make_cat(id, MARKET_NAMES[index], breed, quality_name(quality), tier, tag)
		var highlight := ""
		if daily and index == 0:
			highlight = "今日推荐"
		elif not daily and market_refreshes in [5, 10] and index == MARKET_NAMES.size() - 1:
			highlight = "精选保底"
		if not highlight.is_empty():
			var spread := float(CafeEconomy.ATTRACT_VARIANCE[tier])
			sample.attraction_roll = maxf(sample.attraction_roll, snappedf(1.0 + spread * 0.8, 0.001))
			for n in (1 if daily else 2):
				sample.trait_ranks[sample.traits[n]] = mini(5, quality + 1)
		batch.append({
			"id": id, "name": sample.name, "breed": breed,
			"highlight": highlight,
			"quality": quality, "tier": tier,
			"price": price, "trait": sample.trait, "traits": sample.traits,
			"trait_ranks": sample.trait_ranks, "attraction_roll": sample.attraction_roll
		})
	return batch

func market_preview(offer: Dictionary, id := 0) -> Dictionary:
	var breed := String(offer.breed)
	# Generate missing attributes from the listing, independent of the player's next cat ID.
	var cat := make_cat(int(offer.get("id", 0)), String(offer.name), breed, quality_name(int(offer.quality)),
		breed_tier(breed), String(offer.get("trait", "亲人")))
	var tags: Variant = offer.get("traits")
	var ranks: Variant = offer.get("trait_ranks")
	if tags is Array:
		cat.traits = tags.duplicate()
	cat.trait_ranks = ranks.duplicate() if ranks is Dictionary else {}
	if offer.has("attraction_roll"):
		cat.attraction_roll = float(offer.attraction_roll)
	ensure_traits(cat)
	cat.id = id
	return cat

func buy_market_cat(index: int) -> bool:
	if tasks.has("market_stock_day") and market_unseen():
		return false
	if index < 0 or index >= market_cats.size() or free_cat_spaces() == 0:
		return false
	var offer: Dictionary = market_cats[index]
	if breed_tier(offer.breed) > house_level or coins < int(offer.price):
		return false
	var purchased := market_preview(offer, next_cat_id())
	if purchased.is_empty():
		return false
	coins -= int(offer.price)
	cats.append(purchased)
	market_cats.remove_at(index)
	_save_now()
	return true

func quality_name(value: int) -> String:
	return ["普通", "良好", "稀有", "臻品", "传说"][clampi(value - 1, 0, 4)]

const Dispatch = preload("res://scripts/dispatch.gd")
var last_dispatch_reward := ""
var last_dispatch_results: Array[Dictionary] = []
var dispatch_history := {}

func competition_reset_day() -> void:
	Competition.ensure_day(self)

func cat_attraction(cat: Dictionary) -> float:
	return CafeEconomy.attraction(cat)

func competition_available() -> int:
	return Competition.remaining(self)

## Convert a cat's current care and cafe performance into the score used by
## the daily competition.  Competition.gd calls this through the GameState
## singleton, so keeping the calculation here also makes it available to
## future result previews without duplicating the attraction formula.
func competition_score(cat: Dictionary) -> int:
	if cat.is_empty():
		return 0
	var attraction := CafeEconomy.attraction(cat)
	var health := clampi(int(cat.get("health", 100)), 0, 100)
	var mood := clampi(int(cat.get("mood", 70)), 0, 100)
	var bond := clampi(int(cat.get("bond", 0)), 0, 100)
	var level := clampi(int(cat.get("level", 1)), 1, CafeEconomy.MAX_LEVEL)
	# Attraction is the main signal. Care stats and bond provide a modest
	# reason to look after the chosen competitor without eclipsing its quality.
	var score := 70.0 + attraction * 1.5 + health * 0.08 + mood * 0.10 + bond * 0.05 + (level - 1) * 2.0
	return clampi(roundi(score), 1, 220)

func start_competition(cat_id: int) -> bool:
	return Competition.start(self, cat_id)

func play_competition_round() -> Dictionary:
	var result: Dictionary = Competition.play_round(self)
	_save_now()
	return result

func dispatch_quote(cat: Dictionary, line: int, minutes := Dispatch.DEFAULT_MINUTES) -> Dictionary:
	var bonus := Progression.manager_bonus(manager_level())
	# Empty selection shows the same per-cat price before individual bonuses.
	if cat.is_empty():
		return Dispatch.base_reward(line, minutes, bonus, 0, house_level)
	return Dispatch.quote(cat, line, minutes, bonus, house_level)

func dispatch_extra_chance(minutes: int) -> int:
	return Dispatch.extra_chance(minutes, Progression.manager_bonus(manager_level()))

func dispatch_unavailable_reason(cat: Dictionary, line: int, minutes := Dispatch.DEFAULT_MINUTES) -> String:
	if line < 0 or line >= Dispatch.ROUTES.size():
		return "路线不存在"
	if not Dispatch.DURATIONS.has(minutes):
		return "时长无效"
	if cat.is_empty():
		return "猫咪不存在"
	if cat.get("dispatching", false):
		return "派遣中"
	if int(cat.satiety) < Dispatch.satiety_cost(line, minutes):
		return "饱腹不足"
	return ""

func start_dispatch(cat_id: int, line: int, minutes := Dispatch.DEFAULT_MINUTES) -> bool:
	return start_dispatch_team([cat_id], line, minutes)

func start_dispatch_team(ids: Array, line: int, minutes := Dispatch.DEFAULT_MINUTES) -> bool:
	if not _prepare_dispatch(ids, line, minutes):
		return false
	_save_now()
	return true

func _prepare_dispatch(ids: Array, line: int, minutes: int) -> bool:
	if ids.is_empty() or ids.size() > Dispatch.LIMIT or dispatches.any(func(job): return int(job.line) == line):
		return false
	# Validate everyone first so a stale selection never sends a partial team.
	var team := {}
	for id in ids:
		var cat := get_cat(int(id))
		if team.has(int(id)) or not dispatch_unavailable_reason(cat, line, minutes).is_empty():
			return false
		team[int(id)] = cat
	var finish := Time.get_unix_time_from_system() + minutes * 60
	var extra := randi_range(1, 100) <= dispatch_extra_chance(minutes)
	for cat in team.values():
		var job := dispatch_quote(cat, line, minutes)
		if extra:
			job.extra = Dispatch.EXTRAS[line].pick_random()
			job.extra_amount = Dispatch.extra_amount(team.values(), minutes)
			extra = false
		job.finish = finish
		cat.dispatching = true
		cat.satiety = int(cat.satiety) - Dispatch.satiety_cost(line, minutes)
		dispatches.append(job)
	return true

func process_dispatches() -> int:
	var completed := {}
	var now := Time.get_unix_time_from_system()
	for index in range(dispatches.size() - 1, -1, -1):
		var job: Dictionary = dispatches[index]
		if now < float(job.finish):
			continue
		var line := int(job.line)
		if not completed.has(line):
			completed[line] = []
		completed[line].push_front(job)
		dispatches.remove_at(index)
	if completed.is_empty():
		return 0
	var reward := 0
	last_dispatch_results = []
	for line in completed:
		var names := PackedStringArray()
		for job in completed[line]:
			var cat := get_cat(int(job.cat_id))
			if not cat.is_empty():
				cat.dispatching = false
				names.append(cat.name)
		var result := Dispatch.crew_result(completed[line], names)
		last_dispatch_results.append(result)
		dispatch_history[str(line)] = result
		reward += result.reward
		food_stock += result.food
		toy_uses += result.toys
		match result.extra_key:
			"premium_food": premium_food += result.extra_amount
			"breed_boosts": breed_boosts += result.extra_amount
			"treatment_boosts": treatment_boosts += result.extra_amount
			"premium_toys": premium_toys += result.extra_amount
	coins += reward
	Tasks.count(tasks, "dispatch", last_dispatch_results.size())
	manager_record("dispatch", last_dispatch_results.size())
	last_dispatch_reward = Dispatch.reward_text(last_dispatch_results)
	var drops := 0
	for result in last_dispatch_results:
		drops += int(result.extra_amount)
	if drops:
		last_dispatch_reward = "派遣带回 %d 金币和 %d 份惊喜" % [reward, drops]
	_save_now()
	return reward

func cleaning_cost() -> int:
	return 20 + house_level * 10 + cats.size() * 4

func clean_room() -> bool:
	var cost := cleaning_cost()
	if coins < cost: return false
	coins -= cost
	room_cleanliness = 100
	_cleaning_ticks = 0
	room_clean_cost = cost
	_save_now()
	return true

func offline_care(seconds: int) -> void:
	# The service caps the entire absence at 12 hours. Never soil the room or
	# reduce health during settlement, even if a cat was already hungry.
	if seconds <= 0:
		return
	for cat in cats:
		Care.advance(cat, seconds, true, bool(cafe_operation.get("is_open", true)), furniture)

func tick_cat_needs(seconds: float = 60.0) -> bool:
	if seconds <= 0:
		return false
	needs_tick += seconds
	if needs_tick + 0.000001 < 60.0:
		return false
	# Evaluate health at the original one-minute boundaries, including when
	# a single call covers a longer interval. Do not save every substep.
	while needs_tick + 0.000001 >= 60.0:
		needs_tick = maxf(0, needs_tick - 60.0)
		_care_minute()
	_save_now()
	return true

func _care_minute() -> void:
	# 1 cleanliness per 15 minutes at the base rate. All copies share a level.
	_cleaning_ticks += 100 - int(furniture.get("litter_box", 0)) * Care.CLEANING_REDUCTION
	room_cleanliness = maxi(0, room_cleanliness - _cleaning_ticks / 1500)
	_cleaning_ticks %= 1500
	for cat in cats:
		Care.advance(cat, 60, false, bool(cafe_operation.get("is_open", true)), furniture)
		if int(cat.satiety) < 15 or room_cleanliness < 20:
			cat.health = maxi(0, int(cat.health) - 1)
			if int(cat.health) < 50: cat.sick = true
		if bool(cat.sick):
			cat.sick_since = int(cat.get("sick_since", Time.get_unix_time_from_system()))
	Care.wish_minute(tasks, cats)
	reconcile_cafe_slots()

func start_treatment(cat_id: int) -> bool:
	if treatment_slots.size() >= treatment_capacity(): return false
	var cat: Dictionary = get_cat(cat_id)
	if cat.is_empty() or not bool(cat.sick): return false
	for slot in treatment_slots:
		if int(slot.get("cat_id", -1)) == cat_id: return false
	var finish: int = int(Time.get_unix_time_from_system()) + 120
	treatment_slots.append({"cat_id": cat_id, "finish": finish})
	cat.treatment = true
	reconcile_cafe_slots()
	_save_now()
	return true

func treatment_capacity() -> int:
	return clampi(maxi(clinic_beds, house_level - 1), 3, 5)

func process_treatments() -> int:
	var completed: int = 0
	for index in range(treatment_slots.size() - 1, -1, -1):
		var slot: Dictionary = treatment_slots[index]
		if int(Time.get_unix_time_from_system()) < int(slot.get("finish", 0)): continue
		var cat: Dictionary = get_cat(int(slot.get("cat_id", -1)))
		if not cat.is_empty():
			cat.sick = false
			cat.treatment = false
			cat.erase("sick_since")
			cat.health = 100
			cat.mood = mini(100, int(cat.mood) + 15)
		treatment_slots.remove_at(index)
		completed += 1
	if completed > 0: _save_now()
	return completed

func upgrade_treatment_room() -> bool:
	var cost: int = 300 + house_level * 250
	if coins < cost or treatment_capacity() >= 5: return false
	coins -= cost
	clinic_beds = treatment_capacity() + 1
	_save_now()
	return true

func use_treatment_boost(cat_id: int, minutes: int = 30) -> bool:
	if treatment_boosts <= 0 or minutes < 1:
		return false
	for slot in treatment_slots:
		if int(slot.get("cat_id", -1)) == cat_id and float(slot.finish) > Time.get_unix_time_from_system():
			treatment_boosts -= 1
			slot.finish = maxi(int(Time.get_unix_time_from_system()), int(slot.finish) - minutes * 60)
			_save_now()
			return true
	return false

func add_event(title: String, description: String, reward: int = 50) -> void:
	queue_event(title, description, reward)
	_save_now()

# Regulars queue their letters before the bill and save both together.
func queue_event(title: String, description: String, reward: int, details := {}) -> void:
	# A daily note and a regular's letter may arrive in the same second.
	var id := int(Time.get_unix_time_from_system())
	for entry in events:
		id = maxi(id, int(entry.id) + 1)
	var item := {"id": id, "title": title, "description": description, "reward": reward, "status": "待处理"}
	item.merge(details)
	events.push_front(item)
	if events.size() > 20:
		for index in range(events.size() - 1, 0, -1):
			if events[index].status != "待处理":
				events.remove_at(index)
				break

func resolve_event(event_id: int, accept: bool = true) -> bool:
	for event in events:
		if int(event.get("id", -1)) == event_id and String(event.get("status", "")) == "待处理":
			if event.get("kind") == "visit":
				return not accept and Visits.finish(self, event_id, [], true)
			if event.get("kind") == "regular":
				return preload("res://scripts/cafe_regulars.gd").resolve(self, event, accept)
			event.status = "已完成" if accept else "已拒绝"
			Tasks.count(tasks, "letter")
			manager_record("event")
			if accept: coins += int(event.get("reward", 0))
			_save_now()
			return true
	return false

const FURNITURE_PRICE := 120
const FURNITURE_MAX_LEVEL := 5

func furniture_placed_count(room: String, key: String) -> int:
	var placed := 0
	for instance: String in room_layouts.get(room, {}):
		if instance.get_slice("#", 0) == key:
			placed += 1
	return placed

func buy_furniture(key: String, quantity := 1) -> bool:
	if not furniture.has(key) or quantity <= 0 or quantity > coins / FURNITURE_PRICE:
		return false
	coins -= FURNITURE_PRICE * quantity
	furniture_counts[key] = int(furniture_counts.get(key, 0)) + quantity
	furniture[key] = maxi(1, int(furniture[key]))
	_save_now()
	return true

func furniture_upgrade_cost(key: String) -> int:
	var level := int(furniture.get(key, 0))
	return FURNITURE_PRICE + level * 160 if level > 0 and level < FURNITURE_MAX_LEVEL else 0

func upgrade_furniture(key: String) -> bool:
	var cost := furniture_upgrade_cost(key)
	if cost <= 0 or coins < cost:
		return false
	coins -= cost
	furniture[key] = int(furniture[key]) + 1
	_save_now()
	return true

func buy_food(amount: int = 5, premium: bool = false) -> bool:
	var price := PREMIUM_FOOD_PRICE if premium else FOOD_PRICE
	if amount <= 0 or amount > coins / price:
		return false
	coins -= amount * price
	if premium:
		premium_food += amount
	else:
		food_stock += amount
	_save_now()
	return true

func boost_price(kind: String) -> int:
	var base := int(BOOST_PRICES.get(kind, 0))
	if kind == "breed":
		return roundi(base * pow(1.4, house_level - 1) / 10.0) * 10
	return base

func buy_boost(kind: String, amount := 1) -> bool:
	var price := boost_price(kind)
	if price <= 0 or amount <= 0 or amount > coins / price:
		return false
	coins -= price * amount
	if kind == "breed":
		breed_boosts += amount
	else:
		treatment_boosts += amount
	_save_now()
	return true

func buy_toys(amount: int = 3) -> bool:
	if amount <= 0 or amount > coins / TOY_PRICE:
		return false
	coins -= amount * TOY_PRICE
	toy_uses += amount
	_save_now()
	return true

func buy_health_items(amount: int = 1) -> bool:
	if amount <= 0 or amount > coins / HEALTH_ITEM_PRICE:
		return false
	coins -= amount * HEALTH_ITEM_PRICE
	health_items += amount
	_save_now()
	return true

func use_health_item(cat_id: int) -> bool:
	if health_items <= 0:
		return false
	var cat := get_cat(cat_id)
	if cat.is_empty() or bool(cat.get("treatment", false)) or int(cat.get("health", 100)) >= 100:
		return false
	health_items -= 1
	cat.health = mini(100, int(cat.get("health", 100)) + 25)
	_save_now()
	return true

func _save_now() -> bool:
	record_owned_breeds()
	last_saved_at = Time.get_unix_time_from_system()
	var payload := {"version": APP_VERSION, "coins": coins, "reputation": reputation, "house_level": house_level,
		"cafe_level": cafe_level, "food_stock": food_stock, "toy_uses": toy_uses, "cats": cats,
		"collected_breeds": collected_breeds.keys(),
		"collected_coats": collected_coats.keys(), "collected_eyes": collected_eyes.keys(),
		"coat_misses": coat_misses, "next_cat_id": _next_cat_id, "last_kitten_id": last_kitten_id,
		"birth_unread": birth_unread, "pending_kitten": pending_kitten,
		"cafe_slots": cafe_slots, "breeding": breeding, "last_saved_at": last_saved_at,
		"cafe_pending": cafe_pending, "cafe_operation": cafe_operation,
		"market_refreshes": market_refreshes, "market_cats": market_cats, "events": events,
		"adoptions": adoptions, "adoption_mail": adoption_mail,
		"rescue_story": rescue_story,
		"dispatch_history": dispatch_history, "dispatches": dispatches,
		"furniture": furniture, "furniture_counts": furniture_counts, "tasks": tasks}
	payload["treatment_slots"] = treatment_slots
	payload["legacy_house_spaces"] = _legacy_house_spaces
	payload["premium_food"] = premium_food
	payload["premium_toys"] = premium_toys
	payload["health_items"] = health_items
	payload["breed_boosts"] = breed_boosts
	payload["treatment_boosts"] = treatment_boosts
	payload["needs_tick"] = needs_tick
	payload["cleaning_ticks"] = _cleaning_ticks
	payload["clinic_beds"] = clinic_beds
	payload["room_layouts"] = room_layouts
	payload["settings"] = settings
	payload["manager"] = manager
	payload["room_cleanliness"] = room_cleanliness
	payload["last_daily_reset"] = last_daily_reset
	payload["last_weekly_reset"] = last_weekly_reset
	payload["competition_date"] = competition_date
	payload["competition_uses"] = competition_uses
	payload["competition"] = competition
	payload["competition_history"] = competition_history
	payload["tap_income_date"] = tap_income_date
	payload["tap_income_count"] = tap_income_count
	payload["tap_income_last_at"] = tap_income_last_at
	payload["tap_income_intro_count"] = tap_income_intro_count
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify(payload))

func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary or data.get("version", "") != APP_VERSION:
		return false
	if not data.get("cats", []) is Array:
		return false
	coins = int(data.get("coins", coins))
	reputation = int(data.get("reputation", reputation))
	manager = Manager.restore(data.get("manager"), reputation)
	house_level = clampi(int(data.get("house_level", house_level)), 1, Progression.RELEASE_LEVEL)
	# The previous Lv.10 expansion included a ninth space, even if unoccupied.
	_legacy_house_spaces = 9 if house_level >= 10 and int(data.get("legacy_house_spaces", 9)) == 9 else 0
	cafe_level = clampi(int(data.get("cafe_level", cafe_level)), 1, Progression.RELEASE_LEVEL)
	clinic_beds = clampi(int(data.get("clinic_beds", 3)), 3, 5)
	if data.get("settings") is Dictionary:
		for key in settings:
			settings[key] = bool(data.settings.get(key, settings[key]))
	if data.get("room_layouts") is Dictionary:
		for key in room_layouts:
			if data.room_layouts.get(key) is Dictionary:
				room_layouts[key] = data.room_layouts[key]
	food_stock = int(data.get("food_stock", food_stock))
	toy_uses = int(data.get("toy_uses", toy_uses))
	premium_food = maxi(0, int(data.get("premium_food", 0)))
	premium_toys = maxi(0, int(data.get("premium_toys", 0)))
	health_items = maxi(0, int(data.get("health_items", 0)))
	breed_boosts = maxi(0, int(data.get("breed_boosts", 0)))
	treatment_boosts = maxi(0, int(data.get("treatment_boosts", 2)))
	needs_tick = clampf(float(data.get("needs_tick", 0)), 0.0, 59.999999)
	_cleaning_ticks = clampi(int(data.get("cleaning_ticks", 0)), 0, 1499)
	var old_care := clampi(int(data.get("offline_care_seconds", 0)), 0, 1799)
	last_saved_at = int(data.get("last_saved_at", last_saved_at))
	cafe_pending = maxi(0, int(data.get("cafe_pending", cafe_pending)))
	var saved_operation = data.get("cafe_operation", cafe_operation)
	if saved_operation is Dictionary:
		cafe_operation = saved_operation
	# Older cafes earned a table at every level until there were six. Preserve
	# already purchased seating without applying that schedule to new saves.
	cafe_operation.legacy_seats = clampi(int(cafe_operation.get("legacy_seats", cafe_level + 1)), 0, 6)
	var saved_cats = data.get("cats", [])
	cats.clear()
	for saved_cat in saved_cats:
		if saved_cat is Dictionary:
			saved_cat.level = CafeEconomy.level(saved_cat)
			if old_care > 0:
				# Legacy saves kept a single shared offline clock.
				saved_cat.hunger_ticks = (old_care % 600) * 2
				saved_cat.mood_ticks = (old_care % 900) * 200
			normalize_cat_tier(saved_cat)
			cats.append(saved_cat)
	collected_breeds.clear()
	if data.get("collected_breeds") is Array:
		for item in data.collected_breeds:
			var breed := canonical_breed(str(item))
			if breed in BREEDS:
				collected_breeds[breed] = true
	_next_cat_id = maxi(1, int(data.get("next_cat_id", 1)))
	collected_coats.clear()
	collected_eyes.clear()
	coat_misses.clear()
	for breed in BREEDS:
		if breed in data.get("collected_coats", []):
			collected_coats[breed] = true
		if breed in data.get("collected_eyes", []):
			collected_eyes[breed] = true
		if data.get("coat_misses", {}) is Dictionary and data.get("coat_misses", {}).has(breed):
			coat_misses[breed] = clampi(int(data.coat_misses[breed]), 0, Breeding.GUARANTEE - 1)
	last_kitten_id = int(data.get("last_kitten_id", -1))
	birth_unread = bool(data.get("birth_unread", false)) and not get_cat(last_kitten_id).is_empty()
	pending_kitten = {}
	var basket = data.get("pending_kitten")
	if basket is Dictionary and basket.has_all(["id", "name", "breed", "quality", "parents", "coat_variant"]) and get_cat(int(basket.id)).is_empty():
		normalize_cat_tier(basket)
		pending_kitten = basket
		last_kitten_id = int(basket.id)
		_next_cat_id = maxi(_next_cat_id, last_kitten_id + 1)
		birth_unread = bool(data.get("birth_unread", true))
	record_owned_breeds()
	var saved_slots = data.get("cafe_slots", [])
	cafe_slots.clear()
	if saved_slots is Array:
		for saved_slot in saved_slots:
			cafe_slots.append(int(saved_slot) if saved_slot != null else -1)
	breeding = data.get("breeding", breeding)
	if not breeding.is_empty() and not breeding.get("odds", {}).has("seconds") and not breeding.has("boost_duration"):
		# Pre-forecast jobs never recorded a duration. Snapshot the remaining
		# time once without changing their deadline or offspring rolls.
		breeding.boost_duration = maxi(0, ceili(float(breeding.finish) - Time.get_unix_time_from_system()))
	market_refreshes = int(data.get("market_refreshes", market_refreshes))
	market_cats.clear()
	var replacements: Array[Dictionary] = []
	for offer in data.get("market_cats", []):
		if not offer is Dictionary or not offer.has_all(["name", "breed", "quality", "price"]):
			continue
		# Only replace legacy listings that moved above this player's tier.
		# Don't refill sold slots, spend coins or advance the refresh counter.
		if breed_tier(offer.breed) > house_level:
			if replacements.is_empty():
				replacements = _market_batch()
			market_cats.append(replacements[market_cats.size() % replacements.size()])
			continue
		for field in ["id", "price", "quality"]:
			offer[field] = int(offer.get(field, 0))
		var preview := market_preview(offer)
		for field in ["tier", "trait", "traits", "trait_ranks", "attraction_roll"]:
			offer[field] = preview[field]
		market_cats.append(offer)
	events.clear()
	for event in data.get("events", []):
		if event is Dictionary: events.append(event)
	adoptions = data.adoptions if data.get("adoptions") is Dictionary else {}
	rescue_story = data.rescue_story if data.get("rescue_story") is Dictionary else {}
	adoption_mail.clear()
	for mail in data.get("adoption_mail", []):
		if mail is Dictionary and mail.has_all(["due", "family", "cat", "message", "glyph"]):
			adoption_mail.append(mail)
	dispatches.clear()
	last_dispatch_results.clear()
	last_dispatch_reward = ""
	dispatch_history = data.dispatch_history if data.get("dispatch_history") is Dictionary else {}
	for cat in cats:
		cat.dispatching = false
	for dispatch in data.get("dispatches", []):
		if dispatch is Dictionary:
			dispatches.append(dispatch)
			var member := get_cat(int(dispatch.get("cat_id", -1)))
			if not member.is_empty():
				member.dispatching = true
	var saved_furniture: Variant = data.get("furniture", {})
	if saved_furniture is Dictionary:
		furniture.merge(saved_furniture, true)
	var counts: Variant = data.get("furniture_counts", {})
	for key in furniture:
		var level := clampi(int(furniture[key]), 0, FURNITURE_MAX_LEVEL)
		furniture[key] = level
		var count := int(counts.get(key, 0)) if counts is Dictionary else 0
		# A positive legacy level represents exactly one owned piece.
		furniture_counts[key] = maxi(1, count) if level > 0 else 0
	tasks = data.get("tasks", tasks)
	treatment_slots.clear()
	for cat in cats:
		cat.treatment = false
		if int(cat.get("health", 100)) <= 0:
			cat.sick = true
	for treatment in data.get("treatment_slots", []):
		if treatment is Dictionary:
			var cat := get_cat(int(treatment.get("cat_id", -1)))
			if not cat.is_empty() and not bool(cat.treatment):
				cat.treatment = true
				cat.sick = true
				treatment_slots.append(treatment)
	reconcile_cafe_slots()
	room_cleanliness = int(data.get("room_cleanliness", room_cleanliness))
	competition_date = String(data.get("competition_date", Time.get_date_string_from_system()))
	competition_uses = clampi(int(data.get("competition_uses", 0)), 0, 3)
	competition = data.get("competition", {}) if data.get("competition", {}) is Dictionary else {}
	competition_history.clear()
	for item in data.get("competition_history", []):
		if item is Dictionary:
			competition_history.append(item)
	Competition.ensure_day(self)
	last_daily_reset = int(data.get("last_daily_reset", last_daily_reset))
	last_weekly_reset = int(data.get("last_weekly_reset", last_weekly_reset))
	tap_income_date = str(data.get("tap_income_date", Time.get_date_string_from_system()))
	tap_income_count = clampi(int(data.get("tap_income_count", 0)), 0, TAP_INCOME_DAILY_LIMIT)
	tap_income_last_at = float(data.get("tap_income_last_at", 0.0))
	tap_income_intro_count = clampi(int(data.get("tap_income_intro_count", 0)), 0, 3)
	_roll_tap_income_day()
	return true
