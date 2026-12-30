extends RefCounted
## Manager experience is independent of reputation, coins on hand and the
## two building levels. The store saves each action together with its credit.

const Names := preload("res://scripts/display_name.gd")

# Keep the first menu unlock moving during the opening session.  From Lv.8
# onward the gaps grow gradually (60 / 90 / 120 XP) so the Lv.9 and Lv.10
# feature unlocks feel like milestones without creating a sudden waiting wall.
const THRESHOLDS := [0, 10, 20, 40, 65, 100, 150, 210, 300, 420]
const EXTRA_STEP := 200
const COINS_PER_XP := 20
const HOUSE_XP := {"care": 15, "clean": 10, "clinic": 10, "decor": 20}
const UNLOCKS := {
	"breed": 2, "task": 3, "album": 3, "decor": 4, "event": 5,
	"dispatch": 6, "market": 7, "menu": 8, "promo": 9, "adoption": 10, "competition": 6
}

static func threshold(level: int) -> int:
	if level <= THRESHOLDS.size():
		return THRESHOLDS[maxi(1, level) - 1]
	return int(THRESHOLDS.back()) + (level - THRESHOLDS.size()) * EXTRA_STEP

static func level_for(xp: int) -> int:
	if xp >= THRESHOLDS.back():
		return THRESHOLDS.size() + (xp - int(THRESHOLDS.back())) / EXTRA_STEP
	return THRESHOLDS.bsearch(maxi(xp, 0), false)

static func required(key: String) -> int:
	return UNLOCKS.get(key, 1)

static func fresh() -> Dictionary:
	return {"name": "店长", "xp": 0, "feed": [], "play": 0, "collect": 0, "birth": 0, "shift": 0,
		"house_steps": [], "guide_seen": [], "guide": true, "legacy": false}

static func legacy(reputation := 0) -> Dictionary:
	var data := fresh()
	data.guide = false
	data.legacy = true
	# Preserve higher ranks from the former 25-reputation level display.
	data.xp = threshold(maxi(THRESHOLDS.size(), 1 + reputation / 25))
	return data

static func restore(saved: Variant, reputation: int) -> Dictionary:
	if not saved is Dictionary:
		return legacy(reputation)
	var data := fresh()
	if saved.get("name") is String:
		var display_name := Names.clean(saved.name)
		if Names.error(display_name).is_empty():
			data.name = display_name
	data.legacy = bool(saved.get("legacy", false))
	data.guide = bool(saved.get("guide", not data.legacy))
	for key in ["xp", "play", "collect", "birth", "shift"]:
		data[key] = maxi(0, int(saved.get(key, 0)))
	if data.legacy:
		data.xp = maxi(data.xp, threshold(THRESHOLDS.size()))
	if saved.get("house_steps") is Array:
		for step in saved.house_steps:
			if step is String and HOUSE_XP.has(step) and not data.house_steps.has(step):
				data.house_steps.append(step)
	if saved.get("guide_seen") is Array:
		for step in saved.guide_seen:
			if step is String and not data.guide_seen.has(step):
				data.guide_seen.append(step)
	if saved.get("feed") is Array:
		for cat_id in saved.feed:
			if data.feed.size() >= 3:
				break
			var key := str(int(cat_id))
			if int(cat_id) > 0 and not data.feed.has(key):
				data.feed.append(key)
	return data

static func guide_seen(data: Dictionary, key: String) -> bool:
	return key in data.get("guide_seen", [])

static func mark_guide(data: Dictionary, key: String) -> void:
	if key.is_empty():
		return
	if not data.has("guide_seen") or not data.guide_seen is Array:
		data.guide_seen = []
	if key not in data.guide_seen:
		data.guide_seen.append(key)

static func record(data: Dictionary, key: String, amount := 1) -> void:
	if amount <= 0:
		return
	if HOUSE_XP.has(key):
		if not data.house_steps.has(key) and level_for(data.xp) >= required(key):
			data.house_steps.append(key)
			data.xp += HOUSE_XP[key]
		return
	match key:
		"feed":
			# Feeding the same cat twice only introduces one cat to the player.
			if data.feed.size() < 3 and not data.feed.has(str(amount)):
				data.feed.append(str(amount))
				data.xp += 5
		"play":
			if data.play < 2:
				data.xp += 5
			data.play += 1
		"shift":
			if data.shift == 0:
				data.xp += 10
			data.shift += 1
		"birth":
			data.xp += 15 if data.birth < 3 else 4
			data.birth += 1
		"collect":
			# Carry incomplete groups across receipts, including offline income.
			var before := int(data.collect)
			if before == 0:
				data.xp += 10
			data.xp += (before % COINS_PER_XP + amount) / COINS_PER_XP
			data.collect += amount
		"dispatch", "event", "task":
			# Task units are 1 for dailies and 3 for weeklies.
			data.xp += 5 * amount
