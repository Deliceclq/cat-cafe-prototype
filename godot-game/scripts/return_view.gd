extends RefCounted
## Offline cafe income is pending until collected. Dispatch crews, on the
## other hand, already credited the wallet and supplies when they returned.

const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const Dispatch = preload("res://scripts/dispatch.gd")
const Adoption = preload("res://scripts/adoption.gd")
const Genetics = preload("res://scripts/breeding.gd")
const GREEN := "266552"
var _ui
var _collect_button: Button
var _goals: Array[Button] = []
var _suggestions: Array = []
var _refills := 0
var _heading: Label
var _collected := 0

func _row(height: int, fill: String) -> Control:
	var row := Control.new()
	row.custom_minimum_size = Vector2(578, height)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.feature_actions.add_child(row)
	_ui.top_hud.plate(row, Rect2(0, 0, 578, height), fill, 32)
	return row

func open(main, report: Dictionary) -> void:
	_ui = main
	_collected = 0
	var mins := int(report.away_seconds) / 60
	var duration := "%d 小时 %d 分钟" % [mins / 60, mins % 60] if mins >= 60 else "%d 分钟" % mins
	var title := "离开了 " + duration + ("    ·    收益按 12 小时结算" if report.capped else "")
	main.panel_start("return", "欢迎回来", title)
	var hud = main.top_hud
	var reduced := bool(report.get("reduced_traffic", false))
	var summary := _row(197 if reduced else 165, "ffedbb")
	hud.text(summary, "离线营业收入", Rect2(24, 10, 530, 38), 22, "885125")
	hud.image(summary, Flat.icon("coin"), Rect2(68, 44, 75, 75))
	hud.text(summary, "+%d" % report.income, Rect2(146, 39, 323, 80), 52, "93411f")
	hud.text(summary, "接待 %d 人    ·    互动 %d    ·    小费 %d" % [
		report.served, report.fees, report.tips], Rect2(10, 112, 558, 40), 22, "764522")
	if reduced:
		hud.text(summary, "离线前 30 分钟客流正常，随后逐渐放缓", Rect2(10, 149, 558, 36), 20, "885125")
	var star: Dictionary = report.get("star", {})
	if not star.is_empty():
		var row := _row(125, "def1e8")
		var cat := GameState.get_cat(int(star.id))
		hud.image(row, Roster.portrait_for(cat if not cat.is_empty() else star), Rect2(12, 6, 114, 113))
		var name_label: Label = hud.text(row, "营业之星   ·   " + star.name, Rect2(136, 12, 418, 47), 27, GREEN)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if not cat.is_empty():
			name_label.size.x = 368
			hud.text(row, "›", Rect2(505, 10, 50, 49), 34, GREEN)
			var link: Button = hud.button(row, "WelcomeStar", Rect2(0, 0, 578, 125), main.open_cat_profile.bind(int(star.id)))
			link.mouse_filter = Control.MOUSE_FILTER_PASS
		hud.text(row, "互动 %d 次   ·   评价 %.1f   ·   %d 金币" % [
			star.visits, float(star.rating) / maxi(1, int(star.visits)), star.fees],
			Rect2(136, 62, 435, 45), 21, GREEN).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_collect_button = main.add_feature_button("", _collect, false, "income", Flat.YELLOW)
	_collect_button.name = "WelcomeCollect"
	_refills = int(report.get("refills", 0))
	_goals.clear()
	_suggestions.clear()
	_heading = main.panel_line("今天值得做的事")
	_heading.custom_minimum_size.y = 36
	_heading.add_theme_color_override("font_color", Color(GREEN))
	for i in 3:
		var button: Button = main.add_feature_button("", _follow.bind(i), false, "paw", ["ffeadb", "e2f1e9", "f5ecda"][i])
		button.custom_minimum_size.y = 70
		button.add_theme_font_size_override("font_size", 21)
		_goals.append(button)
	_refresh_goals()
	if GameState.unlocked("dispatch") and not report.trips.is_empty():
		var trips: Array = report.trips
		var bonus := PackedStringArray()
		for trip in trips:
			if not trip.extra.is_empty():
				bonus.append(trip.extra)
		var label := "%d 队派遣归来，已到账\n%s" % [trips.size(), Dispatch.reward_text(trips)]
		if not bonus.is_empty():
			label += "\n" + "  ·  ".join(bonus)
		var trips_button: Button = main.add_feature_button(label, _trips, false, "dispatch", "e2eee9")
		trips_button.add_theme_font_size_override("font_size", 21)
		trips_button.name = "WelcomeTrips"
	var mail := PackedStringArray()
	if report.get("visits", 0):
		mail.append("新邀请 %d 件" % report.visits)
	if report.letters:
		mail.append("常客来信 %d 封" % report.letters)
	if report.photos:
		mail.append("新家照片 %d 张" % report.photos)
	if GameState.unlocked("event") and not mail.is_empty():
		main.add_feature_button("    ·    ".join(mail) + "    ›", main.open_action.bind("event"),
			false, "event", "f3e9dc").name = "WelcomeLetters"
	if report.cured:
		main.panel_line("治疗室里有 %d 只猫咪康复了" % report.cured)
	var care := int(main.house_actions.care_count())
	if care > 0:
		main.add_feature_button("%d 只猫咪需要照护    ›" % care, main.open_house_action.bind("care"),
			false, "care", Flat.MINT).name = "WelcomeCare"
	var health_care := GameState.cats.filter(func(cat: Dictionary) -> bool:
		return not bool(cat.get("treatment", false)) and int(cat.get("health", 100)) < 100).size()
	if health_care > 0:
		main.add_feature_button("一键护理    ·    %d 只猫咪" % health_care,
			main.house_actions.health_all, false, "health", "d9efe8").name = "WelcomeHealthAll"
	if GameState.unlocked("market") and GameState.market_unseen():
		main.add_feature_button("宠物市场已上新    ·    看今日推荐", main.open_house_action.bind("market"),
			false, "market", "f8ebd1").name = "WelcomeMarket"
	_update_income()

