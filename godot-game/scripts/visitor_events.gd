extends RefCounted
## Visitor requests run on the cafe's active business clock. No separate
## wall clock, pending reward or offline timer to replay when a save loads.
const Tasks = preload("res://scripts/tasks.gd")
const Progression = preload("res://scripts/progression.gd")
const LIMIT := 3
const MATCH_BONUS := {"photo": 40, "birthday": 30, "fan": 40}
const OFFERS := {
	"photo": ["摄影师来访", "camera", "选一只猫拍封面照。限定色或异瞳可多得 %d 金币。", 65],
	"birthday": ["小朋友的生日会", "cake", "选两只健康的猫参加生日会。每带一只「亲人」的猫多得 %d 金币。", 90],
	"dessert": ["甜点探店", "menu", "博主想尝一尝招牌小蛋糕。切换后，新客人也会使用甜点菜单。", 75],
	"play": ["来抱抱我吧", "love", "选一只猫陪玩，消耗普通玩具 1 次，心情 +12，亲密度 +8。满足陪玩心愿另有加成。", 0],
	"table": ["桌脚有点晃", "decor", "请师傅加固咖啡桌，或自己动手。暂时搁置也不影响营业。", 0],
	"show": ["展会邀请", "star", "选一只猫参加 5 分钟展会。消耗饱腹 9，不影响原有排班，回程领取派遣收入和出场费。", 95],
	"market": ["旅行商人的背包", "bag", "两份特价补给任选一份，只能买一次。", 0],
	"fan": ["窗边的老朋友", "heart_note", "选一只在岗猫陪客人合影，亲密度 +4。和常客相识的猫多得 %d 金币。", 60]
}

static func invite(store, key: String) -> void:
	# Lock the fee and each match bonus together when the invitation arrives.
	var step := clampi(int(store.cafe_level), 1, Progression.RELEASE_LEVEL) - 1
	var percent := 100 + 25 * step + 10 * step * step
	var row: Array = OFFERS[key]
	var details := {"kind": "visit", "offer": key}
	var description: String = row[2]
	if MATCH_BONUS.has(key):
		details.match_bonus = roundi(MATCH_BONUS[key] * percent / 100.0)
		description = description % details.match_bonus
	store.queue_event(row[0], description, roundi(row[3] * percent / 100.0), details)

static func pending(store) -> Array:
	return store.events.filter(func(e): return e.get("kind") == "visit" and e.get("status") == "待处理")

static func _next(store, blocked: Array) -> String:
	var choices := []
	var available: Array = store.cats.filter(func(c): return store.cat_unavailable_reason(c).is_empty())
	for key in OFFERS:
		if key in blocked:
			continue
		if (key == "show" and not store.unlocked("dispatch")) or (key == "dessert" and not store.unlocked("menu")):
			continue
		match key:
			"show":
				if not store.cats.any(func(c): return reason(store, "show", c).is_empty()):
					continue
			"birthday":
				if available.size() < 2:
					continue
			"table":
				if int(store.furniture.get("coffee_table", 0)) < 1:
					continue
			"fan", "dessert":
				if not available.any(func(c): return c.at_cafe):
					continue
			"photo", "play":
				if available.is_empty():
					continue
		choices.append(key)
	if choices.size() > 1:
		choices.erase(store.cafe_operation.get("last_visit", ""))
	return "" if choices.is_empty() else choices.pick_random()

static func initialize(op: Dictionary) -> void:
	if not op.has("next_visit"):
		op.next_visit = float(op.get("open_seconds", 0)) + randi_range(180, 360)

