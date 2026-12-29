extends RefCounted
## A single suggestion, derived from completed actions. Reopening the game,
## using bulk care, or doing a step early never consumes a second reward.

const Progression = preload("res://scripts/progression.gd")

const FEATURES := ["", "照护与营业", "繁育", "任务和图鉴", "家具装饰", "事件",
	"派遣", "宠物市场", "菜单管理", "宣传活动", "领养委托"]

static func goal(action: String, icon: String, title: String, note: String, id := -1) -> Dictionary:
	return {"action": action, "icon": icon, "title": title, "note": note, "id": id}

static func house_step(room: String) -> Dictionary:
	var data := GameState.manager
	if not GameState.guide_active():
		return {}
	if GameState.breeding.is_empty() and not GameState.birth_unread and data.birth == 0 and GameState.manager_level() < 5:
		return {}
	var done: Array = data.house_steps
	if "care" not in done:
		return goal("care", "care", "小葵：先认识这里的每一位家人" if room == "cafe" else "小葵：猫舍的第一天", "查看饱腹、心情和健康，照顾好它们")
	if not _seen("health_item") and GameState.cats.any(func(cat): return int(cat.get("health", 100)) < 60 and not cat.get("sick", false)):
		return _once("health_item", "health", "health", "小葵：给它一份安心的护理", "健康低于 60 时使用护理包，别让小病拖成大病")
	if "clean" not in done:
		return goal("house", "house", "小葵：把小窝收拾得暖暖的", "在管理里清洁房间，猫咪才愿意安心休息")
	if "clinic" not in done:
		return goal("clinic", "clinic", "小葵：这里是猫咪的休息站", "去治疗室看看床位，记住有需要时要及时送医")
	if "decor" not in done and GameState.unlocked("decor"):
		return goal("decor", "decor", "小葵：给它们布置一个喜欢的角落", "移动猫砂盆并保存布局，让猫舍更像一个家")
	return {}

static func _building_upgrade_step() -> Dictionary:
	if not GameState.unlocked("decor"):
		return {}
	if GameState.house_level < Progression.RELEASE_LEVEL and not _seen("upgrade_house"):
		var house_cost := GameState.house_upgrade_cost()
		if house_cost > 0 and GameState.coins >= house_cost:
			return _once("upgrade_house", "house", "plus", "升级猫舍", "提高猫舍吸引力，并为更高品阶的猫咪准备空间")
	if GameState.cafe_level < Progression.RELEASE_LEVEL and not _seen("upgrade_cafe"):
		var cafe_cost := Progression.expansion_price(Progression.CAFE_BASE_COST, GameState.cafe_level)
		if cafe_cost > 0 and GameState.coins >= cafe_cost:
			return _once("upgrade_cafe", "cafe", "plus", "升级猫咖", "提高客流和营业位，让更多猫咪展示吸引力")
	return {}

static func first_dispatch() -> bool:
	return GameState.unlocked("dispatch") and GameState.dispatches.is_empty() and GameState.dispatch_history.is_empty()

static func _seen(key: String) -> bool:
	return GameState.guide_seen(key)

static func _once(key: String, action: String, icon: String, title: String, note: String) -> Dictionary:
	if _seen(key):
		return {}
	var result := goal(action, icon, title, note)
	result.guide_key = key
	return result

# Give the player a real invitation at Lv.5 without waiting for the first
# random visitor. Called once, before the first cattery layout is saved.
static func first_invitation() -> void:
	if not GameState.guide_active() or not GameState.unlocked("event") or GameState.manager.birth > 0 or GameState.breeding.is_empty():
		return
	if GameState.events.any(func(e): return e.get("kind") == "visit"):
		return
	if GameState.cats.any(func(cat): return GameState.Visits.reason(GameState, "photo", cat).is_empty()):
		GameState.Visits.invite(GameState, "photo")

