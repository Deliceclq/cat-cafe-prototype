extends RefCounted
## The panorama remains live behind the cafe controls.

const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const Service = preload("res://scripts/cafe_service.gd")
const Economy = preload("res://scripts/cafe_economy.gd")
const Preferences = preload("res://scripts/cafe_preferences.gd")
const Progression = preload("res://scripts/progression.gd")

var _watch: Button
var _report_view := preload("res://scripts/report_view.gd").new()
var _page := ""
var _last_promo := []
var _shift_snapshot := []
var _group := {}
var _preference_link: Button
var _slot := -1
var _ui

func open(key: String, main) -> void:
	if main.scene_mode != "cafe" or not GameState.unlocked(key):
		return
	_ui = main
	_page = key
	_watch = null
	match key:
		"shift": _shift(main)
		"menu": _menu(main)
		"promo": _promo(main)
		"report": _watch = _report_view.open(main, _collect.bind(main))
		"cafe": _manage(main)

func tick(main = _ui) -> void:
	# An anchor inside the panel becomes invalid as soon as the page changes.
	if not is_instance_valid(_watch) or not _watch.is_visible_in_tree():
		return
	if _page in ["shift", "menu", "cafe"] and _group != main.cafe_service.preference():
		if _page == "shift":
			_shift(main, _slot)
		else:
			open(_page, main)
		return
	match _page:
		"menu":
			main.feature_body.text = _menu_summary(main.cafe_service)
		"promo":
			if _last_promo != _promo_state(main.cafe_service):
				_promo(main)
			else:
				main.feature_body.text = _promo_summary(main.cafe_service)
		"report":
			_report_view.tick()
		"shift":
			if _shift_snapshot != _roster():
				_shift(main, _slot)
			elif _slot < 0:
				main.feature_body.text = _shift_summary(main.cafe_service)
				for index in GameState.cafe_slots.size():
					var cat := GameState.cafe_cat_at(index)
					if not cat.is_empty():
						var row: Control = main.feature_actions.get_node("CafeSlot%d" % index)
						var details: Label = row.get_node("DetailsText")
						details.text = _shift_cat(main.cafe_service, index, cat)
			else:
				main.feature_body.text = _assign_summary(main.cafe_service, _slot)
		"cafe":
			# Rebuild actions only if staffing changed. Normal visits update in place.
			if _shift_snapshot != _roster():
				_manage(main)
			else:
				main.feature_body.text = _management_summary(main.cafe_service)
				if is_instance_valid(_preference_link):
					_preference_link.text = _preference_action(main.cafe_service)

func _roster() -> Array:
	var data := [GameState.cafe_slots.duplicate(), GameState.room_cleanliness < 20,
		GameState.unlocked("menu"), GameState.unlocked("promo")]
	for cat in GameState.cats:
		data.append([cat.id, cat.name, GameState.cat_unavailable_reason(cat), int(cat.satiety) < 15,
			Economy.level(cat), Economy.attraction(cat), Economy.interaction_fee(cat), Preferences.matches(_group, cat)])
	return data

func _shift_summary(service) -> String:
	return "上岗 %d / %d 只    ·    总吸引力 %s\n猫舍加成 +%d%%    ·    预计每分钟 %d 金币\n%s" % [
		service.active_cats().size(), GameState.cafe_slots.size(), String.num(service.total_attraction(), 2).trim_suffix(".0"),
		Progression.house_bonus(GameState.house_level), service.estimated_income(), service.preference_summary()]

func _shift_cat(service, index: int, cat: Dictionary) -> String:
	var stats: Dictionary = service.cat_stats(int(cat.id))
	return "%d 号位   %s  Lv.%d\n吸引力 %s   ·   今日互动 %d 金币%s" % [
		index + 1, cat.name, Economy.level(cat), Economy.attraction_text(cat), stats.fees, _matching_note(cat)]

func _matching_note(cat: Dictionary) -> String:
	if not Preferences.matches(_group, cat):
		return ""
	if _group.id == "vip":
		return "\n贵宾客喜欢  ·  " + Preferences.bonus_label(_group)
	return "\n%s喜欢  ·  每次互动多赚 %d 金币" % [_group.name, Preferences.extra(Economy.interaction_fee(cat), _group)]

