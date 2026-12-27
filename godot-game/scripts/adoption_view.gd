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

func open(main) -> void:
	_ui = main
	_hud = main.top_hud
	_board()

func refresh(new_day: bool) -> void:
	if new_day or _ui.feature_actions.has_node("Order0"):
		_board()
	elif _ui.feature_actions.find_child("AllCats", true, false):
		var offset: int = _ui._scroll.scroll_vertical
		_candidates(_selected_id, _show_all)
		_ui._scroll.set_deferred("scroll_vertical", offset)

func _row(height: int) -> Control:
	var row := Control.new()
	row.custom_minimum_size = Vector2(578, height)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.feature_actions.add_child(row)
	return row

func _card(key: String, height: int, callback: Callable, fill: String) -> Button:
	var card: Button = _hud.button(_ui.feature_actions, key, Rect2(0, 0, 578, height), callback)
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
	var orders := GameState.adoption_board()
	var done := orders.filter(func(order): return not order.cat.is_empty()).size()
	_ui.panel_start("adoption", "领养委托", "今日完成 %d / %d   ·   零点刷新   ·   售价另加委托奖励" % [done, orders.size()])
	for i in orders.size():
		var order: Dictionary = orders[i]
		var complete: bool = not order.cat.is_empty()
		var count := 0
		if not complete:
			for cat in GameState.cats:
				if GameState.adoption_reason(order, cat).is_empty():
					count += 1
		var row := _card("Order%d" % i, 118, _candidates.bind(order.id, false),
			"ddeee6" if complete else "fff0d3" if count > 0 else Flat.SOFT)
		row.disabled = complete
		_hud.plate(row, Rect2(14, 14, 90, 90), Flat.PAPER, 45)
		var art: Texture2D = Roster.portrait_for(order.cat) if complete else Flat.icon(order.glyph)
		_hud.image(row, art, Rect2(17, 15, 84, 84))
		_text(row, order.family, Rect2(118, 13, 290, 42), 26, Flat.INK, true)
		var caption: String = "%s 已到新家" % order.cat.name if complete else order.need
		_text(row, caption, Rect2(118, 59, 293, 39), 22, Flat.MUTED, true)
		_hud.image(row, Flat.icon("coin"), Rect2(417, 14, 39, 39))
		var reward := int(order.paid) if complete else int(order.bonus)
		_text(row, "+%d" % reward, Rect2(456, 12, 110, 43), 25, GREEN if complete else PEACH, true)
		var badge := "已完成" if complete else "%d 只可选" % count if count else "查看要求"
		_hud.plate(row, Rect2(415, 58, 145, 45), Flat.MINT if complete else Flat.YELLOW if count else Flat.PAPER, 23)
		_text(row, badge, Rect2(415, 58, 145, 45), 21, GREEN if complete else Flat.INK)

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
	_ui.add_feature_button("去繁育", _ui.open_action.bind("breed"), false, "breed", "d9efe3").name = "GoBreed"

func _candidates(id: String, show_all: bool) -> void:
	_selected_id = id
	_show_all = show_all
	var order := _active_order(id)
	if order.is_empty():
		return
	_ui.panel_start("adoption", order.family, "%s   ·   额外奖励 +%d 金币" % [order.need, order.bonus])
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
	for cat in GameState.cats:
		if not show_all and not Adoption.matches(GameState, order, cat):
			continue
		_candidate(order, cat, show_all)
		shown += 1
	if not shown:
		_ui.empty_note("还没有符合要求的猫咪，试试繁育吧。", "paw")
	_breed()

func _candidate(order: Dictionary, cat: Dictionary, show_all: bool) -> void:
	var reason := GameState.adoption_reason(order, cat)
	var allowed := reason.is_empty()
	var id := int(cat.id)
	var row := _card("Candidate%d" % id, 130, _confirm.bind(order.id, id, show_all),
		"e1f1e9" if allowed else Flat.SOFT)
	row.disabled = not allowed
	_hud.plate(row, Rect2(13, 13, 104, 104), Flat.PAPER, 52)
	_hud.image(row, Roster.portrait_for(cat), Rect2(11, 8, 108, 108)).name = "Portrait"
	_text(row, "%s   Lv.%d" % [cat.name, Economy.level(cat)], Rect2(129, 8, 283, 39), 25, Flat.INK, true)
	_text(row, "%s  ·  %s" % [cat.breed, cat.quality], Rect2(129, 47, 283, 36), 21, Flat.MUTED, true)
	var look := Genetics.appearance(cat)
	if order.has("tag"):
		var rank := int(cat.get("trait_ranks", {}).get(order.tag, 0))
		look = "%s %d★" % [order.tag, rank] + (" · " + look if look else "")
	elif look.is_empty():
		look = "猫舍繁育" if not cat.get("parents", []).is_empty() else "%d 阶" % cat.tier
	_text(row, look, Rect2(129, 83, 283, 37), 20, GREEN if allowed else Flat.MUTED, true)
	var amount := Economy.sell_price(cat) + int(order.bonus)
	_text(row, "%d 金币" % amount if allowed else "不可送养", Rect2(413, 18, 152, 40), 23, PEACH if allowed else Flat.MUTED)
	_hud.plate(row, Rect2(411, 62, 154, 48), Flat.YELLOW if allowed else Flat.PAPER, 24)
	_text(row, "选择" if allowed else reason, Rect2(414, 62, 148, 48), 21, Flat.INK if allowed else PEACH)

func _summary(cat: Dictionary, order: Dictionary) -> void:
	var row := _row(327)
	_hud.plate(row, Rect2(0, 0, 578, 327), "f9ecd6", 32)
	_hud.plate(row, Rect2(184, 13, 210, 210), Flat.PAPER, 105)
	_hud.image(row, Roster.portrait_for(cat), Rect2(176, 3, 226, 226)).name = "Portrait"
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
	var cat := GameState.get_cat(cat_id)
	var reason := GameState.adoption_reason(order, cat)
	if not reason.is_empty():
		_candidates(id, show_all)
		_ui.show_notice(reason)
		return
	var price := Economy.sell_price(cat)
	var total := price + int(order.bonus)
	_ui.panel_start("adoption", "确认送养", "新家  ·  %s     心愿  ·  %s" % [order.family, order.need])
	_summary(cat, order)
	var bill := _row(115)
	_hud.plate(bill, Rect2(0, 0, 578, 115), "e1f1e9", 26)
	_text(bill, "猫咪售价 %d   +   委托奖励 %d" % [price, order.bonus], Rect2(8, 8, 562, 44), 23, Flat.MUTED)
	_text(bill, "合计  %d 金币" % total, Rect2(8, 51, 562, 55), 29, GREEN)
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
	var cat := GameState.get_cat(cat_id)
	var reason := GameState.adoption_reason(order, cat)
	if not reason.is_empty() or Economy.sell_price(cat) + int(order.bonus) != quoted:
		_candidates(id, show_all)
		_ui.show_notice(reason if reason else "金额已变化，请重新选择")
		return
	var paid := GameState.complete_adoption(id, cat_id)
	if not paid:
		_board()
		_ui.show_notice("委托已更新，请重新选择")
		return
	_ui.refresh_ui()
	_ui.panel_start("adoption", "找到新家啦", "%s 接走了 %s" % [order.family, order.cat.name])
	_summary(order.cat, order)
	_ui.panel_line("已收到 %d 金币，猫舍空出了 1 个位置。" % paid).add_theme_color_override("font_color", Color(GREEN))
	_ui.panel_line("新家偶尔会寄来照片，记得去事件里看看。")
	_back()
	_breed()