func tick() -> void:
	_update_income()
	_refresh_goals()

func _update_income() -> void:
	var pending := GameState.cafe_pending
	_collect_button.disabled = _collected > 0 or pending == 0
	if _collected > 0:
		_collect_button.text = "已收取 %d 金币" % _collected
	else:
		_collect_button.text = "收取全部待收收益   ·   %d 金币" % pending if pending else "暂无待收收益"

static func litter_goal(store) -> Dictionary:
	if store.birth_unread or store.basket_ready():
		var prompt := "猫篮里的小猫等你安置" if store.basket_ready() else "小猫出生啦，打开猫篮看看"
		return {"key": "Birth", "icon": "market", "text": prompt}
	if Genetics.care_ready(store.breeding):
		return {"key": "Tend", "icon": "breed", "text": "猫窝有动静，去照护"}
	if not store.breeding.is_empty():
		return {}
	# A mixed pair may also produce the other breed. Count kittens of this
	# breed, never the number of attempts with the recommended parents.
	var best := {}
	var checked := {}
	for cat in store.cats:
		if not store.cat_unavailable_reason(cat).is_empty():
			continue
		var kind: String = store.canonical_breed(cat.breed)
		if checked.has(kind):
			continue
		checked[kind] = true
		var left := Genetics.GUARANTEE - int(store.coat_misses.get(kind, 0))
		if left > 2 or store.collected_coats.has(kind):
			continue
		var pair := Adoption.recommend(store, {"breed": kind})
		if pair.is_empty() or (not best.is_empty() and (left > best.left or (left == best.left and pair.chance <= best.chance))):
			continue
		best = {"key": "Pair", "icon": "breed", "ids": pair.ids, "left": left, "chance": pair.chance,
			"text": "%s  ·  最多再生 %d 只同品种必得限定色" % [kind, left]}
	return best

static func bond_goal(store) -> Dictionary:
	var best := {}
	for cat in store.cats:
		var bond := int(cat.bond)
		var target := mini(100, (bond / 20 + 1) * 20)
		var ready := ""
		if bond >= 80 and cat.get("trained_tag", "") == "":
			ready = "可培养一个标签"
		elif bond >= 100 and cat.get("specialty", "") == "":
			ready = "可选永久专精"
		elif bond == 100 or (cat.mood >= 100 and cat.satiety >= 100) or cat.sick or cat.get("treatment", false):
			continue
		var gap := target - bond if ready.is_empty() else 0
		if not best.is_empty() and best.gap <= gap:
			continue
		# An increased percentage can round to the same coin amount.
		var perk: String = {20: "提高派遣收益", 40: "解锁配对减时", 60: "增强高星遗传",
			80: "培养标签", 100: "选择专精"}[target]
		if (target == 20 and not store.unlocked("dispatch")) or (target in [40, 60] and not store.unlocked("breed")):
			perk = "提高互动收入加成"
		var hint := ready if not ready.is_empty() else "再加 %d 亲密可%s" % [gap, perk]
		best = {"key": "Bond", "icon": "bond", "id": cat.id, "gap": gap, "text": "%s  ·  %s" % [str(cat.name).left(7), hint]}
	var wish: Dictionary = store.care_wish()
	if not wish.is_empty() and int(best.get("gap", 1)) > 0:
		return {"key": "Wish", "icon": "love", "id": wish.id,
			"text": "%s%s  ·  额外亲密 +%d" % [str(wish.name).left(6), wish.text, wish.bonus]}
	return best