func _assign_summary(service, slot: int) -> String:
	return "第 %d 个营业位   ·   吸引力越高，客人来得越快\n%s" % [slot + 1, service.preference_summary()]

func _shift(main, slot := -1) -> void:
	_group = main.cafe_service.preference()
	_shift_snapshot = _roster()
	_slot = slot
	var slots := GameState.cafe_slots
	if slot >= 0 and slot < slots.size() and slots[slot] == -1:
		main.panel_start("shift", "安排上岗", _assign_summary(main.cafe_service, slot))
		_watch = main.add_feature_button("返回营业阵容", _shift.bind(main), false, "back", Flat.MINT)
		var ranked_cats: Array = []
		for cat in GameState.cats:
			var reason := "已上岗" if cat.at_cafe else GameState.cat_unavailable_reason(cat)
			var matching := 1 if Preferences.matches(_group, cat) else 0
			var available := reason.is_empty() or GameState.can_treat_for_cafe(cat)
			var score := matching * 100000 + roundi(Economy.attraction(cat) * 100.0) * 10 + Economy.interaction_fee(cat)
			ranked_cats.append({"cat": cat, "reason": reason, "available": available, "score": score})
		ranked_cats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if bool(a.available) != bool(b.available):
				return bool(a.available)
			if int(a.score) != int(b.score):
				return int(a.score) > int(b.score)
			return int(a.cat.id) < int(b.cat.id))
		for entry in ranked_cats:
			var cat: Dictionary = entry.cat
			var reason: String = entry.reason
			var treat := GameState.can_treat_for_cafe(cat)
			var action := "上岗" if reason.is_empty() else reason
			if treat:
				action = "加速上岗 ×1"
			elif reason == "生病":
				action = "生病 · 请送治" if GameState.treatment_boosts <= 0 else "生病 · 床位已满"
			var label := "%s  Lv.%d  ·  %d阶%s  ·  %s\n吸引力 %s    ·    互动 %d 金币/次" % [
				cat.name, Economy.level(cat), cat.tier, cat.quality, action, Economy.attraction_text(cat), Economy.interaction_fee(cat)]
			var note := _matching_note(cat)
			var choose: Button = main.add_feature_button(label + note, _assign.bind(main, slot, int(cat.id), treat),
				not reason.is_empty() and not treat, "", "ffedb8" if note.is_empty() else "d7f1e7", Roster.coat_for(cat))
			choose.name = "CafeAssign%d" % cat.id
			Roster.tint_button_icon(choose, cat)
		return
	main.panel_start("shift", "营业阵容", _shift_summary(main.cafe_service))
	if GameState.manager.shift > 0:
		main.add_guide_link(["care", "house", "clinic", "decor", "dispatch", "done"])
	for index in slots.size():
		var cat := GameState.cafe_cat_at(index)
		if cat.is_empty():
			_watch = main.add_feature_button("%d 号位    ＋  安排猫咪" % (index+1), _shift.bind(main, index), false, "cat_head", "e0f1e8")
			_watch.name = "CafeSlot%d" % index
		else:
			var caption := _shift_cat(main.cafe_service, index, cat)
			var fill := "d7f1e7" if Preferences.matches(_group, cat) else "f6e9cc"
			# The cat information and the destructive action have separate hit
			# areas. Tapping the cat opens its full profile, while only the right
			# button takes it off shift.
			var row := Control.new()
			row.name = "CafeSlot%d" % index
			row.custom_minimum_size = Vector2(0, 99)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			main.feature_actions.add_child(row)
			main.top_hud.plate(row, Rect2(0, 0, 578, 99), fill, 32)
			var detail: Button = main.top_hud.button(row, "CatDetails", Rect2(0, 0, 452, 99), main.open_cat_profile.bind(int(cat.id)))
			detail.mouse_filter = Control.MOUSE_FILTER_PASS
			main.top_hud.image(row, Roster.portrait_for(cat), Rect2(18, 7, 84, 84))
			var detail_text: Label = main.top_hud.text(row, caption, Rect2(112, 7, 210, 84), 20, Flat.INK)
			detail_text.name = "DetailsText"
			detail_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			Flat.cat_badges(row, cat, Rect2(330, 8, 112, 34), 16)
			var remove: Button = main.top_hud.button(row, "RemoveCat", Rect2(455, 10, 113, 79), _remove.bind(main, index, int(cat.id)))
			Flat.skin(remove, "ffd8c9", 21, 30, "7d3429")
			remove.text = "撤下"
			_watch = remove
	for cat in main.cafe_service.active_cats():
		if int(cat.satiety) < 15:
			main.add_feature_button("喂食%s  ·  消耗 1 份猫粮" % cat.name, _feed.bind(main, int(cat.id)),
				GameState.food_stock + GameState.premium_food < 1, "bowl", Flat.YELLOW).name = "CafeFeed%d" % cat.id
	if GameState.room_cleanliness < 20:
		var cost := GameState.cleaning_cost()
		var clean_button: Button = main.add_feature_button("清洁房间  ·  %d 金币" % cost, _clean.bind(main),
			GameState.coins < cost, "clean", Flat.MINT)
		Flat.price_button(clean_button, cost, GameState.coins)
		clean_button.name = "CafeClean"
	if _group.has("menu") and GameState.unlocked("menu"):
		main.add_feature_button("调整菜单  ·  " + _group.target + Preferences.bonus_label(_group),
			open.bind("menu", main), false, "menu", "ffedb8")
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

