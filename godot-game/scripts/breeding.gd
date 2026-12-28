extends RefCounted
## A forecast is deterministic. Only a confirmed litter gets a seed and a
## snapshot of the odds, so a reload cannot change its kind or appearance.

const Bond := preload("res://scripts/bond.gd")
const CafeEconomy := preload("res://scripts/cafe_economy.gd")
const MINUTES_BY_TIER := [1, 3, 8, 15, 30, 60, 120, 180, 240, 360]
const BOOST_PERCENT := 10
const BOOST_LIMIT := 3
const GUARANTEE := 6
const COAT_PER_STAR := 1
const CARE_COAT_POINTS := 2
const CARE_EYE_POINTS := 1
const COATS := {
	"英短": ["星雾蓝", "83b7ff"], "橘猫": ["蜜桃汽水", "ff8b88"], "三花": ["春日樱", "fdabcf"],
	"布偶": ["紫藤雪", "baa4ff"], "金渐层": ["琥珀蜜", "f19c43"], "银渐层": ["薄荷霜", "65dfc2"],
	"缅因": ["赤枫", "e8614c"], "孟加拉豹猫": ["青瓷斑", "5fbdad"], "土耳其梵猫": ["晴空云", "79d7ff"],
	"暹罗": ["玫瑰摩卡", "cd8294"], "奶牛猫": ["午夜蓝", "596fdc"], "玳瑁猫": ["暮色堇", "a17bf6"],
	"临清狮子猫": ["玉兰粉", "ffb8b0"], "美短": ["靛青雨", "647fe0"], "俄罗斯蓝猫": ["极光青", "32cfdb"],
	"挪威森林猫": ["松针绿", "4aaa86"], "波斯猫": ["杏花酪", "ffb471"], "伯曼猫": ["月光石", "75a6eb"],
	"阿比西尼亚猫": ["石榴红", "e75676"], "雪鞋猫": ["冰湖蓝", "5cc6ed"], "英国长毛猫": ["香芋卷", "cb8ae3"],
	"西伯利亚猫": ["莓果雪", "e078b1"], "索马里猫": ["柚子糖", "ffce59"], "土耳其安哥拉猫": ["碧玉", "62ca97"],
	"尼伯龙猫": ["深海星", "4f96cc"], "埃及猫": ["孔雀石", "35baaf"], "褴褛猫": ["蔷薇梦", "f27fa5"],
	"沙特尔猫": ["鸢尾花", "9884ea"], "拉邦猫": ["珊瑚卷", "fb8457"], "金吉拉": ["月桂金", "eac455"]
}

static func rare_color(breed: String) -> Color:
	return Color(COATS[breed][1]) if COATS.has(breed) else Color.WHITE

static func rare_name(breed: String) -> String:
	return COATS[breed][0] if COATS.has(breed) else ""

static func appearance(cat: Dictionary) -> String:
	var parts := PackedStringArray()
	if cat.get("coat_variant", "") != "":
		parts.append(cat.coat_variant)
	if cat.get("odd_eyes", false):
		parts.append("异瞳")
	return " · ".join(parts)

static func duration_text(seconds: int) -> String:
	var parts := PackedStringArray()
	if seconds >= 3600:
		parts.append("%d 小时" % (seconds / 3600))
	if seconds / 60 % 60:
		parts.append("%d 分钟" % (seconds / 60 % 60))
	if seconds % 60:
		parts.append("%d 秒" % (seconds % 60))
	return " ".join(parts)

static func _both(first: Dictionary, second: Dictionary, key: String) -> int:
	return mini(int(first.get(key, 0)), int(second.get(key, 0)))

# Use the same time locked in at confirmation for each charge, regardless
# of earlier nest care, items or offline progress.
static func boost_seconds(job: Dictionary) -> int:
	if job.is_empty() or int(job.get("boosts_used", 0)) >= BOOST_LIMIT:
		return 0
	var duration := int(job.get("odds", {}).get("seconds", job.get("boost_duration", 0)))
	return maxi(1, roundi(duration * BOOST_PERCENT / 100.0)) if duration > 0 else 0

