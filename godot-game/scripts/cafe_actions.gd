extends RefCounted
## The panorama remains live behind the cafe controls.

const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const Service = preload("res://scripts/cafe_service.gd")
const Economy = preload("res://scripts/cafe_economy.gd")

var _watch: Button
var _cat_report: Label
var _page := ""
var _last_promo := []
var _shift_snapshot := []
var _slot := -1
var _ui

func open(key: String, main) -> void:
	if main.scene_mode != "cafe":
		return
	_ui = main
	_page = key
	_watch = null
	match key:
		"shift": _shift(main)
		"menu": _menu(main)
		"promo": _promo(main)
		"report": _report(main)
		"cafe": _manage(main)

func tick(main = _ui) -> void:
	# An anchor inside the panel becomes invalid as soon as the page changes.
	if not is_instance_valid(_watch) or not _watch.is_visible_in_tree():
		return
	match _page:
		"promo":
			if _last_promo != _promo_state(main.cafe_service):
				_promo(main)
			else:
				main.feature_body.text = _promo_summary(main.cafe_service)
		"report":
			main.feature_body.text = _report_summary(main.cafe_service)
			_cat_report.text = _cat_breakdown(main.cafe_service)
			_watch.text = "收取收益  ·  %d 金币" % GameState.cafe_pending
			_watch.disabled = GameState.cafe_pending <= 0
		"shift":
			if _shift_snapshot != _roster():
				_shift(main, _slot)
			elif _slot < 0:
				main.feature_body.text = _shift_summary(main.cafe_service)
				for index in GameState.cafe_slots.size():
					var cat := GameState.cafe_cat_at(index)
					if not cat.is_empty():
						var button: Button = main.feature_actions.get_node("CafeSlot%d" % index)
						button.text = _shift_cat(main.cafe_service, index, cat)
		"cafe":
			# Rebuild actions only if staffing changed. Normal visits update in place.
			if _shift_snapshot != _roster():
				_manage(main)
			else:
				main.feature_body.text = _management_summary(main.cafe_service)

func _roster() -> Array:
	var data := [GameState.cafe_slots.duplicate(), GameState.room_cleanliness < 20]
	for cat in GameState.cats:
		data.append([cat.id, cat.name, GameState.cat_unavailable_reason(cat), int(cat.satiety) < 15,
			Economy.level(cat), Economy.attraction(cat), Economy.interaction_fee(cat)])
	return data

func _shift_summary(service) -> String:
	return "上岗 %d / %d 只    ·    总吸引力 %s\n预计每分钟 %d 金币    ·    以实际结账为准" % [
		service.active_cats().size(), GameState.cafe_slots.size(), String.num(service.total_attraction(), 2).trim_suffix(".0"),
		service.estimated_income()]

func _shift_cat(service, index: int, cat: Dictionary) -> String:
	var stats: Dictionary = service.cat_stats(int(cat.id))
	return "%d 号位   %s  Lv.%d  ·  %s   撤下\n吸引力 %s   ·   今日互动 %d 金币" % [
		index + 1, cat.name, Economy.level(cat), cat.quality, Economy.attraction_text(cat), stats.fees]

