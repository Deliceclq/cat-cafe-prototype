extends Control

signal notice(message: String)
signal economy_changed

const SceneView = preload("res://scripts/cafe_scene.gd")
const Customer = preload("res://scripts/cafe_customer.gd")
var service
var auto_show_report := true
var status_label: Label
var promotion_button: Button
var toggle_button: Button
var menu_select: OptionButton
var collect_button: Button
var pending_label: Label
var scene_view: Control
var shift_message: Label
var shift_button: Button
var shift_cat_id := -1
var shift_treatment := false
var stat_labels: Dictionary = {}
var roster: HBoxContainer
var roster_title: Label
var roster_key := ""
var modal: PanelContainer
var modal_title: Label
var modal_content: VBoxContainer
var poll: float = 0.0

func _ready() -> void:
	size = Vector2(720, 980)
	var background := ColorRect.new()
	background.color = Color("#f9f4eb")
	background.size = size
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	status_label = label("猫咖准备中", Vector2(24, 10), Vector2(490, 45), 25)
	toggle_button = control_button("营业中", Vector2(548, 6), Vector2(148, 64), func() -> void:
		var opened: bool = service.toggle_open()
		notice.emit("开始接待客人" if opened else "暂停迎客，店内客人会完成消费后离场")
		economy_changed.emit()
		refresh())
	toggle_button.name = "CafeToggle"
	menu_select = OptionButton.new()
	menu_select.name = "CafeMenu"
	menu_select.position = Vector2(24, 79)
	menu_select.size = Vector2(272, 60)
	for key in service.MENUS:
		menu_select.add_item(String(service.MENUS[key]["label"]))
	add_child(menu_select)
	menu_select.item_selected.connect(func(index: int) -> void:
		var key: String = service.MENUS.keys()[index]
		service.set_menu(key)
		notice.emit(service.MENUS[key]["description"])
		refresh())
	_style_button(menu_select)
	promotion_button = control_button("宣传活动", Vector2(310, 79), Vector2(218, 60), show_promotions)
	promotion_button.name = "CafePromotion"
	var report_button := control_button("营业报告", Vector2(542, 79), Vector2(154, 60), show_report)
	report_button.name = "CafeReport"
	var stat_keys := ["visitors", "served", "satisfaction", "tips"]
	var titles := ["今日到店", "完成接待", "满意度", "今日小费"]
	for index in 4:
		var card := PanelContainer.new()
		card.position = Vector2(24 + index * 172, 150)
		card.size = Vector2(156, 72)
		var card_style := panel_style("#fffaf0")
		card_style.content_margin_left = 0
		card_style.content_margin_right = 0
		card_style.content_margin_top = 0
		card_style.content_margin_bottom = 0
		card.add_theme_stylebox_override("panel", card_style)
		add_child(card)
		var title := Label.new()
		title.text = titles[index]
		title.position = Vector2(12, 3)
		title.add_theme_font_size_override("font_size", 18)
		title.add_theme_color_override("font_color", Color("#9b8a73"))
		# A plain Control inside the panel keeps the two labels from overlapping.
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(156, 72)
		card.add_child(holder)
		holder.add_child(title)
		var value := Label.new()
		value.position = Vector2(12, 27)
		value.add_theme_font_size_override("font_size", 29)
		value.add_theme_color_override("font_color", Color("#768269"))
		holder.add_child(value)
		stat_labels[stat_keys[index]] = value
	scene_view = SceneView.new()
	scene_view.name = "CafeScene"
	scene_view.service = service
	scene_view.position = Vector2(16, 232)
	scene_view.size = Vector2(688, 550)
	scene_view.cat_selected.connect(show_cat)
	scene_view.guest_selected.connect(show_guest)
	add_child(scene_view)
	shift_message = label("", Vector2(66, 605), Vector2(588, 48), 22)
	shift_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shift_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shift_message.add_theme_color_override("font_color", Color("#69462e"))
	shift_button = control_button("", Vector2(180, 654), Vector2(360, 76), _quick_shift)
	shift_button.name = "CafeQuickShift"
	shift_button.add_theme_font_size_override("font_size", 25)
	for style in ["normal", "hover", "pressed", "hover_pressed"]:
		shift_button.add_theme_stylebox_override(style, panel_style("#51745e" if style == "normal" else "#425f4d"))
	_button_colors(shift_button, "#fffaf0")
	roster_title = label("", Vector2(24, 786), Vector2(670, 30), 19)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(24, 824)
	scroll.size = Vector2(672, 86)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	roster = HBoxContainer.new()
	roster.add_theme_constant_override("separation", 12)
	scroll.add_child(roster)
	pending_label = label("待收取 0 金币", Vector2(24, 923), Vector2(422, 48), 25)
	collect_button = control_button("收取金币", Vector2(472, 918), Vector2(224, 64), func() -> void:
		var amount: int = service.store.collect_income()
		notice.emit("收取了 %d 金币" % amount if amount > 0 else "还没有可收取的收益")
		economy_changed.emit()
		refresh())
	collect_button.name = "CafeCollect"
	_build_modal()
	refresh()
	if auto_show_report and bool(service.store.cafe_operation.get("report_unread", false)) and not service.active_cats().is_empty():
		show_report()
		service.store.cafe_operation["report_unread"] = false
		service.store.save_game()