# Use the saved duration and live deadline, so boosts advance care milestones
# too. Missed opportunities stay available until the birth, without a timer
# running in the background or a penalty for leaving the litter alone.
static func care_status(job: Dictionary, now := Time.get_unix_time_from_system()) -> Dictionary:
	var odds: Dictionary = job.get("odds", {})
	var seconds := int(odds.get("seconds", 0))
	var left := ceili(float(job.get("finish", 0)) - now)
	if seconds <= 0 or left <= 0 or odds.get("outcomes", []).is_empty():
		return {}
	var total := 3 if seconds >= 45 * 60 else (2 if seconds >= 4 * 60 else 1)
	var done := clampi(int(job.get("care_done", 0)), 0, total)
	var milestones := [mini(60, seconds / 3), seconds / 2, seconds * 3 / 4]
	var wait := maxi(0, int(milestones[done]) - (seconds - left)) if done < total else -1
	var guaranteed: bool = odds.outcomes.all(func(outcome): return int(outcome.rate) >= 100)
	return {"done": done, "total": total, "wait": wait, "seconds": mini(left, mini(300, roundi(seconds * .05))),
		"eyes": guaranteed}

static func care_ready(job: Dictionary) -> bool:
	return care_status(job).get("wait", -1) == 0

static func tend(store, step: int, choice: String) -> bool:
	var now := Time.get_unix_time_from_system()
	var job: Dictionary = store.breeding
	var status := care_status(job, now)
	if status.is_empty() or status.wait != 0 or step != status.done:
		return false
	match choice:
		"nest":
			job.finish = maxf(now, float(job.finish) - int(status.seconds))
			job.care_saved = int(job.get("care_saved", 0)) + int(status.seconds)
		"toy":
			if store.toy_uses <= 0:
				return false
			var odds: Dictionary = job.odds
			if status.eyes:
				if int(odds.eyes) >= 100:
					return false
				odds.eyes = mini(100, int(odds.eyes) + CARE_EYE_POINTS)
			else:
				for outcome in odds.outcomes:
					outcome.rate = mini(100, int(outcome.rate) + CARE_COAT_POINTS)
				odds.coat_bonus = int(odds.get("coat_bonus", 0)) + CARE_COAT_POINTS
			store.toy_uses -= 1
		_:
			return false
	job.care_done = step + 1
	if not store.process_breeding():
		store.save_game()
	return true

static func base_minutes(store, first: Dictionary, second: Dictionary) -> int:
	var tier := maxi(store.breed_tier(first.breed), store.breed_tier(second.breed))
	return MINUTES_BY_TIER[tier - 1]

static func forecast(store, first: Dictionary, second: Dictionary) -> Dictionary:
	var kinds := []
	var skill := 0
	var eye_rate := 3
	var qualities := []
	var cap_rank := int(store.market_quality_limit())
	var bond := _both(first, second, "bond")
	var faster := (10 if _both(first, second, "satiety") >= 90 else 0) + (5 if bond >= 40 else 0)
	var minutes := base_minutes(store, first, second)
	var seconds := roundi(minutes * 60 * (100 - faster) / 100.0)
	var quality_bonus := 8 if bond >= 100 else (3 if bond >= 60 else 0)
	var coat_bonus := (3 if _both(first, second, "mood") >= 90 else 0) + (3 if bond >= 100 else 0)
	for parent in [first, second]:
		var kind: String = store.canonical_breed(parent.breed)
		if store.breed_tier(kind) <= store.house_level and not kinds.has(kind):
			kinds.append(kind)
		skill += COAT_PER_STAR * clampi(int(parent.get("trait_ranks", {}).get("擅长繁育", 0)), 0, 5)
		skill += Bond.skill(parent, Bond.BREED) + Bond.specialty(parent, Bond.BREED)
		eye_rate += 7 if parent.get("odd_eyes", false) else 0
		qualities.append(mini(cap_rank, store.quality_rank(parent.quality)))
	qualities.sort()
	var improve: bool = qualities[0] == qualities[1] and qualities[0] < cap_rank
	if not improve and qualities[0] == qualities[1]:
		quality_bonus = 0
	var same: bool = store.canonical_breed(first.breed) == store.canonical_breed(second.breed)
	var outcomes := []
	for kind in kinds:
		var rare_rate := 8 + skill + coat_bonus + (8 if same else 0)
		for parent in [first, second]:
			if parent.get("coat_variant", "") == rare_name(kind):
				rare_rate += 12
		var attempts := int(store.coat_misses.get(kind, 0))
		outcomes.append({"breed": kind, "rate": 100 if attempts >= GUARANTEE - 1 else rare_rate})
	return {"outcomes": outcomes, "eyes": eye_rate, "qualities": qualities, "improve": improve,
		"quality_bonus": quality_bonus, "coat_bonus": coat_bonus, "seconds": seconds, "base_minutes": minutes,
		"faster": faster, "favor_shared": true,
		"parent_potential": (CafeEconomy.potential(first) + CafeEconomy.potential(second)) * 0.5,
		"favor_top": [int(first.get("bond", 0)) >= 60, int(second.get("bond", 0)) >= 60],
		"parent_ranks": [first.get("trait_ranks", {}).duplicate(), second.get("trait_ranks", {}).duplicate()]}