func _shift(main, slot := -1) -> void:
	_shift_snapshot = _roster()
	_slot = slot
	var slots := GameState.cafe_slots
	if slot >= 0 and slot < slots.size() and slots[slot] == -1:
		main.panel_start("shift", "安排上岗", "第 %d 个营业位   ·   吸引力越高，客人来得越快\n客人结账时支付互动收入" % (slot + 1))
		_watch = main.add_feature_button("返回营业阵容", _shift.bind(main), false, "back", Flat.MINT)
		for cat in GameState.cats:
			var reason := "已上岗" if cat.at_cafe else GameState.cat_unavailable_reason(cat)
			var treat := GameState.can_treat_for_cafe(cat)
			var action := "上岗" if reason.is_empty() else reason
			if treat:
				action = "加速上岗 ×1"
			elif reason == "生病":
				action = "生病 · 请送治" if GameState.treatment_boosts <= 0 else "生病 · 床位已满"
			var label := "%s  Lv.%d  ·  %d阶%s  ·  %s\n吸引力 %s    ·    互动 %d 金币/次" % [
				cat.name, Economy.level(cat), cat.tier, cat.quality, action, Economy.attraction_text(cat), Economy.interaction_fee(cat)]
			var choose: Button = main.add_feature_button(label, _assign.bind(main, slot, int(cat.id), treat),
				not reason.is_empty() and not treat, "", "ffedb8", Roster.coat_for(cat))
			choose.name = "CafeAssign%d" % cat.id
			Roster.tint_button_icon(choose, cat)
		return
	main.panel_start("shift", "营业阵容", _shift_summary(main.cafe_service))
	for index in slots.size():
		var cat := GameState.cafe_cat_at(index)
		if cat.is_empty():
			_watch = main.add_feature_button("%d 号位    ＋  安排猫咪" % (index+1), _shift.bind(main, index), false, "cat_head", "e0f1e8")
		else:
			var caption := _shift_cat(main.cafe_service, index, cat)
			_watch = main.add_feature_button(caption, _remove.bind(main, index, int(cat.id)), false, "", "f6e9cc", Roster.coat_for(cat))
			Roster.tint_button_icon(_watch, cat)
		_watch.name = "CafeSlot%d" % index
	for cat in main.cafe_service.active_cats():
		if int(cat.satiety) < 15:
			main.add_feature_button("喂食%s  ·  消耗 1 份猫粮" % cat.name, _feed.bind(main, int(cat.id)),
				GameState.food_stock + GameState.premium_food < 1, "bowl", Flat.YELLOW).name = "CafeFeed%d" % cat.id
	if GameState.room_cleanliness < 20:
		var cost := GameState.cleaning_cost()
		main.add_feature_button("清洁房间  ·  %d 金币" % cost, _clean.bind(main),
			GameState.coins < cost, "clean", Flat.MINT).name = "CafeClean"
	main.panel_line("饱腹影响互动收入，心情影响小费。\n点猫咪档案的状态圆环查看加成。")

func _feed(main, id: int) -> void:
	var cat := GameState.get_cat(id)
	if cat.get("at_cafe", false) and GameState.feed(id, 20, GameState.food_stock <= 0):
		main.show_notice("%s 的饱腹度已恢复至 %d" % [cat.name, cat.satiety])
	main.refresh_ui()
	_shift(main)

func _clean(main) -> void:
	if GameState.room_cleanliness < 20 and GameState.clean_room():
		main.show_notice("房间已清洁")
	main.refresh_ui()
	_shift(main)

func _assign(main, slot: int, id: int, treat: bool) -> void:
	var success := GameState.treat_and_assign(id, slot) if treat else GameState.put_at_cafe(id, slot)
	if success:
		main.show_notice("%s %s" % [GameState.get_cat(id).name, "已康复并上岗" if treat else "已上岗"])
	else:
		main.show_notice("营业位或猫咪状态已变化，请重新选择")
	main.cafe_service.refresh_configuration()
	main.refresh_ui()
	if _page == "cafe":
		_manage(main)
	else:
		_shift(main)

func _remove(main, slot: int, id: int) -> void:
	if GameState.cafe_slots[slot] == id:
		main.show_notice("%s 已下班" % GameState.get_cat(id).name)
		GameState.remove_from_cafe(slot)
		main.cafe_service.refresh_configuration()
		main.refresh_ui()
	_shift(main)

func _menu(main) -> void:
	var current := str(GameState.cafe_operation.menu)
	main.panel_start("menu", "菜单管理", "供应中  ·  %s\n更换后，新进店的客人会使用新菜单。" % Service.MENUS[current].label)
	for key in Service.MENUS:
		var item: Dictionary = Service.MENUS[key]
		var caption := "%s\n%s" % [item.label, item.description]
		var icon: String = {"standard": "to_cafe", "dessert": "cake", "cat_theme": "cats"}[key]
		var choice: Button = main.add_feature_button(caption, _select_menu.bind(main, key), current == key, icon)
		if current == key:
			choice.add_theme_stylebox_override("disabled", choice.get_theme_stylebox("pressed").duplicate())
			choice.get_theme_stylebox("disabled").bg_color = Color(Flat.MINT)
			choice.add_theme_color_override("font_disabled_color", Color(Flat.INK))
			choice.add_theme_color_override("icon_disabled_color", Color.WHITE)

