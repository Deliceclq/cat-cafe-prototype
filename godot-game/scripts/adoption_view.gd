extends RefCounted
## Keep the selection local. Only the final handover updates the roster.

const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const Adoption = preload("res://scripts/adoption.gd")
const Genetics = preload("res://scripts/breeding.gd")
const Economy = preload("res://scripts/cafe_economy.gd")
const GREEN := "266552"
const PEACH := "a54d37"
var _ui
var _hud
var _selected_id := ""
var _show_all := false
var _timers: Array[Dictionary] = []

func open(main, order_id := "") -> void:
	_ui = main
	_hud = main.top_hud
	if order_id.is_empty():
		_board()
	else:
		_candidates(order_id, false)

func refresh(new_day: bool) -> void:
	if new_day or _ui.feature_actions.has_node("Order0"):
		_board()
	elif _ui.feature_actions.find_child("AllCats", true, false):
		var offset: int = _ui._scroll.scroll_vertical
		_candidates(_selected_id, _show_all)
		_ui._scroll.set_deferred("scroll_vertical", offset)

func tick() -> void:
	if _timers.is_empty() or not is_instance_valid(_ui) or _ui._page != "adoption" or not _ui.feature_actions.has_node("Order0"):
		return
	var now := int(Time.get_unix_time_from_system())
	for timer in _timers:
		var left := int(timer.order.next_at) - now
		if left <= 0:
			_board()
			return
		timer.label.text = _countdown(left)

func _countdown(left: int) -> String:
	return "%02d:%02d 后补单" % [left / 60, left % 60]

func _row(height: int) -> Control:
	var row := Control.new()
	row.custom_minimum_size = Vector2(578, height)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.feature_actions.add_child(row)
	return row

func _card(key: String, height: int, callback: Callable, fill: String) -> Button:
	var card: Button = _hud.button(_ui.feature_actions, key, Rect2(0, 0, 578, height), callback)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.custom_minimum_size = Vector2(578, height)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hud.plate(card, Rect2(0, 0, 578, height), fill, 28)
	return card

func _text(parent: Control, value: String, area: Rect2, size: int, color := Flat.INK, left := false) -> Label:
	while size > 17 and Flat.font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > area.size.x - 2:
		size -= 1
	var label: Label = _hud.text(parent, value, area, size, color)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if left:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label

func _board() -> void:
	_timers.clear()
	var orders := GameState.adoption_board()
	var intro := "今日完成 %d 单  ·  可选猫最高奖励，售价另计\n普通 5 分钟补单  ·  进阶 30 分钟  ·  零点全部刷新" % int(GameState.adoptions.completed)
	_ui.panel_start("adoption", "领养委托", intro)
	var now := int(Time.get_unix_time_from_system())
	for i in orders.size():
		var order: Dictionary = orders[i]
		var complete: bool = not order.cat.is_empty()
		var in_basket := GameState.basket_ready() and GameState.adoption_reason(order, GameState.pending_kitten).is_empty()
		var count := int(in_basket)
		var reward := Adoption.reward(order, GameState.pending_kitten) if in_basket else int(order.bonus)
		if not complete:
			for cat in GameState.cats:
				if GameState.adoption_reason(order, cat).is_empty():
					count += 1
					reward = maxi(reward, Adoption.reward(order, cat))
		var row := _card("Order%d" % i, 118, _candidates.bind(order.id, false),
			"ddeee6" if complete else "fff0d3" if count > 0 else Flat.SOFT)
		row.disabled = complete
		_hud.plate(row, Rect2(14, 14, 90, 90), Flat.PAPER, 45)
		var art: Texture2D = Roster.portrait_for(order.cat) if complete else Flat.icon(order.glyph)
		_hud.image(row, art, Rect2(17, 15, 84, 84))
		var type_index := 0 if i < 3 else (1 if i < 5 else 2)
		_hud.plate(row, Rect2(118, 14, 68, 40), ["d4ebde", "f9ddbb", "e8d7f3"][type_index], 17)
		_text(row, ["普通", "进阶", "稀有"][type_index], Rect2(118, 14, 68, 40), 20)
		_text(row, order.family, Rect2(195, 13, 218, 42), 25, Flat.INK, true)
		var caption: String = "%s 已到新家" % order.cat.name if complete else order.need
		_text(row, caption, Rect2(118, 59, 293, 39), 22, Flat.MUTED, true)
		_hud.image(row, Flat.icon("coin"), Rect2(417, 14, 39, 39))
		var amount := "+%d" % int(order.paid) if complete else "+%d" % reward
		if not complete and not count and order.has("minute_rate"):
			amount += "起"
		# This is always an amount the player will receive.  Keep rewards green
		# even when the order is still waiting for a matching cat.  Red is
		# reserved for prices the player cannot afford.
		_text(row, amount, Rect2(456, 12, 110, 43), 25, GREEN, true)
		var badge := "零点刷新" if complete else "%d 只可选" % count if count else "查看要求"
		if in_basket:
			badge = "猫篮可选"
		if complete and order.has("next_at"):
			badge = _countdown(maxi(0, int(order.next_at) - now))
		_hud.plate(row, Rect2(415, 58, 145, 45), Flat.MINT if complete else Flat.YELLOW if count else Flat.PAPER, 23)
		var label := _text(row, badge, Rect2(415, 58, 145, 45), 21, GREEN if complete else Flat.INK)
		if complete and order.has("next_at"):
			label.name = "Refill"
			_timers.append({"label": label, "order": order})
	if GameState.basket_ready():
		_breed()