static func _inherit(kitten: Dictionary, parents: Array, focus: Dictionary, rng: RandomNumberGenerator, odds: Dictionary) -> void:
	var inherited := []
	var ranks := {}
	var origins := []
	var order := [0, 1]
	if int(focus.get("parent", 0)) == 1 or (focus.is_empty() and rng.randi_range(0, 1) == 1):
		order.reverse()
	for side in order:
		var parent: Dictionary = parents[side]
		# Training after confirmation only applies to the next litter.
		var stars: Dictionary = odds.parent_ranks[side] if odds.has("parent_ranks") else parent.trait_ranks
		var options: Array = parent.traits.duplicate()
		for used in inherited:
			options.erase(used)
		var tag := str(focus.get("tag", ""))
		if int(focus.get("parent", -1)) != side or not options.has(tag):
			if odds.get("favor_shared", false):
				# One extra entry doubles the weight of a shared, unclaimed tag.
				for shared in parents[1 - side].traits:
					if options.has(shared):
						options.append(shared)
			if odds.has("favor_top") and odds.favor_top[side]:
				var highest := 1
				for option in options:
					highest = maxi(highest, int(stars.get(option, 1)))
				var best := options.filter(func(option): return int(stars.get(option, 1)) == highest)
				if best.size() < options.size():
					options.append_array(best)
			tag = options[rng.randi_range(0, options.size() - 1)]
		inherited.append(tag)
		ranks[tag] = int(stars.get(tag, 1))
		origins.append({"name": str(parent.name), "breed": str(parent.breed), "tag": tag})
	kitten.trait = inherited[0]
	kitten.traits = inherited
	kitten.trait_ranks = ranks
	kitten.parents = origins

static func newborn(store, id: int, parents: Array, job: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if job.has("roll"):
		rng.seed = int(job.roll)
	else:
		rng.randomize()
	var odds: Dictionary = job.odds if job.has("odds") else forecast(store, parents[0], parents[1])
	if odds.outcomes.is_empty():
		# Honor legacy litters that predate the breed tier table.
		for parent in parents:
			odds.outcomes.append({"breed": store.canonical_breed(parent.breed), "rate": 8})
	var chosen: Dictionary = odds.outcomes[rng.randi_range(0, odds.outcomes.size() - 1)]
	var breed := str(chosen.breed)
	var bonus := int(odds.get("quality_bonus", 0))
	# Jobs already saved under the old rules keep their original RNG sequence.
	var pick := int(rng.randi_range(1, 100) <= 50 + bonus) if bonus and odds.qualities[0] != odds.qualities[1] else rng.randi_range(0, 1)
	var quality := int(odds.qualities[pick])
	if odds.improve and rng.randi_range(1, 100) <= 10 + bonus:
		quality += 1
	var kitten: Dictionary = store.make_cat(id, "小奶猫", breed, store.quality_name(quality), store.breed_tier(breed), "亲人")
	_inherit(kitten, parents, job.get("focus", {}), rng, odds)
	# Follow the existing quality + 1 ceiling for stars on inherited tags.
	for tag in kitten.traits:
		kitten.trait_ranks[tag] = mini(quality + 1, kitten.trait_ranks[tag])
	store.ensure_traits(kitten)
	kitten.coat_variant = rare_name(breed) if rng.randi_range(1, 100) <= int(chosen.rate) else ""
	kitten.odd_eyes = rng.randi_range(1, 100) <= int(odds.eyes)
	# Roll last to leave breed, tags and appearance unchanged. Jobs without
	# a saved parental score keep the original make_cat roll.
	if job.has("odds") and odds.has("parent_potential"):
		var spread := float(CafeEconomy.ATTRACT_VARIANCE[kitten.tier])
		var first := rng.randf_range(1.0 - spread, 1.0 + spread)
		var second := rng.randf_range(1.0 - spread, 1.0 + spread)
		var favor_high := rng.randf() < float(odds.parent_potential)
		kitten.attraction_roll = snappedf(maxf(first, second) if favor_high else minf(first, second), 0.001)
	return kitten
