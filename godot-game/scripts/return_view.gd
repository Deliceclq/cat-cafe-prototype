extends RefCounted
## Offline cafe income is pending until collected. Dispatch crews, on the
## other hand, already credited the wallet and supplies when they returned.

const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const Dispatch = preload("res://scripts/dispatch.gd")
const GREEN := "266552"
var _ui
var _collect_button: Button
var _goal: Button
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
			hud.button(row, "WelcomeStar", Rect2(0, 0, 578, 125), main.open_cat_profile.bind(int(star.id)))
		hud.text(row, "互动 %d 次   ·   评价 %.1f   ·   %d 金币" % [
			star.visits, float(star.rating) / maxi(1, int(star.visits)), star.fees],
			Rect2(136, 62, 435, 45), 21, GREEN).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_collect_button = main.add_feature_button("", _collect, false, "income", Flat.YELLOW)
	_collect_button.name = "WelcomeCollect"
	_goal = main.add_feature_button("", main.open_house_action.bind("house"), false, "house", "f5ecda")
	_goal.name = "WelcomeHouse"
	_goal.custom_minimum_size.y = 70
	_goal.add_theme_font_size_override("font_size", 21)
	if GameState.birth_unread or GameState.basket_ready():
		var prompt := "小猫在猫篮等你    ·    选择去留" if GameState.basket_ready() else "小猫出生啦    ·    去打开猫篮"
		main.add_feature_button(prompt, main.open_action.bind("breed"),
			false, "market", "ffdfd6").name = "WelcomeBirth"
	if not report.trips.is_empty():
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
	if not mail.is_empty():
		main.add_feature_button("    ·    ".join(mail) + "    ›", main.open_action.bind("event"),
			false, "event", "f3e9dc").name = "WelcomeLetters"
	if report.get("refills", 0):
		main.add_feature_button("领养委托更新 %d 单" % report.refills, main.open_action.bind("adoption"),
			false, "heart_note", "e1f2e7").name = "WelcomeOrders"
	if GameState.Breeding.care_ready(GameState.breeding):
		main.add_feature_button("猫窝有动静    ·    去照护", main.open_action.bind("breed"),
			false, "breed", "ffdfd6").name = "WelcomeTend"
	if report.cured:
		main.panel_line("治疗室里有 %d 只猫咪康复了" % report.cured)
	var care := int(main.house_actions.care_count())
	if care > 0:
		main.add_feature_button("%d 只猫咪需要照护    ›" % care, main.open_house_action.bind("care"),
			false, "care", Flat.MINT).name = "WelcomeCare"
	if GameState.market_unseen():
		main.add_feature_button("宠物市场已上新    ·    看今日推荐", main.open_house_action.bind("market"),
			false, "market", "f8ebd1").name = "WelcomeMarket"
	tick()

func tick() -> void:
	var pending := GameState.cafe_pending
	_collect_button.disabled = _collected > 0 or pending == 0
	if _collected > 0:
		_collect_button.text = "已收取 %d 金币" % _collected
	else:
		_collect_button.text = "收取全部待收收益   ·   %d 金币" % pending if pending else "暂无待收收益"
	var cost := GameState.house_upgrade_cost()
	var gap := cost - GameState.coins - (0 if _collected else pending)
	if cost == 0:
		_goal.text = "猫舍已满级    ·    目前可养 %d 只猫" % GameState.house_capacity()
	elif gap > 0:
		_goal.text = ("收取后" if not _collected and pending > 0 else "") + "距猫舍 %d 级还差 %d 金币" % [GameState.house_level + 1, gap]
	else:
		_goal.text = ("收取后" if GameState.coins < cost else "现在") + "可以将猫舍升至 %d 级" % (GameState.house_level + 1)
	_goal.text += "    ›"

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