func _menu_summary(service) -> String:
	var current: Dictionary = Service.MENUS[GameState.cafe_operation.menu]
	return "%s\n供应中  ·  %s    预计每分钟 %d 金币" % [
		service.preference_summary(), current.label, service.estimated_income()]

func _menu(main) -> void:
	var current := str(GameState.cafe_operation.menu)
	_group = main.cafe_service.preference()
	main.panel_start("menu", "菜单管理", _menu_summary(main.cafe_service))
	for key in Service.MENUS:
		var item: Dictionary = Service.MENUS[key]
		var preferred: bool = key == _group.get("menu", "")
		var caption := String(item.label)
		if preferred:
			caption += "  ·  售价 " + Preferences.bonus_label(_group)
		caption += "\n" + item.description
		var icon: String = {"standard": "to_cafe", "dessert": "cake", "cat_theme": "cats"}[key]
		var choice: Button = main.add_feature_button(caption, _select_menu.bind(main, key), current == key, icon,
			"ffedb8" if preferred else Flat.SOFT)
		choice.name = "CafeMenu_" + key
		# Show the recommendation only while the player is still using a
		# different menu. Once the preferred menu is selected, the extra badge
		# would add noise to the already-correct choice.
		if preferred and current != key and GameState.settings.badges:
			# The rotating guest preference is an actionable recommendation. Keep
			# the badge on the card itself so it is visible without opening details.
			var recommend := Panel.new()
			recommend.name = "Recommend"
			recommend.add_theme_stylebox_override("panel", Flat.box("4f9278", 14, Flat.PAPER, 2))
			recommend.mouse_filter = Control.MOUSE_FILTER_IGNORE
			recommend.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			recommend.offset_left = -48
			recommend.offset_top = 8
			recommend.offset_right = -10
			recommend.offset_bottom = 39
			choice.add_child(recommend)
			var recommend_text: Label = main.top_hud.text(recommend, "荐", Rect2(0, 0, 38, 31), 17, "fffdf6")
			recommend_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if current == key:
			_watch = choice
			choice.add_theme_stylebox_override("disabled", choice.get_theme_stylebox("pressed").duplicate())
			choice.get_theme_stylebox("disabled").bg_color = Color(Flat.MINT)
			choice.add_theme_color_override("font_disabled_color", Color(Flat.INK))
			choice.add_theme_color_override("icon_disabled_color", Color.WHITE)
	if not _group.has("menu"):
		main.add_feature_button("调整阵容  ·  " + _group.target + Preferences.bonus_label(_group),
			open.bind("shift", main), false, "shift", "ffedb8")
	main.panel_line("客群每 45 分钟更换，菜单与偏好以客人进店时为准。")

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
		if ready:
			Flat.price_button(_watch, int(item.cost), GameState.coins)

