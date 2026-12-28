extends RefCounted
## A cat meets a regular through paid interactions, never by opening the inbox.
## Away progress stops at the next response. Only finished stories can repeat.

const Progression = preload("res://scripts/progression.gd")
const Dispatch = preload("res://scripts/dispatch.gd")
const PHOTO_BASE := 35
const OUTING_BASE := 60
const NAMES := ["小夏", "阿梨", "小满", "青禾", "阿南", "林夕", "米粒", "小秋", "冬青", "小葵", "小茶", "七月"]
const WAIT := [150, 180, 210, 210, 240, 240]
const TITLES := ["第一次见面", "窗边合影", "指名回访", "街角的邀请", "给你的礼物", "第一张明信片"]
const OPTIONS := [
	["欢迎再来  ·  亲密 +4", "婉拒这次邀请"],
	["拍张合影  ·  %d 金币", "安静陪伴  ·  亲密 +5"],
	["留下爪印  ·  声望 +2", "一起玩耍  ·  亲密 +5"],
	["出门街拍", "留店合影  ·  亲密 +6"],
	["收下毛线球  ·  玩具 +2", "收下小鱼干  ·  猫粮 +3"],
	["珍藏明信片  ·  声望 +3"]
]
const STREET := 0
const FINISHED := 6

static func _name(store: Node, cat: Dictionary) -> String:
	var taken := []
	for other in store.cats:
		taken.append(other.get("regular", {}).get("name", ""))
	for index in NAMES.size():
		var guest: String = NAMES[(int(cat.id) + index) % NAMES.size()]
		if guest not in taken:
			return guest
	return NAMES[int(cat.id) % NAMES.size()]

static func profile(cat: Dictionary) -> String:
	var record: Dictionary = cat.get("regular", {})
	if int(record.get("stage", 0)) < 1:
		return ""
	return "常客 %s  ·  %s" % [record.name, record.get("memory", "初次相识")]

static func on_sale(store: Node, cat: Dictionary) -> void:
	for item in store.events:
		if item.get("kind") == "regular" and item.status == "待处理" and int(item.cat_id) == int(cat.id):
			item.status = "已离店"

static func _first_impression(cat: Dictionary) -> String:
	if cat.get("odd_eyes", false):
		return "它两只眼睛的颜色竟然不一样！"
	if not cat.get("coat_variant", "").is_empty():
		return "头一次见到%s色的猫，真漂亮。" % cat.coat_variant
	match cat.trait:
		"擅长猫咖", "聪明":
			return "我一坐下，它就把小爪子搭在了我的菜单上。"
		"活泼", "擅长派遣":
			return "它追着我的鞋带，一路跟到了门口！"
		"贪吃", "好喂养":
			return "刚打开猫零食，它的耳朵就竖起来了。"
		"亲人", "爱撒娇":
			return "它把下巴搁在我手上睡着了。"
	return "它悄悄坐在了我的脚边。"

static func _letter(cat: Dictionary) -> String:
	var record: Dictionary = cat.regular
	match int(record.stage):
		0:
			return "“刚才那只%s叫%s吗？%s下次还能来看它吗？”" % [cat.breed, cat.name, _first_impression(cat)]
		1:
			return "“窗边的光真好。%s正眯着眼晒太阳，能帮我们拍一张吗？”" % cat.name
		2:
			return "“%s今天一听到我的声音就跑来了！我带了本小册子，想请它签个名。”" % cat.name
		3:
			return "“街角的花开了。带%s走一圈拍几张照片，还是留在店里一起拍？”" % cat.name
		4:
			return "“上次%s的照片洗好了。谢谢%s做我的小模特，挑一份礼物吧。”" % ["街角" if record.outing else "店里", cat.name]
		_:
			return "“把我们%s的那天印成了明信片。%s，记得给我留个靠窗的座位呀！”" % ["去看花" if record.outing else "在店里合影", cat.name]

## Offer the next arrival to the longest-waiting pair. The customer must
## physically meet this cat and pay before we count the visit or tip.
static func request(cats: Array, online: float, clock: float, live: bool) -> Dictionary:
	var choice := {}
	var longest := -1.0
	for cat in cats:
		var record: Dictionary = cat.get("regular", {})
		var stage := int(record.get("stage", 0))
		if stage < 1 or record.pending or (stage < FINISHED and not live):
			continue
		var elapsed := (clock if stage == FINISHED else online) - float(record.due)
		if elapsed >= 0 and elapsed > longest:
			choice = cat
			longest = elapsed
	return choice

