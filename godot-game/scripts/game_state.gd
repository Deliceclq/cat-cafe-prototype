extends Node

const CafeEconomy = preload("res://scripts/cafe_economy.gd")

const SAVE_PATH := "user://cat_cafe_save.json"
const APP_VERSION := "godot-0.1.0"
const CAFE_SLOT_COUNT := 3
const BREEDS := [
	"英短", "布偶", "橘猫", "三花", "暹罗", "奶牛猫", "缅因", "金渐层",
	"银渐层", "孟加拉豹猫", "玳瑁猫", "临清狮子猫", "土耳其梵猫"
]
# 品阶由品种决定，避免同一品种在市场、救助和繁育后出现不同阶级。
# 1 阶是常见家猫，2 阶是稀有花色，3 阶是体型或花纹更特殊的品种。
const BREED_TIERS := {
	"英短": 1, "蓝猫": 1, "橘猫": 1, "橘狸": 1, "三花": 1, "暹罗": 1,
	"奶牛猫": 1, "奶牛": 1, "黑白": 1, "燕尾服": 1,
	"布偶": 2, "金渐层": 2, "银渐层": 2, "玳瑁": 2, "玳瑁猫": 2,
	"临清狮子猫": 2, "临清狮子": 2,
	"缅因": 3, "缅因猫": 3, "孟加拉": 3, "孟加拉豹猫": 3, "土耳其梵猫": 3
}
const MARKET_NAMES := ["云朵", "小麦", "星河", "焦糖", "芝士", "薄荷"]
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
var house_level: int = 1
var cafe_level: int = 1
var food_stock: int = 12
var toy_uses: int = 5
var cats: Array[Dictionary] = []
var cafe_slots: Array[int] = [-1, -1, -1]
var cafe_pending: int = 0
var cafe_operation: Dictionary = {}
var breeding: Dictionary = {}
var last_saved_at: int = 0
var market_refreshes: int = 0
var market_cats: Array[Dictionary] = []
var events: Array[Dictionary] = []
var dispatches: Array[Dictionary] = []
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

func _ready() -> void:
	load_game()
	if cats.is_empty():
		cats = [
			make_cat(1, "奶糖", "英短", "普通", 1, "好喂养"),
			make_cat(2, "团子", "布偶", "良好", 2, "擅长猫咖"),
			make_cat(3, "橘宝", "橘猫", "普通", 1, "亲人")
		]
		# Only a new game starts staffed. An empty saved roster is intentional.
		put_at_cafe(2, 0)

func add_cafe_pending(amount: int) -> void:
	if amount <= 0:
		return
	cafe_pending += amount

func save_game() -> void:
	_save_now()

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

## Return the canonical tier for a breed. Unknown or legacy aliases stay at tier 1.
func breed_tier(breed: String) -> int:
	var value := int(BREED_TIERS.get(breed, 1))
	return clampi(value, 1, 3)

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
	var tier := clampi(int(cat.get("tier", breed_tier(String(cat.get("breed", ""))))), 1, 3)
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
	var tier := breed_tier(String(cat.get("breed", "")))
	var quality := String(cat.get("quality", "普通"))
	var target := clampi(3 + mini(2, tier - 1) + (1 if quality_rank(quality) >= 4 else 0), 3, 6)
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
	return clampi(3 + mini(2, breed_tier(String(cat.get("breed", ""))) - 1) + (1 if quality_rank(String(cat.get("quality", "普通"))) >= 4 else 0), 3, 6)

func _trait_roll_rank(cat: Dictionary, index: int) -> int:
	var seed := (str(cat.get("id", 0)) + str(cat.get("breed", "")) + str(index)).hash()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var rank := quality_rank(String(cat.get("quality", "普通"))) + rng.randi_range(-1, 1)
	if breed_tier(String(cat.get("breed", ""))) >= 2 and rng.randf() < 0.35:
		rank += 1
	return clampi(rank, 1, 5)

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

func feed(cat_id: int, amount: int = 20) -> bool:
	if food_stock <= 0:
		return false
	var cat := get_cat(cat_id)
	if cat.is_empty() or int(cat.satiety) >= 100:
		return false
	food_stock -= 1
	cat.satiety = mini(100, int(cat.satiety) + amount)
	cat.health = mini(100, int(cat.health) + 2)
	cat.mood = mini(100, int(cat.mood) + 3)
	cat.bond = mini(100, int(cat.bond) + 2)
	tasks.daily_feed = int(tasks.get("daily_feed", 0)) + 1
	_save_now()
	return true