static func order_goal(store, orders: Array) -> Dictionary:
	var best := {}
	# Recommend a family for a home-bred cat, never a locked, unopened or
	# working cat. Compare actual bonuses, not the cat's refunded upgrades.
	for cat in store.cats:
		if cat.get("parents", []).is_empty():
			continue
		var offer := Adoption.best_offer(store, orders, cat)
		if offer.is_empty() or (not best.is_empty() and best.bonus >= offer.bonus):
			continue
		best = {"key": "Orders", "icon": "heart_note", "id": cat.id, "order": offer.order, "bonus": offer.bonus,
			"text": "%s符合委托  ·  额外奖励 %d 金币" % [str(cat.name).left(6), offer.bonus]}
	return best

func _expansion_goal() -> Dictionary:
	var house := GameState.house_upgrade_cost() > 0
	var cost: int = GameState.house_upgrade_cost() if house else _ui.cafe_service.expansion_cost()
	if cost <= 0 or (not house and _ui.scene_mode != "cafe"):
		return {}
	var gap := cost - GameState.coins - (0 if _collected else GameState.cafe_pending)
	var target := "%s %d 级" % ["猫舍" if house else "猫咖", 1 + (GameState.house_level if house else GameState.cafe_level)]
	var intro := "收取后" if not _collected and GameState.cafe_pending > 0 and GameState.coins < cost else ""
	var note := "距%s还差 %d 金币" % [target, gap] if gap > 0 else "可升级到" + target
	return {"key": "House" if house else "Cafe", "icon": "house" if house else "cafe", "text": intro + note}

func _refresh_goals() -> void:
	var rows := []
	var nursery := litter_goal(GameState) if GameState.unlocked("breed") else {}
	if not nursery.is_empty():
		rows.append(nursery)
	var bond := bond_goal(GameState)
	var request := order_goal(GameState, GameState.adoptions.get("orders", [])) if GameState.unlocked("adoption") else {}
	# Never ask the player to both train and give away the same cat.
	if request.get("id", -1) == bond.get("id", -2):
		if int(bond.get("gap", 0)) > 4:
			bond = {}
		else:
			request = {}
	if request.is_empty() and _refills > 0 and GameState.unlocked("adoption"):
		request = {"key": "Orders", "icon": "heart_note", "text": "领养委托更新 %d 单" % _refills}
	var choices := [request, bond] if int(bond.get("gap", 0)) > 4 else [bond, request]
	for goal in choices:
		if not goal.is_empty():
			rows.append(goal)
	if GameState.Tasks.available_reward(GameState, false) or GameState.Tasks.available_reward(GameState, true):
		rows.append({"key": "Task", "icon": "task", "text": "店长任务已完成，去领取奖励"})
	if rows.size() < 2 and GameState.unlocked("dispatch") and GameState.dispatches.is_empty() and GameState.cats.any(func(cat): return GameState.dispatch_unavailable_reason(cat, 0).is_empty()):
		rows.append({"key": "Dispatch", "icon": "dispatch", "text": "派遣路线空闲，选一队猫咪出发"})
	var expansion := _expansion_goal()
	if not expansion.is_empty():
		rows = rows.slice(0, 2)
		rows.append(expansion)
	rows = rows.slice(0, 3)
	_heading.visible = not rows.is_empty()
	if rows == _suggestions and not rows.is_empty():
		return
	_suggestions = rows
	for i in _goals.size():
		_goals[i].name = "Suggestion%d" % i
		_goals[i].visible = i < rows.size()
	for i in rows.size():
		var button := _goals[i]
		button.name = "Welcome" + str(rows[i].key)
		button.text = rows[i].text + "   ›"
		button.icon = Flat.icon(rows[i].icon)

func _follow(index: int) -> void:
	if index >= _suggestions.size():
		return
	var goal: Dictionary = _suggestions[index]
	match goal.key:
		"Birth", "Tend", "Pair": _ui.open_action("breed", goal)
		"Orders": _ui.open_action("adoption", goal)
		"Bond", "Wish":
			if not GameState.get_cat(int(goal.id)).is_empty():
				_ui.open_cat_profile(int(goal.id), goal.get("gap", -1) == 0)
		"House", "Dispatch": _ui.open_house_action(str(goal.key).to_lower())
		"Task", "Cafe": _ui.open_action(str(goal.key).to_lower())

func _collect() -> void:
	if _collected > 0:
		return
	_collected = GameState.collect_income()
	_ui.refresh_ui()
	tick()

func _trips() -> void:
	_ui._notices.dispatch = false
	_ui.house_actions.show_history(_ui)
	_ui.refresh_ui()