static func _send(store: Node, cat: Dictionary, online: float) -> void:
	var record: Dictionary = cat.regular
	var step := int(record.stage)
	record.pending = true
	store.cafe_operation.next_letter = online + 90
	var reward := 0
	if step in [1, 3]:
		var base := PHOTO_BASE if step == 1 else OUTING_BASE
		reward = roundi(base * Progression.visit_percent(store.cafe_level, store.manager_level()) / 100.0)
	store.queue_event("%s  ·  %s" % [cat.name, TITLES[step]], _letter(cat), reward,
		{"kind": "regular", "cat_id": int(cat.id), "guest": record.name, "step": step})

static func photo_reward(item: Dictionary) -> int:
	# Earlier letters stored zero even though the photo option promised 35.
	var reward := int(item.get("reward", 0))
	return reward if reward > 0 else PHOTO_BASE

## Called once per paid visit. This never credits the wallet directly.
static func paid(store: Node, cat: Dictionary, guest: Dictionary, clock: float, live: bool, away := false) -> int:
	var online := float(store.cafe_operation.get("open_seconds", 0))
	if not cat.has("regular"):
		if not live:
			return 0
		cat.regular = {"stage": 0, "pending": false, "met": 0, "visits": 0, "tips": 0,
			"due": online + WAIT[0], "name": _name(store, cat)}
	var record: Dictionary = cat.regular
	var step := int(record.stage)
	if record.pending or (step < FINISHED and not live):
		return 0
	var ready := online >= float(store.cafe_operation.get("next_letter", 0))
	if step == 0:
		record.met = int(record.met) + 1
		if ready and record.met >= 3 and online >= float(record.due):
			# Give one working cat the spotlight. A multi-cat shift shouldn't
			# receive three versions of the same invitation in a row.
			if not away:
				for other in store.cats:
					var story: Dictionary = other.get("regular", {})
					if other.at_cafe and (story.get("pending", false) or int(story.get("stage", 0)) in [1, 2, 3, 4]):
						return 0
			record.type = guest.type
			_send(store, cat, online)
		return 0
	if guest.get("regular_name") != record.name or int(guest.get("requested_cat", -1)) != int(cat.id):
		return 0
	var bonus := 4 + 2 * step
	record.visits = int(record.visits) + 1
	record.tips = int(record.tips) + bonus
	if step == FINISHED:
		record.due = clock + 300
	elif ready:
		_send(store, cat, online)
	else:
		record.due = store.cafe_operation.next_letter
	return bonus

static func outing_blocked(store: Node, cat: Dictionary) -> String:
	if not store.unlocked("dispatch"):
		return "店长 6 级解锁派遣"
	if store.dispatches.any(func(job): return int(job.line) == STREET):
		return "街区散步已有队伍"
	return store.dispatch_unavailable_reason(cat, STREET)

static func outing_quote(store: Node, cat: Dictionary, item: Dictionary) -> String:
	var job: Dictionary = store.dispatch_quote(cat, STREET)
	job.reward += int(item.get("reward", 0))
	return Dispatch.reward_text([job])

static func resolve(store: Node, item: Dictionary, first: bool) -> bool:
	var cat: Dictionary = store.get_cat(int(item.cat_id))
	var record: Dictionary = cat.get("regular", {})
	var step := int(item.step)
	if not record.get("pending", false) or record.name != item.guest or int(record.stage) != step:
		return false
	if step == 3 and first:
		if not outing_blocked(store, cat).is_empty():
			return false
		# Save the letter and the outgoing job together. The fee is locked
		# when the letter arrives, the ordinary walk is priced at departure.
		if not store._prepare_dispatch([int(cat.id)], STREET, Dispatch.DEFAULT_MINUTES):
			return false
		store.dispatches.back().reward += int(item.get("reward", 0))
	var bond := 0
	match step:
		0:
			bond = 4 if first else 0
		1:
			if first:
				store.coins += photo_reward(item)
			else:
				bond = 5
			record.memory = "窗边合影" if first else "安静的午后"
		2:
			if first:
				store.reputation += 2
			else:
				bond = 5
		3:
			record.outing = first
			bond = 0 if first else 6
		4:
			if first:
				store.toy_uses += 2
			else:
				store.food_stock += 3
		5:
			store.reputation += 3
			record.memory = "花街明信片" if record.outing else "猫咖明信片"
	cat.bond = mini(100, int(cat.get("bond", 0)) + bond)
	record.pending = false
	preload("res://scripts/tasks.gd").count(store.tasks, "letter")
	store.manager_record("event")
	if step == 0 and not first:
		# Declining one invitation should never lock a cat out of future stories.
		record.name = _name(store, cat)
		record.due = float(store.cafe_operation.open_seconds) + 900
		item.status = "已拒绝"
		store.save_game()
		return true
	record.stage = step + 1
	item.status = "已完成"
	if record.stage == FINISHED:
		record.due = float(store.cafe_operation.last_settled_at) + 300
	elif record.stage > 0:
		record.due = float(store.cafe_operation.open_seconds) + WAIT[record.stage]
	store.save_game()
	return true
