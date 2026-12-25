extends Node

const SAVE_PATH := "user://cat_cafe_save.json"
const APP_VERSION := "godot-0.1.0"

var coins: int = 320
var reputation: int = 0
var house_level: int = 1
var cafe_level: int = 1
var food_stock: int = 12
var toy_uses: int = 5
var cats: Array[Dictionary] = []
var cafe_slots: Array[int] = [-1, -1, -1]
var breeding: Dictionary = {}
var last_saved_at: int = 0
var market_refreshes: int = 0
var market_cats: Array[Dictionary] = []
var events: Array[Dictionary] = []
var dispatches: Array[Dictionary] = []
var furniture: Dictionary = {"litter_box": 1, "cat_tree": 0, "bed": 0, "coffee_table": 0}
var treatment_slots: Array[Dictionary] = []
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
		_save_now()

func make_cat(cat_id: int, cat_name: String, breed: String, quality: String, tier: int, personality: String) -> Dictionary:
	return {"id": cat_id, "name": cat_name, "breed": breed, "quality": quality, "tier": tier,
		"trait": personality, "health": 100, "satiety": 70, "mood": 72, "bond": 0,
		"sick": false, "at_cafe": false, "breeding": false, "dispatching": false,
		"last_update": Time.get_unix_time_from_system()}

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

func put_at_cafe(cat_id: int, slot: int) -> bool:
	if slot < 0 or slot >= cafe_slots.size() or cafe_slots[slot] != -1:
		return false
	var cat := get_cat(cat_id)
	if cat.is_empty() or bool(cat.breeding) or bool(cat.sick) or bool(cat.dispatching) or bool(cat.at_cafe):
		return false
	cafe_slots[slot] = cat_id
	cat.at_cafe = true
	_save_now()
	return true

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
	if first.is_empty() or second.is_empty() or bool(first.at_cafe) or bool(second.at_cafe) or bool(first.sick) or bool(second.sick) or bool(first.dispatching) or bool(second.dispatching):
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
	cats.append(make_cat(new_id, "小奶猫", breed, "普通", 1, "亲人"))
	breeding.clear()
	_save_now()
	return true

func cafe_income_per_minute() -> int:
	var total := 0
	for cat_id in cafe_slots:
		if cat_id != -1:
			var cat := get_cat(cat_id)
			if not cat.is_empty():
				total += quality_income(String(cat.quality))
	return total

func collect_income(minutes: int = 1) -> int:
	var amount := cafe_income_per_minute() * maxi(1, minutes)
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
	market_cats.clear()
	var breeds := ["英短", "布偶", "金渐层", "暹罗", "缅因", "橘猫"]
	for index in 6:
		market_cats.append({"id": 100 + index, "name": ["云朵", "小麦", "星河", "焦糖", "芝士", "薄荷"][index], "breed": breeds[index], "quality": 1 + (index % 4), "tier": 1 + (index % 2), "price": 180 + index * 80, "traits": ["亲人", "好喂养"]})
	_save_now()
	return true

func buy_market_cat(index: int) -> bool:
	if index < 0 or index >= market_cats.size() or cats.size() >= 4 + house_level:
		return false
	var offer: Dictionary = market_cats[index]
	if coins < int(offer.price): return false
	coins -= int(offer.price)
	var new_id := 1
	for cat in cats: new_id = maxi(new_id, int(cat.id) + 1)
	cats.append(make_cat(new_id, String(offer.name), String(offer.breed), quality_name(int(offer.quality)), int(offer.tier), "亲人"))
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

func clean_room() -> bool:
	var cost: int = 20 + house_level * 10 + cats.size() * 4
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
	_save_now()
	return true

func treatment_capacity() -> int:
	return mini(5, 3 + maxi(0, house_level - 4))

func process_treatments() -> int:
	var completed: int = 0
	for index in range(treatment_slots.size() - 1, -1, -1):
		var slot: Dictionary = treatment_slots[index]
		if int(Time.get_unix_time_from_system()) < int(slot.get("finish", 0)): continue
		var cat: Dictionary = get_cat(int(slot.get("cat_id", -1)))
		if not cat.is_empty():
			cat.sick = false
			cat.treatment = false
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
	house_level = maxi(house_level, 4 + (treatment_capacity() - 3))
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

func upgrade_furniture(key: String) -> bool:
	var level: int = int(furniture.get(key, 0))
	var cost: int = 120 + level * 160
	if coins < cost or level >= 5: return false
	coins -= cost
	furniture[key] = level + 1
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
		"market_refreshes": market_refreshes, "market_cats": market_cats, "events": events,
		"dispatches": dispatches, "furniture": furniture, "tasks": tasks}
	payload["treatment_slots"] = treatment_slots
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
	food_stock = int(data.get("food_stock", food_stock))
	toy_uses = int(data.get("toy_uses", toy_uses))
	var saved_cats = data.get("cats", [])
	cats.clear()
	for saved_cat in saved_cats:
		if saved_cat is Dictionary: cats.append(saved_cat)
	var saved_slots = data.get("cafe_slots", [])
	cafe_slots.clear()
	for saved_slot in saved_slots: cafe_slots.append(int(saved_slot))
	breeding = data.get("breeding", breeding)
	market_refreshes = int(data.get("market_refreshes", market_refreshes))
	market_cats.clear()
	for offer in data.get("market_cats", []):
		if offer is Dictionary: market_cats.append(offer)
	events.clear()
	for event in data.get("events", []):
		if event is Dictionary: events.append(event)
	dispatches.clear()
	for dispatch in data.get("dispatches", []):
		if dispatch is Dictionary: dispatches.append(dispatch)
	furniture = data.get("furniture", furniture)
	tasks = data.get("tasks", tasks)
	treatment_slots.clear()
	for treatment in data.get("treatment_slots", []):
		if treatment is Dictionary: treatment_slots.append(treatment)
	room_cleanliness = int(data.get("room_cleanliness", room_cleanliness))
	last_daily_reset = int(data.get("last_daily_reset", last_daily_reset))
	last_weekly_reset = int(data.get("last_weekly_reset", last_weekly_reset))