func _start_promotion(main, key: String) -> void:
	var service = main.cafe_service
	if GameState.cafe_operation.is_open and not service.active_cats().is_empty() and service.start_promotion(key):
		main.show_notice("%s已开始" % Service.PROMOTIONS[key].label)
		main.refresh_ui()
	_promo(main)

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

func _preference_action(service) -> String:
	var action := "调整菜单" if _group.has("menu") else "安排上岗"
	return "%s\n今日额外收入 %d 金币    ·    %s" % [service.preference_summary(),
		service.daily.get("preference_bonus", 0), action]

func _management_links(main) -> void:
	var row := Control.new()
	row.name = "ManagementLinks"
	row.custom_minimum_size = Vector2(578, 120)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.feature_actions.add_child(row)
	var hud = main.top_hud
	var visible_pages: Array = hud.MANAGEMENT.cafe.filter(func(key): return GameState.unlocked(key))
	var width := (578.0 - 10 * (visible_pages.size() - 1)) / visible_pages.size()
	for i in hud.MANAGEMENT.cafe.size():
		var key: String = hud.MANAGEMENT.cafe[i]
		var slot := visible_pages.find(key)
		if slot < 0:
			continue
		var card: Button = hud.button(row, key, Rect2((width + 10) * slot, 0, width, 120), main.open_action.bind(key))
		hud.plate(card, Rect2(0, 0, width, 120), ["fee9c0", "ffdcd2", "d9efe5"][i], 26)
		hud.image(card, Flat.icon(key), Rect2((width - 70) / 2, 3, 70, 70))
		hud.text(card, ["菜单管理", "宣传活动", "营业报告"][i], Rect2(0, 71, width, 40), 23)
		if key == "report" and GameState.settings.badges and GameState.cafe_operation.get("report_unread", false):
			hud.plate(card, Rect2(width - 38, 12, 21, 21), Flat.CORAL, 11).name = "UnreadReport"

func _manage(main) -> void:
	var service = main.cafe_service
	_group = service.preference()
	_shift_snapshot = _roster()
	main.panel_start("cafe", "猫咖管理", _management_summary(service))
	_management_links(main)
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
	var page: String = service.preference_page()
	_preference_link = null
	if GameState.unlocked(page):
		_preference_link = main.add_feature_button(_preference_action(service), open.bind(page, main), false, page, "ffedb8")
		_preference_link.name = "CafePreference"
	var level := GameState.cafe_level
	var cost: int = service.expansion_cost()
	main.panel_line("猫舍吸引力 +%d%%   ·   猫咖客流 +%d%%" % [Progression.house_bonus(GameState.house_level), Progression.cafe_bonus(level)])
	if cost <= 0:
		main.panel_line("猫咖已满级，营业位 %d 个。" % GameState.cafe_slots.size())
		return
	var extra := "升至 %d 级    ·    客流加成 %d%% → %d%%" % [level + 1, Progression.cafe_bonus(level), Progression.cafe_bonus(level + 1)]
	var gains := PackedStringArray()
	if service.expansion_adds_slot():
		gains.append("营业位 +1")
	if service.seats_at(level + 1) > service.seat_capacity():
		gains.append("客座 +1")
	if not gains.is_empty():
		extra += "\n" + "    ·    ".join(gains)
	main.panel_line(extra)
	main.meter("扩建资金   %d / %d" % [mini(cost, GameState.coins), cost], mini(cost, GameState.coins), cost, "coin")
	var expand: Button = main.add_feature_button("扩张猫咖    ·    %d 金币" % cost, _expand.bind(main),
		GameState.coins < cost, "plus", Flat.YELLOW)
	Flat.price_button(expand, cost, GameState.coins)

func _toggle(main) -> void:
	var opened: bool = main.cafe_service.toggle_open()
	main.show_notice("已开启营业" if opened else "暂停迎客，现有客人会继续消费")
	main.refresh_ui()
	_manage(main)

func _expand(main) -> void:
	var previous_slots := GameState.cafe_slots.size()
	if main.cafe_service.expand():
		var message := "猫咖 %d 级，客流 +%d%%" % [GameState.cafe_level, Progression.cafe_bonus(GameState.cafe_level)]
		if GameState.cafe_slots.size() > previous_slots:
			message += "，新增一个营业位"
		main.show_notice(message)
		main.refresh_ui()
	_manage(main)
