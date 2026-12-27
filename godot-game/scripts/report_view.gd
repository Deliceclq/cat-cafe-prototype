extends RefCounted
## Pending income can span multiple days. Keep collection, the last offline
## receipt and today's figures separate, even when all three amounts match.

const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const WIDTH := 578
const GREEN := "286550"
const SOURCES := ["sales", "fees", "tips"]
const COLORS := ["edac35", "53b29b", "ed806c"]

var _ui
var _hud
var _collect: Button
var _pending: Label
var _action: Label
var _offline: Button
var _receipt: Control
var _last_report: Dictionary
var _income: Label
var _numbers := {}
var _bars: Array[Panel] = []
var _cats: Control
var _rows := {}
var _empty: Label

func open(main, collect: Callable) -> Button:
	_ui = main
	_hud = main.top_hud
	main.panel_start("report", "营业报告", "")
	_collect = main.add_feature_button("", collect, false, "", "ffedba")
	_collect.name = "ReportCollect"
	_size(_collect, 120)
	_hud.image(_collect, Flat.icon("income"), Rect2(20, 16, 88, 88))
	_label(_collect, "待收金币", Rect2(124, 10, 220, 36), 22, "815421")
	_pending = _label(_collect, "", Rect2(122, 41, 248, 72), 46, "854017")
	_action = _label(_collect, "", Rect2(382, 24, 174, 72), 26, Flat.INK, HORIZONTAL_ALIGNMENT_CENTER)
	_offline = main.add_feature_button("", _toggle_receipt, false, "moon", "ecebf8")
	_offline.name = "ReportOffline"
	_size(_offline, 76)
	_offline.add_theme_constant_override("icon_max_width", 43)
	_offline.add_theme_font_size_override("font_size", 22)
	for mode in ["normal", "hover", "pressed", "hover_pressed"]:
		_offline.get_theme_stylebox(mode).content_margin_right = 63
	var arrow: TextureRect = _hud.image(_offline, Flat.icon("next"), Rect2(516, 0, 36, 36))
	arrow.name = "Arrow"
	arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 26)
	arrow.pivot_offset = arrow.size / 2
	arrow.rotation_degrees = 90
	_receipt = _section("OfflineDetails", 0)
	_receipt.hide()
	_last_report = {}
	_refresh_receipt()
	_build_today()
	_cats = _section("ReportCats", 134)
	_hud.image(_cats, Flat.icon("cats"), Rect2(14, 3, 58, 58))
	_label(_cats, "今日猫咪互动", Rect2(83, 0, 265, 64), 25)
	_empty = _label(_cats, "客人结账后，就能看到每只猫的收入", Rect2(0, 68, WIDTH, 46),
		22, Flat.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_rows.clear()
	tick()
	return _collect

func _size(node: Control, height: int) -> void:
	node.custom_minimum_size = Vector2(WIDTH, height)
	node.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

func _section(key: String, height: int) -> Control:
	var node := Control.new()
	node.name = key
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_size(node, height)
	_ui.feature_actions.add_child(node)
	return node

func _label(parent: Control, title: String, rect: Rect2, pts: int, ink := Flat.INK,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var node: Label = _hud.text(parent, title, rect, pts, ink)
	node.horizontal_alignment = align
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return node

func _amount(node: Label, value: int, pts: int, suffix := "") -> void:
	var caption := str(value) + suffix
	if node.text == caption:
		return
	var width := Flat.font().get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, pts).x
	node.add_theme_font_size_override("font_size", mini(pts, floori(pts * node.size.x / maxf(width, 1))))
	node.text = caption

func _toggle_receipt() -> void:
	_receipt.visible = not _receipt.visible
	_offline.get_node("Arrow").flip_h = _receipt.visible

func _refresh_receipt() -> void:
	var report: Dictionary = GameState.cafe_operation.get("last_report", {})
	_last_report = report.duplicate(true)
	for child in _receipt.get_children():
		_receipt.remove_child(child)
		child.queue_free()
	_offline.get_node("Arrow").visible = not report.is_empty()
	_offline.disabled = report.is_empty()
	if report.is_empty():
		_offline.text = "离开满 1 分钟后，可查看离线收益"
		_receipt.hide()
		return
	var mins := int(report.get("away_seconds", report.get("seconds", 0))) / 60
	var duration := "%d 小时 %d 分钟" % [mins / 60, mins % 60] if mins >= 60 else "%d 分钟" % mins
	_offline.text = "上次离线 %s    ·    %d 金币" % [duration, report.get("income", 0)]
	_metrics(_receipt, ["接待人数", "互动收入", "小费"], ["served", "fees", "tips"], "f4f2fa", report)
	var y := 114
	var star: Dictionary = report.get("star", {})
	if not star.is_empty():
		var cat := GameState.get_cat(int(star.get("id", -1)))
		_hud.image(_receipt, Roster.portrait_for(star if cat.is_empty() else cat), Rect2(15, y, 83, 83))
		_label(_receipt, "营业之星   " + str(star.get("name", "")), Rect2(113, y, 440, 42), 24, GREEN)
		_label(_receipt, "互动 %d 次    ·    %d 金币" % [star.get("visits", 0), star.get("fees", 0)],
			Rect2(113, y + 42, 440, 37), 21, Flat.MUTED)
		y += 89
	if int(report.get("regular_tips", 0)) > 0:
		_label(_receipt, "小费含常客指名 %d 金币" % report.regular_tips, Rect2(24, y, 532, 40), 21, Flat.MUTED)
		y += 40
	if report.get("reduced_traffic", false):
		_label(_receipt, "离线前 30 分钟客流正常，随后逐渐放缓", Rect2(24, y, 532, 40), 21, Flat.MUTED)
		y += 40
	if report.get("capped", false):
		_label(_receipt, "离线收益已按 12 小时上限结算", Rect2(24, y, 532, 40), 21, Flat.MUTED)
		y += 40
	_size(_receipt, y)

func _metrics(parent: Control, titles: Array, keys: Array, fill: String, report := {}) -> void:
	_hud.plate(parent, Rect2(0, 0, WIDTH, 108), fill, 26)
	for i in 3:
		var x := 7 + 188 * i
		if i > 0:
			_hud.plate(parent, Rect2(x, 27, 2, 54), "56625130", 1)
		_label(parent, titles[i], Rect2(x, 8, 188, 38), 21, Flat.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		var value := _label(parent, "", Rect2(x + 4, 43, 180, 54), 32, GREEN, HORIZONTAL_ALIGNMENT_CENTER)
		if report.is_empty():
			_numbers[keys[i]] = value
		else:
			_amount(value, int(report.get(keys[i], 0)), 32)

func _build_today() -> void:
	_numbers.clear()
	_bars.clear()
	var card := _section("ReportIncome", 202)
	_hud.plate(card, Rect2(0, 0, WIDTH, 202), "fffefd", 28)
	_label(card, "今日收入", Rect2(25, 10, 200, 53), 26)
	_income = _label(card, "", Rect2(202, 6, 349, 62), 32, Flat.INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_hud.plate(card, Rect2(25, 76, 528, 20), Flat.SOFT, 10)
	for i in 3:
		var x := 25 + i * 184
		_bars.append(_hud.plate(card, Rect2(25, 76, 0, 20), COLORS[i], 0))
		_hud.plate(card, Rect2(x, 121, 16, 16), COLORS[i], 8)
		_label(card, ["菜单", "互动", "小费"][i], Rect2(x + 26, 108, 123, 40), 21, Flat.MUTED)
		_numbers[SOURCES[i]] = _label(card, "", Rect2(x, 142, 161, 48), 29)
	_metrics(_section("ReportGuests", 108), ["到店人数", "接待人数", "流失人数"],
		["visitors", "served", "lost"], "def1e8")

func tick() -> void:
	var stats: Dictionary = _ui.cafe_service.daily
	var pending := GameState.cafe_pending
	_ui.feature_body.text = "上岗 %d 只    ·    满意度 %d%%" % [
		_ui.cafe_service.active_cats().size(), GameState.cafe_operation.satisfaction]
	_collect.disabled = pending <= 0
	_amount(_pending, pending, 46)
	var action := "一键收取" if pending > 0 else "暂无待收"
	if action != _action.text:
		_action.text = action
		_action.add_theme_stylebox_override("normal", Flat.box(Flat.YELLOW if pending > 0 else "dad2c4", 36))
	if _last_report != GameState.cafe_operation.get("last_report", {}):
		_refresh_receipt()
	_amount(_income, int(stats.income), 32, " 金币")
	for key in _numbers:
		_amount(_numbers[key], int(stats[key]), 29 if key in SOURCES else 32)
	var total := int(stats.sales) + int(stats.fees) + int(stats.tips)
	var sum := 0
	var left := 0
	for i in 3:
		sum += int(stats[SOURCES[i]])
		var end := roundi(528.0 * sum / maxi(total, 1))
		var bar := _bars[i]
		bar.visible = end > left
		bar.position.x = 25 + left
		bar.size.x = end - left
		var style: StyleBoxFlat = bar.get_theme_stylebox("panel")
		style.corner_radius_top_left = 10 if left == 0 else 0
		style.corner_radius_bottom_left = style.corner_radius_top_left
		style.corner_radius_top_right = 10 if end == 528 else 0
		style.corner_radius_bottom_right = style.corner_radius_top_right
		left = end
	_update_cats()

func _update_cats() -> void:
	var y := 64
	var active := []
	for cat in GameState.cats:
		var stats: Dictionary = _ui.cafe_service.cat_stats(int(cat.id))
		if int(stats.visits) <= 0:
			continue
		active.append(cat.id)
		if not _rows.has(cat.id):
			var row: Panel = _hud.plate(_cats, Rect2(0, y, WIDTH, 76), "f6eedf", 22)
			_hud.image(row, Roster.portrait_for(cat), Rect2(12, 3, 70, 70))
			_label(row, cat.name, Rect2(94, 0, 165, 76), 23)
			_label(row, "", Rect2(264, 0, 126, 76), 22, Flat.MUTED).name = "Visits"
			_label(row, "", Rect2(392, 0, 164, 76), 23, GREEN, HORIZONTAL_ALIGNMENT_RIGHT).name = "Fees"
			_rows[cat.id] = row
		var item: Panel = _rows[cat.id]
		item.position.y = y
		_amount(item.get_node("Visits"), int(stats.visits), 22, " 次")
		_amount(item.get_node("Fees"), int(stats.fees), 23, " 金币")
		y += 85
	for id in _rows.keys():
		if id not in active:
			_rows[id].queue_free()
			_rows.erase(id)
	_empty.visible = active.is_empty()
	_size(_cats, maxi(y, 124))
