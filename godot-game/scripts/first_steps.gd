extends RefCounted
## A single suggestion, derived from completed actions. Reopening the game,
## using bulk care, or doing a step early never consumes a second reward.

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
		return goal("care", "care", "去猫舍看看大家" if room == "cafe" else "查看今日照护", "检查饱腹、心情和健康")
	if "clean" not in done:
		return goal("house", "house", "检查猫舍环境", "在管理里点「清洁房间」")
	if "clinic" not in done:
		return goal("clinic", "clinic", "看看治疗室的床位", "没有病猫也可以检查")
	if "decor" not in done and GameState.unlocked("decor"):
		return goal("decor", "decor", "布置小猫的家", "试着移动猫砂盆，再保存布局")
	return {}

static func first_dispatch() -> bool:
	return GameState.unlocked("dispatch") and GameState.dispatches.is_empty() and GameState.dispatch_history.is_empty()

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
		return goal("breed", "market", "去看看新来的小猫", "打开猫篮，看看它像谁")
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
		return goal("cafe", "cafe", "让猫咖开始营业", "去管理页开店，客人才会进来")
	if host.is_empty() and not pair.is_empty():
		return goal("shift", "shift", "安排一只猫接待客人", "点空位，选一只猫咪上岗")
	if data.birth > 0 and data.shift == 0 and GameState.cafe_slots.has(-1) and not pair.is_empty():
		return goal("shift", "shift", "给猫咖找个新搭档", "点阵容空位，上岗可增加吸引力")
	var house := house_step(room)
	if not house.is_empty():
		return house
	if first_dispatch():
		if GameState.cats.any(func(cat): return GameState.dispatch_unavailable_reason(cat, 0).is_empty()):
			return goal("dispatch", "dispatch", "派猫咪去街区散步", "手选 1～3 只，在岗也能去")
		if GameState.food_stock + GameState.premium_food > 0:
			return goal("care", "bowl", "出发前先补充饱腹", "街区散步需要至少 5 点饱腹")
		if GameState.coins >= GameState.FOOD_PRICE:
			return goal("shop", "food", "出发前先补充猫粮", "买一份普通猫粮，喂饱再出发")
	if GameState.basket_ready():
		return goal("breed", "market", "安置猫篮里的小猫", "腾出猫位后可以留养")
	if data.birth > 0 and GameState.unlocked("dispatch") and not first_dispatch():
		return goal("done", "check", "猫咖和猫舍初体验完成", "点此查看店长等级和后续解锁")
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
	return goal("cats", "cats", "认识你的猫咪", "喂食、陪玩都能获得初次经验")
