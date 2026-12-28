extends RefCounted
## Six family slots. Keep each request and its quote until handover or
## local midnight. Only completed slots are eligible for replacement.

const Genetics = preload("res://scripts/breeding.gd")
const REFILL_MINUTES := [5, 5, 5, 30, 30, 0]

const FAMILIES := [
	["面包师小麦", "烤箱旁边多了一张小垫子。每天出炉第一盘面包时，它已经在等我了。", "cake"],
	["花店的阿晴", "阳台上新添了猫草。它天天守着花盆，等第一片小芽冒出来。", "leaf"],
	["织毛衣的奶奶", "围巾才织了两行，毛线球倒是滚到了床底。家里好久没这么热闹了。", "yarn"],
	["摄影师阿森", "今天的照片全是它的鼻尖。每次对好焦，它就凑过来亲镜头。", "camera"],
	["夜班护士小禾", "清晨下班回来，门口就有一双亮亮的眼睛等我。", "moon"],
	["书店的林叔", "它好像很喜欢我读故事。每次翻到下一页，就伸爪子帮忙。", "note"],
	["画家小雨", "我画了一张它的睡脸。刚放下笔，画上就多了个小爪印。", "pencil"],
	["咖啡师阿文", "窗边的老位子现在归它了，连老客人都记住了它的名字。", "cafe"],
	["小满一家", "孩子们轮流给它搭纸箱城堡。它最喜欢的还是装玩具的那个小盒子。", "to_house"],
]
const TALENTS := ["擅长猫咖", "擅长派遣", "擅长繁育", "好喂养", "爱撒娇", "爱干净"]
const BONUS_SCALE := [100, 120, 150, 200, 300, 450, 700, 1050, 1550, 2300]

# Each new request locks the rate as well as the fixed family bonus.
# An old request has no rate, so even a high-tier kitten keeps that quote.
static func _minute_rate(slot: int) -> int:
	return 150 if slot < 3 else (225 if slot < 5 else 300)

static func reward(order: Dictionary, cat: Dictionary) -> int:
	var base := int(order.bonus)
	if not order.has("minute_rate") or cat.get("parents", []).is_empty():
		return base
	var tier := clampi(int(cat.get("tier", 1)), 1, Genetics.MINUTES_BY_TIER.size())
	# Mixed litters take as long as their higher-tier parent. Old kittens
	# without a saved duration use the minimum time for their own breed.
	var minutes := clampi(int(cat.get("birth_minutes", Genetics.MINUTES_BY_TIER[tier - 1])),
		1, Genetics.MINUTES_BY_TIER.back())
	var weight := 0.5 + 0.5 * (tier - 1) / (Genetics.MINUTES_BY_TIER.size() - 1)
	return base + roundi((minutes - 1) * int(order.minute_rate) * weight)

static func _bonus(base: int, slot: int, level: int, difficulty: int) -> int:
	# Advanced and rare families pay a premium for an established cattery.
	# Keep repeatable, easy requests at their existing difficulty-based rate.
	var premium := 100 + 10 * (level - 1) if slot >= 3 else 100
	return roundi(base * BONUS_SCALE[difficulty - 1] * premium / 10000.0)

static func refresh(store, now := int(Time.get_unix_time_from_system())) -> bool:
	var today := Time.get_date_string_from_system()
	var board: Dictionary = store.adoptions
	if board.get("day") != today or board.get("orders", []).size() != REFILL_MINUTES.size():
		store.adoptions = generate(store, today)
		return true
	var changed := false
	if not board.has("completed"):
		# Legacy snapshots have no handover time. Keep their open orders intact
		# and start completed slots from the last known save.
		board.completed = 0
		for i in board.orders.size():
			var saved: Dictionary = board.orders[i]
			if not saved.cat.is_empty():
				board.completed += 1
				if REFILL_MINUTES[i]:
					saved.next_at = mini(now, store.last_saved_at) + 60 * REFILL_MINUTES[i]
		changed = true
	for i in board.orders.size():
		var order: Dictionary = board.orders[i]
		if order.cat.is_empty() or not REFILL_MINUTES[i] or int(order.next_at) > now:
			continue
		# A long absence opens one new request, never a backlog of rewards.
		board.orders[i] = _refill(store, board, i)
		changed = true
	return changed