func _active_order(id: String) -> Dictionary:
	for order in GameState.adoption_board():
		if order.id == id and order.cat.is_empty():
			return order
	_board()
	_ui.show_notice("委托已更新，请重新选择")
	return {}

func _back() -> void:
	_ui.add_feature_button("返回领养委托", _board, false, "back").name = "BackToOrders"

func _breed() -> void:
	_ui.add_feature_button("返回猫篮" if GameState.basket_ready() else "去繁育", _ui.open_action.bind("breed"), false, "breed", "d9efe3").name = "GoBreed"

func _pair_tip(order: Dictionary) -> void:
	var pair := Adoption.recommend(GameState, order)
	if pair.is_empty():
		if GameState.basket_ready():
			_ui.panel_line("请先安置猫篮里的小猫，再开始下一次繁育。")
		elif GameState.birth_unread:
			_ui.panel_line("猫篮里有一只小猫，先去看看它吧。")
		elif not GameState.breeding.is_empty():
			_ui.panel_line("已有一对猫咪在繁育，出生后可再选父母。")
		elif order.has("tag"):
			_ui.panel_line("暂时没有合适的组合。试试让带有「%s」%d★及以上的猫必传这个标签。" % [order.tag, order.stars])
		elif order.has("breed"):
			_ui.panel_line("父母中至少要有一只是%s。请选择两只健康的猫咪。" % order.breed)
		else:
			_ui.panel_line("需要两只健康的猫咪，至少一只的品种已解锁。")
		_breed()
		return
	var a := GameState.get_cat(pair.ids[0])
	var b := GameState.get_cat(pair.ids[1])
	var card := _card("PreviewPair", 152, _preview.bind(order.id, pair), "e1f1e9")
	_hud.image(card, Roster.portrait_for(a), Rect2(10, 10, 84, 84))
	_hud.image(card, Roster.portrait_for(b), Rect2(80, 10, 84, 84))
	_text(card, "推荐  %s × %s" % [a.name, b.name], Rect2(170, 10, 396, 40), 24, Flat.INK, true)
	var odds := "符合心愿 %s%%   ·   %s" % [String.num(pair.chance, 2), Genetics.duration_text(pair.seconds)]
	_text(card, odds, Rect2(170, 50, 396, 40), 22, GREEN, true)
	_hud.plate(card, Rect2(12, 96, 554, 46), Flat.PAPER, 23)
	var action := "用这对猫咪预览繁育" if pair.focus.is_empty() else "必传「%s」  ·  预览繁育" % pair.focus.tag
	if GameState.free_cat_spaces() == 0:
		action = "可暂住猫篮  ·  " + action
	_text(card, action, Rect2(12, 96, 554, 46), 22, GREEN)
	if pair.on_shift:
		_ui.panel_line("有 %d 只猫在营业，确认繁育后会暂时离岗。" % pair.on_shift)