func _process(delta: float) -> void:
	poll += delta
	if poll >= .25 and is_visible_in_tree():
		poll = 0.0
		refresh()

static func panel_style(color: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color)
	style.border_color = Color("#e7d9c1")
	style.set_border_width_all(1)
	style.set_corner_radius_all(16)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	return style

func _style_button(node: BaseButton) -> void:
	node.add_theme_stylebox_override("normal", panel_style("#edeeda"))
	node.add_theme_stylebox_override("hover", panel_style("#e3e9d5"))
	node.add_theme_stylebox_override("pressed", panel_style("#d9e4cc"))
	node.add_theme_stylebox_override("disabled", panel_style("#eee9df"))
	node.add_theme_font_size_override("font_size", 21)
	_button_colors(node, "#53654b")
	node.add_theme_color_override("font_disabled_color", Color("#aaa292"))

func _button_colors(node: BaseButton, color: String) -> void:
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		node.add_theme_color_override(key, Color(color))

func label(text: String, position: Vector2, dimensions: Vector2, font_size: int = 22) -> Label:
	var node := Label.new()
	node.text = text
	node.position = position
	node.size = dimensions
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", Color("#796c59"))
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node

func control_button(text: String, position: Vector2, dimensions: Vector2, action: Callable) -> Button:
	var node := Button.new()
	node.text = text
	node.position = position
	node.size = dimensions
	_style_button(node)
	node.pressed.connect(action)
	add_child(node)
	return node

func refresh() -> void:
	if service == null or not is_instance_valid(status_label):
		return
	var summary: Dictionary = service.summary()
	var is_open := bool(service.store.cafe_operation["is_open"])
	var working: Array = service.active_cats()
	shift_button.visible = working.is_empty()
	shift_message.visible = working.is_empty()
	if working.is_empty():
		_refresh_shift_action(is_open)
	elif not is_open:
		status_label.text = "休息中 · 暂停迎客"
	elif int(summary["visible"]) == 0:
		status_label.text = "%d 只猫咪上岗 · 等待客人进店" % working.size()
	else:
		status_label.text = "营业中 · %d 只猫咪 · %d 位客人" % [working.size(), int(summary["visible"])]
	toggle_button.text = "暂停迎客" if is_open else "开始营业"
	var menu_index: int = service.MENUS.keys().find(String(service.store.cafe_operation["menu"]))
	menu_select.select(menu_index)
	promotion_button.text = service.promotion_label()
	promotion_button.disabled = (not is_open or working.is_empty()) and service.promotion_definition().is_empty()
	for key in stat_labels:
		stat_labels[key].text = "%d%%" % int(summary[key]) if key == "satisfaction" else str(int(summary[key]))
	pending_label.text = "待收取 %d 金币" % int(service.store.cafe_pending)
	collect_button.disabled = int(service.store.cafe_pending) <= 0
	var hungry := working.any(func(cat: Dictionary) -> bool: return int(cat.satiety) < 15)
	var dirty: bool = service.store.room_cleanliness < 20
	roster_title.text = "营业阵容 · 点击猫咪可照护或撤下"
	if working.is_empty():
		roster_title.text = "营业阵容 · 点空位可选择猫咪"
	elif hungry or dirty:
		roster_title.text = "营业阵容 · %s%s点击猫咪照护" % ["猫咪饿了，" if hungry else "", "房间需要清洁，" if dirty else ""]
	var key := str(service.store.cafe_slots) + str(working.map(func(cat: Dictionary) -> String: return String(cat["name"])))
	if key != roster_key:
		roster_key = key
		for child in roster.get_children():
			roster.remove_child(child)
			child.queue_free()
		for index in service.store.cafe_slots.size():
			var cat: Dictionary = service.store.cafe_cat_at(index)
			var cat_id := int(cat.get("id", -1))
			var node := Button.new()
			node.name = "CafeSlot%d" % index
			node.text = "%s · %s" % [cat.get("name", ""), cat.get("quality", "")] if not cat.is_empty() else "＋ 安排猫咪"
			node.custom_minimum_size = Vector2(206, 78)
			_style_button(node)
			if not cat.is_empty():
				node.pressed.connect(func() -> void: show_cat(cat_id))
			else:
				node.pressed.connect(func() -> void: show_assignment(index))
			roster.add_child(node)