static func next(room: String) -> Dictionary:
	var data := GameState.manager
	if not GameState.guide_active():
		return {}
	if GameState.birth_unread:
		return goal("breed", "market", "小葵：猫篮里传来细细的叫声", "打开猫篮，看看新来的小猫像谁")
	var pair := []
	var host := {}
	for cat in GameState.cats:
		if cat.sick and not cat.get("treatment", false):
			return goal("clinic", "clinic", "有猫咪生病了", "去猫舍安排治疗")
		if cat.at_cafe and host.is_empty():
			host = cat
		if not cat.at_cafe and GameState.cat_unavailable_reason(cat).is_empty():
			pair.append(int(cat.id))
	if not GameState.cafe_operation.get("is_open", true):
		return goal("cafe", "cafe", "小葵：门口的风铃在等第一位客人", "去管理页开店，猫咖才会热闹起来")
	if host.is_empty() and not pair.is_empty():
		return goal("shift", "shift", "小葵：让最亲人的猫咪来迎客", "点空位，选一只猫咪上岗，听听客人的夸奖")
	if data.birth > 0 and data.shift == 0 and GameState.cafe_slots.has(-1) and not pair.is_empty():
		return goal("shift", "shift", "小葵：再找一位搭档吧", "点阵容空位上岗，让更多客人发现你的猫咪")
	var house := house_step(room)
	if not house.is_empty():
		return house
	var building_upgrade := _building_upgrade_step()
	if not building_upgrade.is_empty():
		return building_upgrade
	# Let the player see where food, toys and time-savers come from before the
	# first longer dispatch timer. This is only a guided visit and never spends
	# coins or stock.
	if data.birth > 0 and GameState.unlocked("shop") and not _seen("shop"):
		return goal("shop", "food", "小葵：补给箱里藏着好多惊喜", "去商店看看猫粮、玩具和加速道具，按需购买")
	if first_dispatch():
		if GameState.cats.any(func(cat): return GameState.dispatch_unavailable_reason(cat, 0).is_empty()):
			return goal("dispatch", "dispatch", "小葵：街角有人想见见你的猫", "手选 1～3 只出发，在岗的猫咪也能参加")
		if GameState.food_stock + GameState.premium_food > 0:
			return goal("care", "bowl", "出发前先补充饱腹", "街区散步需要至少 5 点饱腹")
		if GameState.coins >= GameState.FOOD_PRICE:
			return goal("shop", "food", "出发前先补充猫粮", "买一份普通猫粮，喂饱再出发")
	if GameState.basket_ready():
		return goal("breed", "market", "安置猫篮里的小猫", "腾出猫位后可以留养")
	# After the first litter and cattery tour, introduce one available system at
	# a time. A page is marked when it is opened, so returning to the game never
	# produces a wall of unrelated prompts.
	if data.birth > 0 and not first_dispatch():
		if not GameState.dispatch_history.is_empty():
			var dispatch_step := _once("dispatch_history", "dispatch", "bag", "查看派遣报告", "看看猫咪带回了哪些金币和道具")
			if not dispatch_step.is_empty():
				return dispatch_step
		if GameState.unlocked("task"):
			var step := _once("task", "task", "task", "看看店长任务", "领取一个已完成的任务，或先做一项每日目标")
			if not step.is_empty():
				return step
		if GameState.unlocked("album"):
			var step := _once("album", "album", "cats", "点亮第一本猫咪图鉴", "查看已拥有品种和还未发现的猫")
			if not step.is_empty():
				return step
		if not _seen("shop"):
			var shop_step := _once("shop", "shop", "shop", "逛一下商店", "看看猫粮、玩具和家具分别在哪里购买")
			if not shop_step.is_empty():
				return shop_step
		if not _seen("bag") and GameState.unlocked("decor"):
			var bag_step := _once("bag", "bag", "bag", "查看我的物品", "确认刚买的猫粮和家具都收进了库存")
			if not bag_step.is_empty():
				return bag_step
		if GameState.unlocked("event") and not GameState.Visits.pending(GameState).is_empty():
			return goal("event", "event", "处理一条客人邀请", "选择接受或婉拒，看看事件会怎样影响经营")
		if GameState.unlocked("event"):
			var step := _once("event", "event", "event", "看看事件列表", "客人的邀请会在这里等待处理")
			if not step.is_empty():
				return step
		if GameState.unlocked("market"):
			var step := _once("market", "market", "market", "打开宠物市场", "每天有一批新猫，先看看品阶、品质和标签")
			if not step.is_empty():
				return step
		if GameState.unlocked("menu"):
			var step := _once("menu", "menu", "menu", "看看猫咖菜单", "菜单会改变客人的偏好和每次消费")
			if not step.is_empty():
				return step
		if GameState.unlocked("promo"):
			var step := _once("promo", "promo", "promo", "做一次宣传活动", "短时间提高客流，记得留意活动成本")
			if not step.is_empty():
				return step
		if GameState.unlocked("adoption"):
			var step := _once("adoption", "adoption", "heart_note", "看看领养委托", "为合适的小猫寻找新家，也能获得回报")
			if not step.is_empty():
				return step
		var upcoming := ["task", "album", "event", "market", "menu", "promo", "adoption"]
		var waiting_for_unlock := upcoming.any(func(key): return not GameState.unlocked(key))
		if waiting_for_unlock:
			var manager_step := goal("manager", "manager", "继续提升店长等级", "完成任务、照护和营业来解锁下一项功能")
			manager_step.guide_key = "manager_progress"
			return manager_step
		if not _seen("report") and not GameState.cafe_operation.get("last_report", {}).is_empty():
			var report_step := goal("report", "report", "查看一份营业报告", "对比客流、互动收入和猫咪表现")
			report_step.guide_key = "report"
			return report_step
		if not _seen("cats_after"):
			var cats_step := goal("cats", "cats", "再看看你的猫咪", "查看吸引力、个性标签和升级入口")
			cats_step.guide_key = "cats_after"
			return cats_step
		var done_step := goal("done", "check", "猫咖和猫舍功能都体验过了", "点此查看店长等级，之后按自己的节奏经营")
		done_step.guide_key = "tour_done"
		return done_step
	if data.birth == 0 and GameState.breeding.is_empty():
		# Prefer resting cats, then fill in with active hosts. The player
		# reviews their shifts before committing to this pair.
		if pair.size() < 2:
			for cat in GameState.cats:
				if cat.at_cafe and GameState.cat_unavailable_reason(cat).is_empty():
					pair.append(int(cat.id))
		if pair.size() >= 2:
			for id in pair.slice(0, 2):
				var cat := GameState.get_cat(id)
				if not data.feed.has(str(id)) and int(cat.satiety) < 90 and data.feed.size() < 3:
					if GameState.food_stock + GameState.premium_food == 0:
						if GameState.coins >= GameState.FOOD_PRICE:
							return goal("shop", "food", "猫粮用完了", "去商店补充一份普通猫粮")
						break
					var note := "两只猫吃饱，繁育会更快" if not data.feed.is_empty() else "先认识一下猫咪，准备第一窝"
					return goal("feed", "bowl", "喂%s吃一份猫粮" % str(cat.name).left(6), note, id)
	if GameState.cafe_pending > 0 and data.collect == 0:
		return goal("income", "income", "收下第一笔 %d 金币" % GameState.cafe_pending, "点这里收取，首次额外 +10 经验")
	if data.birth == 0 and GameState.breeding.is_empty() and pair.size() >= 2 and GameState.unlocked("breed"):
		var tip := goal("breed", "breed", "迎接第一只小猫", "先看双亲和标签，再确认繁育")
		tip.ids = pair.slice(0, 2)
		return tip
	if not GameState.breeding.is_empty() or data.birth > 0:
		if data.feed.size() < 3 and GameState.food_stock + GameState.premium_food > 0:
			for cat in GameState.cats:
				if not data.feed.has(str(cat.id)) and cat.satiety < 100:
					return goal("feed", "bowl", "给%s添一份猫粮" % str(cat.name).left(6), "喂第三只猫也能获得经验", int(cat.id))
		if GameState.Tasks.available_reward(GameState, false) or GameState.Tasks.available_reward(GameState, true):
			return goal("task", "task", "领取已完成的任务", "收下物品和店长经验")
		var can_play: bool = data.play < 2 and GameState.toy_uses + GameState.premium_toys > 0
		if can_play and not host.is_empty() and data.play == 0 and host.mood < 100:
			return goal("play", "wand", "陪%s玩一会儿" % str(host.name).left(6), "陪玩会增加亲密度和心情", int(host.id))
		if GameState.unlocked("event") and GameState.Visits.pending(GameState).any(func(e): return e.offer == "photo"):
			return goal("event", "camera", "摄影师来访", "选一只猫拍照，或婉拒邀请")
		if can_play and not GameState.unlocked("dispatch"):
			for cat in GameState.cats:
				if cat.mood < 100 and not cat.at_cafe:
					return goal("play", "wand", "陪%s玩一会儿" % str(cat.name).left(6), "繁育中的猫也能陪玩", int(cat.id))
		if not GameState.breeding.is_empty() and GameState.Breeding.care_ready(GameState.breeding):
			return goal("breed", "breed", "去照顾准爸妈", "整理猫窝可以免费缩短时间")
	if GameState.cafe_pending > 0:
		return goal("income", "income", "收取营业收入", "每收 20 金币可得 1 经验")
	if not GameState.breeding.is_empty():
		return goal("breed", "moon", "查看小猫的出生进度", "离店也会继续繁育")
	return goal("cats", "cats", "小葵：故事要从一声呼噜开始", "认识你的猫咪，喂食和陪玩都能获得经验")
