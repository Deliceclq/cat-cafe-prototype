extends RefCounted
## Six local-day requests. All conditions and payouts use the same snapshot
## until midnight, even if the player expands the cattery in the meantime.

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
		order.bonus = roundi(order.bonus * BONUS_SCALE[level - 1] / 100.0)
		order.cat = {}
	return {"day": day, "orders": orders}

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

static func keepsake(cat: Dictionary) -> Dictionary:
	# Don't retain a live cat or its ongoing activity in the family photograph.
	var result := {}
	for key in ["name", "breed", "quality", "level", "coat_variant", "odd_eyes"]:
		if cat.has(key):
			result[key] = cat[key]
	return result

static func schedule(store, order: Dictionary, first: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = str(order.id).hash()
	if not first and rng.randf() > 0.5:
		return
	var minutes := 10 if first else rng.randi_range(20, 40)
	store.adoption_mail.append({"due": int(Time.get_unix_time_from_system()) + minutes * 60,
		"family": order.family, "message": order.message, "cat": order.cat, "glyph": order.glyph})