static func generate(store, day: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("adopt" + day).hash()
	var homes := FAMILIES.duplicate()
	var breeds: Array = store.unlocked_breeds()
	var own := []
	for cat in store.cats:
		var breed: String = store.canonical_breed(cat.breed)
		if breed in breeds and breed not in own:
			own.append(breed)
	var level := mini(int(store.house_level), BONUS_SCALE.size())
	var local: Array = own if not own.is_empty() else breeds
	var first_breed: String = local[rng.randi_range(0, local.size() - 1)]
	breeds.erase(first_breed)
	var other_breed: String = breeds[rng.randi_range(0, breeds.size() - 1)]
	var quality := mini(2 + floori((level - 1) / 4.0), int(store.market_quality_limit()))
	var star := mini(5, 2 + floori(level / 3.0))
	var talent: String = TALENTS[rng.randi_range(0, TALENTS.size() - 1)]
	var eyes := rng.randi_range(0, 2) == 0
	var orders := [
		{"need": "在猫舍繁育的猫咪", "born": true, "bonus": 96},
		{"need": "有「亲人」标签", "tag": "亲人", "stars": 1, "bonus": 96},
		{"need": first_breed, "breed": first_breed, "bonus": 136},
		{"need": "%s及以上的%s" % [store.quality_name(quality), other_breed],
			"quality": quality, "breed": other_breed, "bonus": 194},
		{"need": "「%s」%d★及以上" % [talent, star], "tag": talent, "stars": star, "bonus": 240},
		{"need": "异瞳 · " + first_breed, "breed": first_breed, "eyes": true, "bonus": 2916} if eyes else
			{"need": "任意繁育限定色", "coat": true, "bonus": 1416}
	]
	for i in orders.size():
		var home: Array = homes.pop_at(rng.randi_range(0, homes.size() - 1))
		var order: Dictionary = orders[i]
		order.id = "%s-%d" % [day, i]
		order.family = home[0]
		order.message = home[1]
		order.glyph = home[2]
		order.bonus = _bonus(order.bonus, i, level, level)
		order.minute_rate = _minute_rate(i)
		order.cat = {}
	return {"day": day, "orders": orders, "completed": 0}

static func _refill(store, board: Dictionary, slot: int) -> Dictionary:
	var round_no := int(board.orders[slot].get("round", 0)) + 1
	var id := "%s-%d-%d" % [board.day, slot, round_no]
	var rng := RandomNumberGenerator.new()
	rng.seed = id.hash()
	var families := FAMILIES.filter(func(home):
		return not board.orders.any(func(request): return request.family == home[0]))
	var home: Array = families[rng.randi_range(0, families.size() - 1)]
	var breeds := []
	var traits := {}
	for cat in store.cats:
		var kind: String = store.canonical_breed(cat.breed)
		if store.breed_tier(kind) <= store.house_level and not breeds.has(kind):
			breeds.append(kind)
		for tag in cat.traits:
			traits[tag] = maxi(int(traits.get(tag, 0)), int(cat.trait_ranks.get(tag, 0)))
	if breeds.is_empty():
		breeds = store.unlocked_breeds()
	var level := mini(int(store.house_level), BONUS_SCALE.size())
	var scale := 1
	var order := {"id": id, "family": home[0], "message": home[1], "glyph": home[2], "round": round_no,
		"cat": {}, "born": true, "need": "在猫舍繁育的猫咪", "bonus": 96}
	# Repeatable bonuses reward breeding, not immediately reselling market cats.
	if slot in [1, 4]:
		order.stars = 1 if slot == 1 else mini(5, 2 + floori(level / 3.0))
		var options := traits.keys().filter(func(tag): return traits[tag] >= order.stars)
		if options.is_empty():
			options = traits.keys() if not traits.is_empty() else TALENTS.duplicate()
		order.tag = options[rng.randi_range(0, options.size() - 1)]
		order.need = "繁育 · %s %d★及以上" % [order.tag, order.stars]
		order.bonus = 96 if slot == 1 else 240
		scale = mini(level, int(order.stars))
	elif slot in [2, 3]:
		order.breed = breeds[rng.randi_range(0, breeds.size() - 1)]
		scale = mini(level, store.breed_tier(order.breed))
		order.need = "繁育 · " + order.breed
		order.bonus = 136
		if slot == 3:
			order.quality = mini(2 + floori((level - 1) / 4.0), int(store.market_quality_limit()))
			order.need = "繁育 · %s及以上的%s" % [store.quality_name(order.quality), order.breed]
			order.bonus = 194
	# A one-minute kitten should not yield the top-tier bonus on repeat.
	order.bonus = _bonus(order.bonus, slot, level, scale)
	order.minute_rate = _minute_rate(slot)
	return order

static func matches(store, order: Dictionary, cat: Dictionary) -> bool:
	if cat.is_empty() or order.is_empty():
		return false
	if order.get("born", false) and cat.get("parents", []).is_empty():
		return false
	if order.has("breed") and store.canonical_breed(cat.breed) != order.breed:
		return false
	if order.has("quality") and store.quality_rank(cat.quality) < int(order.quality):
		return false
	if order.has("tag") and int(cat.get("trait_ranks", {}).get(order.tag, 0)) < int(order.stars):
		return false
	if order.get("eyes", false) and not cat.get("odd_eyes", false):
		return false
	if order.get("coat", false) and cat.get("coat_variant", "") == "":
		return false
	return true

# Only quote requests this cat could actually complete. Eligibility and the
# active order are checked again by the adoption sheet before any handover.
static func best_offer(store, orders: Array, cat: Dictionary) -> Dictionary:
	var best := {}
	var best_bonus := 0
	var count := 0
	for order in orders:
		if not store.adoption_reason(order, cat).is_empty():
			continue
		count += 1
		var bonus := reward(order, cat)
		if best.is_empty() or bonus > best_bonus:
			best = order
			best_bonus = bonus
	if best.is_empty():
		return {}
	return {"count": count, "order": best.id, "family": best.family, "bonus": best_bonus,
		"total": store.CafeEconomy.sell_price(cat) + best_bonus}

# A pinned tag is inherited, but its star count is capped at quality + 1.
# Mirror Genetics.newborn's two quality rolls and never roll a kitten here.
static func _quality_chance(odds: Dictionary, required: int) -> float:
	if required <= int(odds.qualities[0]):
		return 1.0
	var boost := int(odds.get("quality_bonus", 0))
	if required <= int(odds.qualities[1]):
		return (50 + boost) / 100.0
	if odds.improve and required == int(odds.qualities[0]) + 1:
		return (10 + boost) / 100.0
	return 0.0

static func _pair(store, order: Dictionary, a: Dictionary, b: Dictionary) -> Dictionary:
	var odds := Genetics.forecast(store, a, b)
	if odds.outcomes.is_empty():
		return {}
	var focus := {}
	var required := int(order.get("quality", 1))
	if order.has("tag"):
		var stars := int(order.stars)
		for side in 2:
			if int([a, b][side].trait_ranks.get(order.tag, 0)) >= stars:
				focus = {"parent": side, "tag": order.tag}
				break
		if focus.is_empty():
			return {}
		required = maxi(required, stars - 1)
	var chance := 0.0
	for outcome in odds.outcomes:
		if order.has("breed") and order.breed != outcome.breed:
			continue
		chance += float(outcome.rate) if order.get("coat", false) else 100.0
	chance *= _quality_chance(odds, required) / odds.outcomes.size()
	if order.get("eyes", false):
		chance *= float(odds.eyes) / 100.0
	if chance <= 0:
		return {}
	return {"ids": [int(a.id), int(b.id)], "focus": focus, "chance": chance, "seconds": int(odds.seconds),
		"on_shift": int(a.at_cafe) + int(b.at_cafe)}

static func recommend(store, order: Dictionary) -> Dictionary:
	if not store.breeding.is_empty() or store.birth_unread or not store.pending_kitten.is_empty() or not order.get("cat", {}).is_empty():
		return {}
	var available: Array = store.cats.filter(func(cat): return store.cat_unavailable_reason(cat).is_empty())
	var best := {}
	for i in available.size():
		for j in range(i + 1, available.size()):
			var pair := _pair(store, order, available[i], available[j])
			if pair.is_empty():
				continue
			if best.is_empty() or pair.chance > best.chance or (pair.chance == best.chance and (
					pair.on_shift < best.on_shift or (pair.on_shift == best.on_shift and pair.seconds < best.seconds))):
				best = pair
	return best

static func keepsake(cat: Dictionary) -> Dictionary:
	# Don't retain a live cat or its ongoing activity in the family photograph.
	var result := {}
	for key in ["name", "breed", "quality", "level", "coat_variant", "odd_eyes"]:
		if cat.has(key):
			result[key] = cat[key]
	return result

static func complete(store, order: Dictionary, now := int(Time.get_unix_time_from_system())) -> void:
	var board: Dictionary = store.adoptions
	var slot: int = board.orders.find(order)
	if REFILL_MINUTES[slot]:
		order.next_at = now + 60 * REFILL_MINUTES[slot]
	var first := int(board.completed) == 0
	board.completed = int(board.completed) + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = str(order.id).hash()
	if not first and rng.randf() > 0.5:
		return
	var minutes := 10 if first else rng.randi_range(20, 40)
	store.adoption_mail.append({"due": now + minutes * 60,
		"family": order.family, "message": order.message, "cat": order.cat, "glyph": order.glyph})