func play(cat_id: int) -> bool:
	if toy_uses <= 0:
		return false
	var cat := get_cat(cat_id)
	if cat.is_empty():
		return false
	toy_uses -= 1
	cat.mood = mini(100, int(cat.mood) + 12)
	cat.bond = mini(100, int(cat.bond) + 4)
	tasks.daily_play = int(tasks.get("daily_play", 0)) + 1
	_save_now()
	return true

func cat_unavailable_reason(cat: Dictionary) -> String:
	if cat.is_empty():
		return "猫咪不存在"
	if bool(cat.get("breeding", false)):
		return "繁育中"
	if bool(cat.get("dispatching", false)):
		return "派遣中"
	if bool(cat.get("treatment", false)):
		return "治疗中"
	if bool(cat.get("sick", false)) or int(cat.get("health", 100)) <= 0:
		return "生病"
	return ""

func reconcile_cafe_slots() -> void:
	# Slots are authoritative. Derive the house flag from unique, eligible IDs.
	for cat in cats:
		cat.at_cafe = false
	while cafe_slots.size() < CAFE_SLOT_COUNT:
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

func put_at_cafe(cat_id: int, slot: int) -> bool:
	if slot < 0 or slot >= cafe_slots.size() or cafe_slots[slot] != -1:
		return false
	var cat := get_cat(cat_id)
	if not cat_unavailable_reason(cat).is_empty() or bool(cat.at_cafe) or cafe_slots.has(cat_id):
		return false
	cafe_slots[slot] = cat_id
	cat.at_cafe = true
	_save_now()
	return true

func can_treat_for_cafe(cat: Dictionary) -> bool:
	if cat.is_empty() or bool(cat.get("at_cafe", false)) or bool(cat.get("breeding", false)) or bool(cat.get("dispatching", false)):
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
	# Same treatment and free boost as the treatment room, only on player request.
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

func start_breeding(first_id: int, second_id: int) -> bool:
	if not breeding.is_empty() or first_id == second_id:
		return false
	var first := get_cat(first_id)
	var second := get_cat(second_id)
	if not cat_unavailable_reason(first).is_empty() or not cat_unavailable_reason(second).is_empty() or bool(first.at_cafe) or bool(second.at_cafe):
		return false
	first.breeding = true
	second.breeding = true
	breeding = {"first": first_id, "second": second_id, "finish": Time.get_unix_time_from_system() + 60}
	_save_now()
	return true

func process_breeding() -> bool:
	if breeding.is_empty() or Time.get_unix_time_from_system() < int(breeding.finish):
		return false
	var first := get_cat(int(breeding.first))
	var second := get_cat(int(breeding.second))
	first.breeding = false
	second.breeding = false
	var new_id := 1
	for cat in cats:
		new_id = maxi(new_id, int(cat.id) + 1)
	var breed: String = String(first.breed if randf() < 0.5 else second.breed)
	var kitten := make_cat(new_id, "小奶猫", breed, "普通", breed_tier(breed), "亲人")
	var inherited: Array = []
	for parent in [first, second]:
		var parent_tags = parent.get("traits", [parent.get("trait", "亲人")])
		if parent_tags is Array and not parent_tags.is_empty():
			var pick := String(parent_tags[(new_id + inherited.size()) % parent_tags.size()])
			if not inherited.has(pick):
				inherited.append(pick)
	kitten.traits = inherited
	normalize_cat_tier(kitten)
	cats.append(kitten)
	breeding.clear()
	_save_now()
	return true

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
	var cat := get_cat(cat_id)
	if cat.is_empty() or not cat_unavailable_reason(cat).is_empty():
		return 0
	var price := CafeEconomy.sell_price(cat)
	for slot in cafe_slots.size():
		if cafe_slots[slot] == cat_id:
			cafe_slots[slot] = -1
	cat.at_cafe = false
	for index in range(cats.size() - 1, -1, -1):
		if int(cats[index].id) == cat_id:
			cats.remove_at(index)
			break
	coins += price
	_save_now()
	return price

func collect_income(_minutes: int = 1) -> int:
	var amount := maxi(0, cafe_pending)
	cafe_pending = 0
	if amount <= 0:
		return 0
	coins += amount
	tasks.weekly_collect = int(tasks.get("weekly_collect", 0)) + amount
	_save_now()
	return amount