func _select_menu(main, key: String) -> void:
	if main.cafe_service.set_menu(key):
		main.show_notice("已换成%s" % Service.MENUS[key].label)
		main.refresh_ui()
		_menu(main)

func _promo_summary(service) -> String:
	if not service.promotion_definition().is_empty():
		return "活动进行中    %s" % service.promotion_label()
	if not GameState.cafe_operation.is_open or service.active_cats().is_empty():
		return "请先安排猫咪上岗并开始营业。"
	return "可用 %d 金币    ·    每次可举办一场活动" % GameState.coins

func _promo_state(service) -> Array:
	return [service.promotion_definition().get("label", ""), GameState.cafe_operation.is_open,
		service.active_cats().is_empty(), GameState.coins]

func _promo(main) -> void:
	var service = main.cafe_service
	_last_promo = _promo_state(service)
	var ready: bool = service.promotion_definition().is_empty() and GameState.cafe_operation.is_open and not service.active_cats().is_empty()
	main.panel_start("promo", "宣传活动", _promo_summary(service))
	for key in Service.PROMOTIONS:
		var item: Dictionary = Service.PROMOTIONS[key]
		main.panel_line("客流 +%d%%    ·    评价 +%d    ·    持续 %d 分钟" % [
			roundi((float(item.demand)-1.0)*100), item.satisfaction, int(item.duration)/60])
		_watch = main.add_feature_button("%s    ·    %d 金币" % [item.label, item.cost],
			_start_promotion.bind(main, key), not ready or GameState.coins < int(item.cost),
			"camera" if key == "photo_day" else "note", Flat.YELLOW)

func _start_promotion(main, key: String) -> void:
	var service = main.cafe_service
	if GameState.cafe_operation.is_open and not service.active_cats().is_empty() and service.start_promotion(key):
		main.show_notice("%s已开始" % Service.PROMOTIONS[key].label)
		main.refresh_ui()
	_promo(main)

func _report_summary(service) -> String:
	var stats: Dictionary = service.daily
	return "今日收入 %d 金币   ·   满意度 %d%%\n到店 %d 人    接待 %d 人    流失 %d 人\n菜单 %d   ·   互动 %d   ·   小费 %d" % [
		stats.income, GameState.cafe_operation.satisfaction, stats.visitors, stats.served, stats.lost,
		stats.sales, stats.fees, stats.tips]

func _report(main) -> void:
	main.panel_start("report", "营业报告", _report_summary(main.cafe_service))
	_watch = main.add_feature_button("收取收益  ·  %d 金币" % GameState.cafe_pending,
		_collect.bind(main), GameState.cafe_pending <= 0, "income", Flat.YELLOW)
	var report: Dictionary = GameState.cafe_operation.get("last_report", {})
	if report.is_empty():
		main.panel_line("离开满一分钟后再回来，可查看离线收益。")
	else:
		main.panel_line("上次离线 %d 分钟  ·  接待 %d 人  ·  收入 %d 金币\n其中互动 %d 金币    小费 %d 金币" % [
			int(report.get("away_seconds", report.get("seconds", 0)))/60, report.get("served", 0), report.get("income", 0),
			report.get("fees", 0), report.get("tips", 0)])
		var star: Dictionary = report.get("star", {})
		if not star.is_empty():
			main.panel_line("营业之星  ·  %s   互动 %d 次，赚取 %d 金币" % [star.name, star.visits, star.fees])
		if int(report.get("regular_tips", 0)) > 0:
			main.panel_line("其中常客指名小费 %d 金币" % report.regular_tips)
		if report.get("capped", false):
			main.panel_line("本次已结算 12 小时，达到离线收益上限。")
	_cat_report = main.panel_line(_cat_breakdown(main.cafe_service))

