extends RefCounted
## A single suggestion, derived from completed actions. Reopening the game,
## using bulk care, or doing a step early never consumes a second reward.

const FEATURES := ["", "照护与营业", "繁育", "任务和图鉴", "家具装饰", "事件",
	"派遣", "宠物市场", "菜单管理", "宣传活动", "领养委托"]

static func goal(action: String, icon: String, title: String, note: String, id := -1) -> Dictionary:
	return {"action": action, "icon": icon, "title": title, "note": note, "id": id}

static func next(_room: String) -> Dictionary:
	var data := GameState.manager
	if not GameState.guide_active():
		return {}
	if GameState.birth_unread or GameState.basket_ready():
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
	if data.birth == 0 and GameState.breeding.is_empty():
		if pair.size() < 2:
			if GameState.cats.size() >= 3 and GameState.cafe_slots.count(-1) < GameState.cafe_slots.size() - 1:
				return goal("shift", "shift", "给繁育留两只休息的猫", "点在岗猫撤下，留一只接客")
		else:
			for id in pair.slice(0, 2):
				var cat := GameState.get_cat(id)
				if not data.feed.has(str(id)) and int(cat.satiety) < 90 and data.feed.size() < 3:
					if GameState.food_stock + GameState.premium_food == 0:
						if GameState.coins >= GameState.FOOD_PRICE:
							return goal("shop", "food", "猫粮用完了", "去商店补充一份普通猫粮")
						break
					var note := "两只猫吃饱，繁育会更快" if not data.feed.is_empty() else "团子在接客，先认识小伙伴"
					return goal("feed", "bowl", "喂%s吃一份猫粮" % str(cat.name).left(6), note, id)
	if GameState.cafe_pending > 0 and data.collect == 0:
		return goal("income", "income", "收下第一笔 %d 金币" % GameState.cafe_pending, "点这里收取，首次额外 +10 经验")
	if data.birth == 0 and GameState.breeding.is_empty() and pair.size() >= 2 and GameState.unlocked("breed"):
		var tip := goal("breed", "breed", "迎接第一只小猫", "先看双亲和标签，再确认繁育")
		tip.ids = pair.slice(0, 2)
		return tip
	if not GameState.breeding.is_empty():
		if GameState.Breeding.care_ready(GameState.breeding):
			return goal("breed", "breed", "去照顾准爸妈", "给小猫准备一个舒服的窝")
		if not host.is_empty() and data.play < 1 and host.mood < 100 and GameState.toy_uses + GameState.premium_toys > 0:
			return goal("play", "wand", "陪%s玩一会儿" % str(host.name).left(6), "等待小猫时，也能培养亲密度", int(host.id))
		if GameState.cafe_pending > 0:
			return goal("income", "income", "收取营业收入", "每收 20 金币可得 1 经验")
		return goal("breed", "moon", "小猫正在成长", "点此查看进度，离店也会继续")
	if data.birth > 0 and data.shift == 0 and GameState.cafe_slots.has(-1) and not pair.is_empty():
		return goal("shift", "shift", "给猫咖找个新搭档", "点阵容空位，上岗可增加吸引力")
	if data.birth > 0 and data.shift > 0:
		return goal("done", "check", "开店初体验完成", "点此查看店长等级和后续解锁")
	if GameState.cafe_pending > 0:
		return goal("income", "income", "收取营业收入", "每收 20 金币可得 1 经验")
	return goal("cats", "cats", "认识你的猫咪", "喂食、陪玩都能获得初次经验")