func _refresh_shift_action(is_open: bool) -> void:
	var cat: Dictionary = service.suggested_cat()
	shift_cat_id = int(cat.get("id", -1))
	shift_treatment = not cat.is_empty() and service.store.can_treat_for_cafe(cat)
	status_label.text = "开店准备中 · 暂无猫咪上岗" if is_open else "休息中 · 暂停迎客"
	if cat.is_empty():
		shift_message.text = "猫咪暂时都在忙，稍后再来安排吧。"
		shift_button.text = "查看猫咪状态"
	elif shift_treatment:
		shift_message.text = "%s正在治疗，免费加速即可上岗。" % cat.name if cat.get("treatment", false) else "猫咪生病了，治疗后才能接待客人。"
		shift_button.text = "免费治疗%s并上岗" % cat.name
	else:
		shift_message.text = "安排一只猫咪，客人就会自动进店。" if is_open else "安排好猫咪后，点击右上角「开始营业」。"
		shift_button.text = "安排%s上岗" % cat.name

func _quick_shift() -> void:
	var slot: int = service.store.cafe_slots.find(-1)
	if shift_cat_id < 0:
		show_assignment(slot)
	else:
		_assign(shift_cat_id, slot, shift_treatment)

func _assign(id: int, slot: int, treat: bool) -> void:
	var assigned: bool = service.store.treat_and_assign(id, slot) if treat else service.store.put_at_cafe(id, slot)
	service.refresh_configuration()
	if assigned:
		modal.hide()
		var cat: Dictionary = service.store.get_cat(id)
		var next_step := "，客人即将进店" if service.store.cafe_operation["is_open"] else "，点击「开始营业」迎客"
		notice.emit("%s%s%s" % [cat.name, "已康复并上岗" if treat else "已上岗", next_step])
		economy_changed.emit()
	else:
		notice.emit("猫咪或营业位状态有变化，请重新安排")
		if modal.visible:
			show_assignment(service.store.cafe_slots.find(-1))
	refresh()