func _cat_breakdown(service) -> String:
	var lines := PackedStringArray(["今日猫咪互动收入"])
	for cat in GameState.cats:
		var stats: Dictionary = service.cat_stats(int(cat.id))
		if int(stats.visits) > 0:
			lines.append("%s    ·    %d 次    ·    %d 金币" % [cat.name, stats.visits, stats.fees])
	if lines.size() == 1:
		lines.append("还没有已结账的互动")
	return "\n".join(lines)

func _collect(main) -> void:
	var amount := GameState.collect_income()
	main.show_notice("已收取 %d 金币" % amount if amount > 0 else "暂无待收收益")
	main.refresh_ui()
	tick(main)

func _management_summary(service) -> String:
	var working: int = service.active_cats().size()
	var status := "暂停迎客"
	if GameState.cafe_operation.is_open:
		status = "营业中" if working else "等待猫咪上岗"
	var stats: Dictionary = service.summary()
	return "%d 级猫咖   ·   %s   ·   上岗 %d / %d 只\n在店 %d 人    ·    等位 %d 人    ·    客座 %d 个\n总吸引力 %s    ·    预计每分钟 %d 金币" % [
		GameState.cafe_level, status, working, GameState.cafe_slots.size(), stats.visible, stats.waiting, service.seat_capacity(),
		String.num(service.total_attraction(), 2).trim_suffix(".0"), service.estimated_income()]

func _manage(main) -> void:
	var service = main.cafe_service
	_shift_snapshot = _roster()
	main.panel_start("cafe", "猫咖管理", _management_summary(service))
	_watch = main.add_feature_button("暂停迎客" if GameState.cafe_operation.is_open else "开始营业", _toggle.bind(main), false, "to_cafe", Flat.MINT)
	_watch.name = "CafeToggle"
	if service.active_cats().is_empty():
		var cat: Dictionary = service.suggested_cat()
		if cat.is_empty():
			main.add_feature_button("查看营业阵容", open.bind("shift", main), false, "shift")
		else:
			var treat := GameState.can_treat_for_cafe(cat)
			var label := "治疗%s并上岗 · 加速 ×1" % cat.name if treat else "安排%s上岗" % cat.name
			label += "\nLv.%d   ·   吸引力 %s" % [Economy.level(cat), Economy.attraction_text(cat)]
			var quick_shift: Button = main.add_feature_button(label, _assign.bind(main, GameState.cafe_slots.find(-1), int(cat.id), treat),
				false, "", Flat.SOFT, Roster.coat_for(cat))
			quick_shift.name = "CafeQuickShift"
			Roster.tint_button_icon(quick_shift, cat)
	var cost: int = service.expansion_cost()
	if cost <= 0:
		main.panel_line("猫咖已满级，营业位 %d 个。" % GameState.cafe_slots.size())
		return
	var extra := "客流 +5%"
	if service.expansion_adds_slot():
		extra += "  ·  营业位 +1"
	if service.seat_capacity() < 6:
		extra += "  ·  客座 +1"
	main.panel_line("升至 %d 级    %s\n持有 %d 金币" % [GameState.cafe_level + 1, extra, GameState.coins])
	main.add_feature_button("扩张猫咖    ·    %d 金币" % cost, _expand.bind(main), GameState.coins < cost, "plus", Flat.YELLOW)

func _toggle(main) -> void:
	var opened: bool = main.cafe_service.toggle_open()
	main.show_notice("已开启营业" if opened else "暂停迎客，现有客人会继续消费")
	main.refresh_ui()
	_manage(main)

func _expand(main) -> void:
	var previous_slots := GameState.cafe_slots.size()
	if main.cafe_service.expand():
		var message := "猫咖升至 %d 级" % GameState.cafe_level
		if GameState.cafe_slots.size() > previous_slots:
			message += "，新增一个营业位"
		main.show_notice(message)
		main.refresh_ui()
	_manage(main)