func _preview(id: String, pair: Dictionary) -> void:
	var order := _active_order(id)
	if order.is_empty():
		return
	if Adoption.recommend(GameState, order) != pair:
		_candidates(id, _show_all)
		_ui.show_notice("推荐已更新，请重新查看")
		return
	_ui.open_action("breed", pair)

func _candidates(id: String, show_all: bool) -> void:
	_selected_id = id
	_show_all = show_all
	var order := _active_order(id)
	if order.is_empty():
		return
	var intro := "%s   ·   基础奖励 +%d 金币" % [order.need, order.bonus]
	if order.has("minute_rate"):
		intro += "\n自家繁育按基础时长和品阶加奖，加速不减奖"
	_ui.panel_start("adoption", order.family, intro)
	_back()
	var tabs := _row(70)
	_hud.plate(tabs, Rect2(0, 0, 578, 70), Flat.SOFT, 35)
	for i in 2:
		var tab: Button = _hud.button(tabs, "MatchingCats" if i == 0 else "AllCats",
			Rect2(i * 289, 0, 289, 70), _candidates.bind(id, i == 1))
		if show_all == (i == 1):
			_hud.plate(tab, Rect2(4, 4, 281, 62), Flat.MINT, 31)
		_text(tab, "符合要求" if i == 0 else "全部猫咪", Rect2(0, 0, 289, 70), 24)
	var shown := 0
	if GameState.basket_ready() and (show_all or Adoption.matches(GameState, order, GameState.pending_kitten)):
		_candidate(order, GameState.pending_kitten, show_all)
		shown += 1
	for cat in GameState.cats:
		if not show_all and not Adoption.matches(GameState, order, cat):
			continue
		_candidate(order, cat, show_all)
		shown += 1
	if not shown:
		_ui.panel_line("还没有符合要求的猫咪")
	_pair_tip(order)
	if GameState.adoptions.orders.find(order) >= 3:
		_ui.panel_line("猫舍每升 1 级，进阶和稀有委托的基础奖励加成增加 10%。已收到的委托保留原价。")

func _candidate(order: Dictionary, cat: Dictionary, show_all: bool) -> void:
	var reason := GameState.adoption_reason(order, cat)
	var allowed := reason.is_empty()
	var id := int(cat.id)
	var row := _card("Candidate%d" % id, 130, _confirm.bind(order.id, id, show_all),
		"e1f1e9" if allowed else Flat.SOFT)
	row.disabled = not allowed
	_hud.plate(row, Rect2(13, 13, 104, 104), Flat.PAPER, 52)
	_hud.image(row, Roster.portrait_for(cat), Rect2(11, 8, 108, 108)).name = "Portrait"
	var heading := "%s   Lv.%d" % [cat.name, Economy.level(cat)]
	if GameState.basket_ready() and id == GameState.last_kitten_id:
		heading = "猫篮   ·   " + cat.name
	_text(row, heading, Rect2(129, 8, 283, 39), 25, Flat.INK, true)
	_text(row, "%s  ·  %s" % [cat.breed, cat.quality], Rect2(129, 47, 283, 36), 21, Flat.MUTED, true)
	var look := Genetics.appearance(cat)
	if order.has("tag"):
		var rank := int(cat.get("trait_ranks", {}).get(order.tag, 0))
		look = "%s %d★" % [order.tag, rank] + (" · " + look if look else "")
	elif look.is_empty():
		look = "猫舍繁育" if not cat.get("parents", []).is_empty() else "%d 阶" % cat.tier
	_text(row, look, Rect2(129, 83, 283, 37), 20, GREEN if allowed else Flat.MUTED, true)
	var amount := Economy.sell_price(cat) + Adoption.reward(order, cat)
	_text(row, "%d 金币" % amount if allowed else "不可送养", Rect2(413, 18, 152, 40), 23, PEACH if allowed else Flat.MUTED)
	_hud.plate(row, Rect2(411, 62, 154, 48), Flat.YELLOW if allowed else Flat.PAPER, 24)
	_text(row, "选择" if allowed else reason, Rect2(414, 62, 148, 48), 21, Flat.INK if allowed else PEACH)