static func advance(store) -> int:
	var op: Dictionary = store.cafe_operation
	var elapsed := float(op.get("open_seconds", 0))
	if not op.has("next_visit"):
		initialize(op)
		store.save_game()
		return 0
	var due := float(op.next_visit)
	if elapsed < due:
		return 0
	var blocked: Array = pending(store).map(func(e): return e.offer)
	var count := 0
	while due <= elapsed and blocked.size() < LIMIT:
		var key := _next(store, blocked)
		if key.is_empty():
			break
		invite(store, key)
		op.last_visit = key
		blocked.append(key)
		count += 1
		due += randi_range(180, 360)
	# No unlimited backlog if the inbox is full for a long time.
	op.next_visit = due if due > elapsed else elapsed + randi_range(180, 360)
	store.save_game()
	return count

static func reason(store, key: String, cat: Dictionary) -> String:
	if cat.is_empty():
		return "猫咪不在家"
	if key == "show":
		if store.dispatches.any(func(job): return int(job.line) == 2):
			return "展会已有队伍"
		return store.dispatch_unavailable_reason(cat, 2)
	var blocked: String = store.cat_unavailable_reason(cat)
	if not blocked.is_empty():
		return blocked
	if key == "fan" and not cat.at_cafe:
		return "需要在猫咖上岗"
	if key == "play" and int(cat.mood) >= 100:
		return "心情已满"
	if key == "play" and store.toy_uses < 1:
		return "普通玩具不足"
	return ""

static func extra(event: Dictionary, cat: Dictionary) -> int:
	var key: String = event.offer
	# Older invitations quote the original fixed fee in their description.
	var bonus := int(event.get("match_bonus", MATCH_BONUS.get(key, 0)))
	match key:
		"photo": return bonus if cat.get("odd_eyes", false) or not cat.get("coat_variant", "").is_empty() else 0
		"birthday": return bonus if "亲人" in cat.get("traits", []) else 0
		"fan": return bonus if int(cat.get("regular", {}).get("stage", 0)) > 0 else 0
	return 0

static func needed(key: String) -> int:
	if key == "birthday":
		return 2
	return 1 if key in ["photo", "show", "play", "fan"] else 0

static func quote(store, event: Dictionary, ids: Array) -> int:
	var amount := int(event.reward)
	for id in ids:
		amount += extra(event, store.get_cat(int(id)))
	return amount

# Resolve against current state. The event, spend and reward share one save.
static func finish(store, id: int, ids: Array, decline := false, option := 0) -> bool:
	for event in pending(store):
		if int(event.id) != id:
			continue
		var key: String = event.offer
		if decline:
			event.status = "已拒绝"
		else:
			if not OFFERS.has(key) or ids.size() != needed(key) or option not in [0, 1] or (option and key not in ["market", "table"]):
				return false
			var cats := []
			for member in ids:
				var cat: Dictionary = store.get_cat(int(member))
				if not reason(store, key, cat).is_empty() or cat in cats:
					return false
				cats.append(cat)
			var amount := quote(store, event, ids)
			match key:
				"show":
					if not store._prepare_dispatch(ids, 2, 5):
						return false
					store.dispatches.back().reward += amount
					amount = 0
				"play":
					if not store._play_once(cats[0], false):
						return false
					cats[0].bond = mini(100, int(cats[0].bond) + 4)
				"fan":
					cats[0].bond = mini(100, int(cats[0].bond) + 4)
				"dessert":
					if not store.cafe_operation.get("is_open", false) or not store.cats.any(func(c):
						return c.at_cafe and store.cat_unavailable_reason(c).is_empty()):
						return false
					store.cafe_operation.menu = "dessert"
				"market":
					amount = -45 if option == 0 else -90
					if store.coins < -amount:
						return false
					if option == 0:
						store.food_stock += 3
					else:
						store.toy_uses += 3
				"table":
					if int(store.furniture.get("coffee_table", 0)) < 1:
						return false
					if option == 0:
						if store.coins < 30:
							return false
						amount = -30
						store.reputation += 2
					else:
						store.reputation += 1
			store.coins += amount
			event.status = "已完成"
		Tasks.count(store.tasks, "letter")
		store.manager_record("event")
		store.save_game()
		return true
	return false