func assign_first_available_to_cafe() -> bool:
	for index in cats.size():
		if put_at_cafe(int(cats[index].id), cafe_slots.find(-1)):
			return true
	return false

func refresh_market(free_refresh: bool = false) -> bool:
	if not free_refresh and market_refreshes >= 10:
		return false
	if not free_refresh:
		var cost := 100 + market_refreshes * 100
		if coins < cost: return false
		coins -= cost
		market_refreshes += 1
	# Deal six at a time from one shuffled deck per day. Buying a cat or
	# reopening the game cannot bring it back in the next batch.
	# Only offer breeds unlocked by the cattery level.  A breed's tier remains
	# canonical even when it becomes available at a later house level.
	# House level 1 can show common tier 1 breeds. Tier 2 unlocks at level 2,
	# while the rarest tier 3 requires the previously promised level 3 cattery.
	var unlocked_tier := clampi(house_level, 1, 3)
	var breeds: Array = BREEDS.filter(func(item: String) -> bool: return breed_tier(item) <= unlocked_tier)
	if breeds.is_empty():
		breeds = [BREEDS[0]]
	var rng := RandomNumberGenerator.new()
	rng.seed = Time.get_date_string_from_system().hash()
	for i in range(breeds.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: String = breeds[i]
		breeds[i] = breeds[j]
		breeds[j] = swap
	var offset := market_refreshes * MARKET_NAMES.size()
	market_cats.clear()
	for index in MARKET_NAMES.size():
		var selected_breed: String = breeds[(offset + index) % breeds.size()]
		var sample := make_cat(100 + index, MARKET_NAMES[index], selected_breed, quality_name(1 + index % 4), breed_tier(selected_breed), "亲人")
		market_cats.append({
			"id": 100 + index, "name": MARKET_NAMES[index], "breed": selected_breed,
			"quality": 1 + index % 4, "tier": breed_tier(selected_breed),
			"price": 180 + index * 80, "trait": sample.trait, "traits": sample.traits,
			"trait_ranks": sample.trait_ranks, "attraction_roll": sample.attraction_roll
		})
	_save_now()
	return true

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
	if index < 0 or index >= market_cats.size() or cats.size() >= 4 + house_level:
		return false
	var offer: Dictionary = market_cats[index]
	if coins < int(offer.price): return false
	var new_id := 1
	for cat in cats: new_id = maxi(new_id, int(cat.id) + 1)
	var purchased := market_preview(offer, new_id)
	if purchased.is_empty():
		return false
	coins -= int(offer.price)
	cats.append(purchased)
	market_cats.remove_at(index)
	_save_now()
	return true

func quality_name(value: int) -> String:
	return ["普通", "良好", "稀有", "臻品", "传说"][clampi(value - 1, 0, 4)]

func start_dispatch(cat_id: int, line: int) -> bool:
	var cat := get_cat(cat_id)
	if cat.is_empty() or bool(cat.at_cafe) or bool(cat.breeding) or bool(cat.sick) or bool(cat.dispatching): return false
	cat.dispatching = true
	dispatches.append({"cat_id": cat_id, "line": line, "finish": Time.get_unix_time_from_system() + 60, "reward": 80 + line * 30})
	_save_now()
	return true

func process_dispatches() -> int:
	var reward := 0
	for index in range(dispatches.size() - 1, -1, -1):
		var job: Dictionary = dispatches[index]
		if Time.get_unix_time_from_system() >= int(job.finish):
			var cat := get_cat(int(job.cat_id))
			if not cat.is_empty(): cat.dispatching = false
			reward += int(job.reward)
			dispatches.remove_at(index)
	if reward > 0:
		coins += reward
		_save_now()
	return reward

func cleaning_cost() -> int:
	return 20 + house_level * 10 + cats.size() * 4

func clean_room() -> bool:
	var cost := cleaning_cost()
	if coins < cost: return false
	coins -= cost
	room_cleanliness = 100
	room_clean_cost = cost
	_save_now()
	return true

func tick_cat_needs(seconds: int = 60) -> void:
	var decay: int = maxi(1, seconds / 300)
	room_cleanliness = maxi(0, room_cleanliness - maxi(1, seconds / 900))
	for cat in cats:
		if not bool(cat.at_cafe):
			cat.satiety = maxi(0, int(cat.satiety) - decay)
			cat.mood = maxi(0, int(cat.mood) - maxi(1, seconds / 600))
		if int(cat.satiety) < 15 or room_cleanliness < 20:
			cat.health = maxi(0, int(cat.health) - 1)
			if int(cat.health) < 50: cat.sick = true
		if bool(cat.sick):
			cat.sick_since = int(cat.get("sick_since", Time.get_unix_time_from_system()))
	reconcile_cafe_slots()
	_save_now()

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
	for slot in treatment_slots:
		if int(slot.get("cat_id", -1)) == cat_id:
			slot.finish = maxi(int(Time.get_unix_time_from_system()), int(slot.finish) - minutes * 60)
			_save_now()
			return true
	return false

func add_event(title: String, description: String, reward: int = 50) -> void:
	events.push_front({"id": Time.get_unix_time_from_system(), "title": title, "description": description, "reward": reward, "status": "待处理"})
	if events.size() > 20: events.resize(20)
	_save_now()

func resolve_event(event_id: int, accept: bool = true) -> bool:
	for event in events:
		if int(event.get("id", -1)) == event_id and String(event.get("status", "")) == "待处理":
			event.status = "已完成" if accept else "已拒绝"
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
	var cost: int = amount * (30 if not premium else 80)
	if coins < cost: return false
	coins -= cost
	food_stock += amount
	_save_now()
	return true

func buy_toys(amount: int = 3) -> bool:
	var cost: int = amount * 60
	if coins < cost: return false
	coins -= cost
	toy_uses += amount
	_save_now()
	return true

func _save_now() -> void:
	last_saved_at = Time.get_unix_time_from_system()
	var payload := {"version": APP_VERSION, "coins": coins, "reputation": reputation, "house_level": house_level,
		"cafe_level": cafe_level, "food_stock": food_stock, "toy_uses": toy_uses, "cats": cats,
		"cafe_slots": cafe_slots, "breeding": breeding, "last_saved_at": last_saved_at,
		"cafe_pending": cafe_pending, "cafe_operation": cafe_operation,
		"market_refreshes": market_refreshes, "market_cats": market_cats, "events": events,
		"dispatches": dispatches, "furniture": furniture, "furniture_counts": furniture_counts, "tasks": tasks}
	payload["treatment_slots"] = treatment_slots
	payload["clinic_beds"] = clinic_beds
	payload["room_layouts"] = room_layouts
	payload["settings"] = settings
	payload["room_cleanliness"] = room_cleanliness
	payload["last_daily_reset"] = last_daily_reset
	payload["last_weekly_reset"] = last_weekly_reset
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(payload))

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary or data.get("version", "") != APP_VERSION:
		return
	if not data.get("cats", []) is Array:
		return
	coins = int(data.get("coins", coins))
	reputation = int(data.get("reputation", reputation))
	house_level = int(data.get("house_level", house_level))
	cafe_level = int(data.get("cafe_level", cafe_level))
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
	last_saved_at = int(data.get("last_saved_at", last_saved_at))
	cafe_pending = maxi(0, int(data.get("cafe_pending", cafe_pending)))
	var saved_operation = data.get("cafe_operation", cafe_operation)
	if saved_operation is Dictionary:
		cafe_operation = saved_operation
	var saved_cats = data.get("cats", [])
	cats.clear()
	for saved_cat in saved_cats:
		if saved_cat is Dictionary:
			saved_cat.level = CafeEconomy.level(saved_cat)
			normalize_cat_tier(saved_cat)
			cats.append(saved_cat)
	var saved_slots = data.get("cafe_slots", [])
	cafe_slots.clear()
	if saved_slots is Array:
		for saved_slot in saved_slots:
			cafe_slots.append(int(saved_slot) if saved_slot != null else -1)
	breeding = data.get("breeding", breeding)
	market_refreshes = int(data.get("market_refreshes", market_refreshes))
	market_cats.clear()
	for offer in data.get("market_cats", []):
		if not offer is Dictionary or not offer.has_all(["name", "breed", "quality", "price"]):
			continue
		var preview := market_preview(offer)
		for field in ["tier", "trait", "traits", "trait_ranks", "attraction_roll"]:
			offer[field] = preview[field]
		market_cats.append(offer)
	events.clear()
	for event in data.get("events", []):
		if event is Dictionary: events.append(event)
	dispatches.clear()
	for dispatch in data.get("dispatches", []):
		if dispatch is Dictionary: dispatches.append(dispatch)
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
	last_daily_reset = int(data.get("last_daily_reset", last_daily_reset))
	last_weekly_reset = int(data.get("last_weekly_reset", last_weekly_reset))