func _build_modal() -> void:
	modal = PanelContainer.new()
	modal.name = "CafeModal"
	modal.position = Vector2(14, 0)
	modal.size = Vector2(692, 984)
	modal.add_theme_stylebox_override("panel", panel_style("#fffaf1"))
	modal.visible = false
	modal.z_index = 30
	add_child(modal)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 15)
	modal.add_child(column)
	modal_title = Label.new()
	modal_title.add_theme_font_size_override("font_size", 29)
	modal_title.add_theme_color_override("font_color", Color("#756249"))
	column.add_child(modal_title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	modal_content = VBoxContainer.new()
	modal_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_content.add_theme_constant_override("separation", 14)
	scroll.add_child(modal_content)
	var close := Button.new()
	close.name = "CafeModalClose"
	close.text = "返回猫咖"
	close.custom_minimum_size.y = 76
	_style_button(close)
	close.pressed.connect(func() -> void: modal.hide())
	column.add_child(close)

func _open(title: String) -> void:
	for child in modal_content.get_children():
		modal_content.remove_child(child)
		child.queue_free()
	modal_title.text = title
	modal.show()

func _line(text: String, color: String = "#84745f") -> Label:
	var node := Label.new()
	node.text = text
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size", 23)
	node.add_theme_color_override("font_color", Color(color))
	modal_content.add_child(node)
	return node

func _action(text: String, action: Callable, node_name: String = "") -> Button:
	var node := Button.new()
	if not node_name.is_empty():
		node.name = node_name
	node.text = text
	node.custom_minimum_size.y = 80
	_style_button(node)
	node.pressed.connect(action)
	modal_content.add_child(node)
	return node

func show_assignment(slot: int) -> void:
	_open("安排营业猫咪")
	_line("猫咪上岗后会主动接近客人。免费治疗会使用治疗室的加速功能，康复后立即上岗。")
	for cat in service.store.cats:
		var id := int(cat["id"])
		var reason: String = "已上岗" if cat.at_cafe else service.store.cat_unavailable_reason(cat)
		var treat: bool = service.store.can_treat_for_cafe(cat)
		var action := "上岗" if reason.is_empty() else reason
		if treat:
			action = "%s · 免费治疗并上岗" % reason
		elif reason == "生病":
			action = "生病 · 治疗室已满"
		var node := _action("%s · %s · %s" % [cat.name, cat.quality, action], _assign.bind(id, slot, treat), "CafeAssign%d" % id)
		node.disabled = slot < 0 or (not reason.is_empty() and not treat)

func show_cat(id: int) -> void:
	var cat: Dictionary = service.store.get_cat(id)
	if cat.is_empty():
		return
	_open("%s · 营业猫咪" % cat["name"])
	_line("品质：%s\n健康：%d   心情：%d   饱腹：%d\n亲密度：%d   疲劳：%d   房间清洁：%d" % [
		cat["quality"], int(cat["health"]), int(cat["mood"]), int(cat["satiety"]), int(cat["bond"]),
		int(cat.get("cafe_fatigue", 0)), service.store.room_cleanliness])
	_line("猫窝越舒适，恢复疲劳越快。猫爬架提高互动评价；窗台吸引拍照客人，绿植改善满意度。")
	if bool(cat.get("at_cafe", false)):
		var feed := _action("喂食 · 消耗 1 份猫粮", func() -> void:
			if service.store.feed(id):
				economy_changed.emit()
				show_cat(id), "CafeFeed")
		feed.disabled = service.store.food_stock < 1 or int(cat.satiety) >= 100
		if service.store.room_cleanliness < 20:
			var cost: int = service.store.cleaning_cost()
			var clean := _action("清洁房间 · %d 金币" % cost, func() -> void:
				if service.store.clean_room():
					economy_changed.emit()
					show_cat(id), "CafeClean")
			clean.disabled = service.store.coins < cost
		_action("撤下猫咖", func() -> void:
			var slot: int = service.store.cafe_slots.find(id)
			if slot >= 0:
				service.store.remove_from_cafe(slot)
			service.refresh_configuration()
			modal.hide()
			economy_changed.emit()
			refresh(), "CafeRemoveCat")

func show_guest(id: int) -> void:
	for customer in service.customers:
		if int(customer["id"]) != id:
			continue
		_open(String(customer["name"]))
		_line("当前活动：%s\n等待时间：%d 秒\n本次菜单：%s" % [
			Customer.STATE_LABELS[customer["state"]], int(customer["waited"]),
			service.MENUS[customer["menu"]]["label"]])
		_line("客人会自行找座位、和猫咪互动、享用甜点并到收银台结账。")
		return

func show_promotions() -> void:
	_open("猫咖宣传")
	_line("每次活动持续 10 分钟，离线期间也会按实际剩余时长计算。同一时间只能开启一个活动。")
	var active: Dictionary = service.promotion_definition()
	_line(service.promotion_label())
	for key in service.PROMOTIONS:
		var promotion: Dictionary = service.PROMOTIONS[key]
		var node := _action("%s · %d 金币" % [promotion["label"], int(promotion["cost"])], func() -> void:
			if service.start_promotion(key):
				notice.emit("宣传活动已开始")
				economy_changed.emit()
				refresh()
				show_promotions(), "CafePromo_%s" % key)
		node.disabled = not active.is_empty() or service.store.coins < int(promotion["cost"])

func show_report() -> void:
	_open("猫咖营业报告")
	var daily: Dictionary = service.daily
	_line("今日经营", "#73836a")
	_line("到店 %d 人 · 接待 %d 人 · 离开 %d 人\n菜单收入 %d 金币\n小费 %d 金币\n累计营业收入 %d 金币\n当前满意度 %d%%\n待收取 %d 金币" % [
		int(daily["visitors"]), int(daily["served"]), int(daily["lost"]), int(daily["sales"]),
		int(daily["tips"]), int(daily["income"]), int(service.store.cafe_operation["satisfaction"]), int(service.store.cafe_pending)])
	var report: Dictionary = service.store.cafe_operation["last_report"]
	if report.is_empty():
		_line("暂无离线记录。下次回来时，会按相同的客流和消费规则结算。")
	else:
		_line("上次离线经营", "#73836a")
		var income := int(report.get("income", 0))
		var tips := int(report.get("tips", 0))
		_line("离线 %d 分钟 · 接待 %d 人\n菜单收入 %d 金币 · 小费 %d 金币\n新增收益 %d 金币" % [
			int(report.get("seconds", 0)) / 60, int(report.get("served", 0)), int(report.get("sales", income - tips)), tips, income])
		if report.has("satisfaction_before") and report.has("satisfaction_after"):
			_line("满意度 %d%% → %d%%" % [int(report.satisfaction_before), int(report.satisfaction_after)])
		if bool(report.get("capped", false)):
			_line("离线超过 12 小时，收益已按 12 小时封顶。")
	_line("家具效果", "#73836a")
	_line("咖啡桌：提高客流与消费\n猫爬架：提高猫咪互动评价\n猫窝：加快疲劳恢复\n窗台：吸引拍照客人\n绿植：提高客流与环境评价")