func _summary(cat: Dictionary, order: Dictionary) -> void:
	var row := _row(327)
	_hud.plate(row, Rect2(0, 0, 578, 327), "f9ecd6", 32)
	_hud.plate(row, Rect2(184, 13, 210, 210), Flat.PAPER, 105)
	_hud.image(row, Roster.portrait_for(cat, true), Rect2(176, 3, 226, 226)).name = "Portrait"
	_hud.image(row, Flat.icon(order.glyph), Rect2(83, 73, 89, 89))
	_hud.image(row, Flat.icon("heart_note"), Rect2(402, 51, 91, 91))
	_text(row, "%s   Lv.%d" % [cat.name, Economy.level(cat)], Rect2(12, 222, 554, 47), 29)
	var look := Genetics.appearance(cat)
	var caption := "%s  ·  %s" % [cat.breed, cat.quality]
	if look:
		caption += "  ·  " + look
	_text(row, caption, Rect2(10, 270, 558, 41), 23, GREEN)

func _confirm(id: String, cat_id: int, show_all: bool) -> void:
	var order := _active_order(id)
	if order.is_empty():
		return
	var cat := GameState.departure_cat(cat_id)
	var reason := GameState.adoption_reason(order, cat)
	if not reason.is_empty():
		_candidates(id, show_all)
		_ui.show_notice(reason)
		return
	var price := Economy.sell_price(cat)
	var bonus := Adoption.reward(order, cat)
	var total := price + bonus
	_ui.panel_start("adoption", "确认送养", "新家  ·  %s     心愿  ·  %s" % [order.family, order.need])
	_summary(cat, order)
	var extra := bonus - int(order.bonus)
	var offset := 40 if extra else 0
	var bill := _row(115 + offset)
	_hud.plate(bill, Rect2(0, 0, 578, 115 + offset), "e1f1e9", 26)
	var refund := Economy.upgrade_refund(cat)
	var line := "猫咪售价 %d   +   委托奖励 %d" % [price, order.bonus]
	if refund > 0:
		line = "基础售价 %d + 升级返还 %d + 委托奖励 %d" % [price - refund, refund, order.bonus]
	_text(bill, line, Rect2(8, 8, 562, 44), 23, Flat.MUTED)
	if extra:
		_text(bill, "自家繁育加成  +%d 金币" % extra, Rect2(8, 51, 562, 40), 23, PEACH)
	_text(bill, "合计  %d 金币" % total, Rect2(8, 51 + offset, 562, 55), 29, GREEN)
	_ui.panel_line("送养后，猫咪将永久离开猫舍，无法撤销。").add_theme_color_override("font_color", Color(PEACH))
	_ui.add_feature_button("取消，重新选择", _candidates.bind(id, show_all), false, "back").name = "CancelAdoption"
	# A second tap on a candidate must not activate a newly drawn confirm button.
	var confirm: Button = _ui.add_feature_button("确认送养", _handover.bind(id, cat_id, total, show_all), true, "love", Flat.YELLOW)
	confirm.name = "ConfirmAdoption"
	confirm.get_tree().create_timer(0.35).timeout.connect(confirm.set_disabled.bind(false))

func _handover(id: String, cat_id: int, quoted: int, show_all: bool) -> void:
	var order := _active_order(id)
	if order.is_empty():
		return
	var cat := GameState.departure_cat(cat_id)
	var reason := GameState.adoption_reason(order, cat)
	if not reason.is_empty() or Economy.sell_price(cat) + Adoption.reward(order, cat) != quoted:
		_candidates(id, show_all)
		_ui.show_notice(reason if reason else "金额已变化，请重新选择")
		return
	var from_basket := GameState.basket_ready() and GameState.last_kitten_id == cat_id
	var paid := GameState.complete_adoption(id, cat_id)
	if not paid:
		_board()
		_ui.show_notice("委托已更新，请重新选择")
		return
	_ui.refresh_ui()
	_ui.panel_start("adoption", "找到新家啦", "%s 接走了 %s" % [order.family, order.cat.name])
	_summary(order.cat, order)
	var result := "猫篮已空，可再次繁育。" if from_basket else "猫舍空出了 1 个位置。"
	if GameState.basket_ready() and GameState.cats.size() < GameState.house_capacity():
		result = "可以接猫篮里的小猫回家了。"
	_ui.panel_line("已收到 %d 金币，%s" % [paid, result]).add_theme_color_override("font_color", Color(GREEN))
	_ui.panel_line("新家偶尔会寄来照片，记得去事件里看看。")
	_back()
	_breed()
