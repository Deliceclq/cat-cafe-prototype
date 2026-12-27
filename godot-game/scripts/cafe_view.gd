extends Control

signal notice(message: String)
signal economy_changed

const SceneView = preload("res://scripts/cafe_scene.gd")
const Customer = preload("res://scripts/cafe_customer.gd")
const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
var service
var balance_label: Label
var modal_icon: TextureRect
var modal_scroll: ScrollContainer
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
	position = Vector2.ZERO
	size = Vector2(720, 1280)
	_plate(Rect2(Vector2.ZERO, size), Flat.PAPER)
	_art(Flat.icon("underline"), Rect2(235, 4, 250, 180))
	var title := label("猫咖营业", Vector2(222, 22), Vector2(276, 78), 43)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", Flat.display_font())
	_art(Flat.icon("coin"), Rect2(517, 36, 58, 58))
	balance_label = label("", Vector2(578, 28), Vector2(128, 74), 28)
	_build_controls()
	scene_view = SceneView.new()
	scene_view.name = "CafeScene"
	scene_view.service = service
	scene_view.position = Vector2(20, 346)
	scene_view.size = Vector2(680, 600)
	scene_view.cat_selected.connect(show_cat)
	scene_view.guest_selected.connect(show_guest)
	add_child(scene_view)
	shift_message = label("", Vector2(62, 744), Vector2(596, 52), 22)
	shift_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shift_message.add_theme_stylebox_override("normal", Flat.box(Flat.PAPER, 26))
	shift_button = control_button("", Vector2(144, 808), Vector2(432, 76), _quick_shift, Flat.YELLOW)
	shift_button.name = "CafeQuickShift"
	_build_footer()
	_build_modal()
	refresh()
	if auto_show_report and bool(service.store.cafe_operation.get("report_unread", false)) and not service.active_cats().is_empty():
		show_report()
		service.store.cafe_operation["report_unread"] = false
		service.store.save_game()

func _build_controls() -> void:
	_art(Flat.icon("to_cafe"), Rect2(24, 112, 64, 64))
	status_label = label("猫咖准备中", Vector2(98, 111), Vector2(436, 66), 24)
	toggle_button = control_button("营业中", Vector2(548, 110), Vector2(148, 66), func() -> void:
		var opened: bool = service.toggle_open()
		notice.emit("开始接待客人" if opened else "暂停迎客，店内客人会完成消费后离场")
		economy_changed.emit()
		refresh(), Flat.MINT)
	toggle_button.name = "CafeToggle"
	menu_select = OptionButton.new()
	menu_select.name = "CafeMenu"
	menu_select.position = Vector2(24, 190)
	menu_select.size = Vector2(222, 64)
	for key in service.MENUS:
		menu_select.add_item(String(service.MENUS[key]["label"]))
	add_child(menu_select)
	menu_select.item_selected.connect(func(index: int) -> void:
		var key: String = service.MENUS.keys()[index]
		service.set_menu(key)
		notice.emit(service.MENUS[key]["description"])
		refresh())
	_style_menu()
	promotion_button = control_button("宣传活动", Vector2(258, 190), Vector2(244, 64), show_promotions)
	promotion_button.name = "CafePromotion"
	_button_icon(promotion_button, Flat.icon("promo"), 48)
	var report_button := control_button("营业报告", Vector2(514, 190), Vector2(182, 64), show_report)
	report_button.name = "CafeReport"
	_button_icon(report_button, Flat.icon("report"), 48)
	var keys := ["visitors", "served", "satisfaction", "tips"]
	var titles := ["今日到店", "完成接待", "满意度", "今日小费"]
	for index in 4:
		var x := 18 + index * 171
		if index > 0:
			_plate(Rect2(x, 278, 2, 43), "e5d9c6")
		var title := label(titles[index], Vector2(x, 261), Vector2(171, 32), 20, Flat.MUTED)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var value := label("", Vector2(x, 290), Vector2(171, 45), 31)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stat_labels[keys[index]] = value

func _build_footer() -> void:
	_art(Flat.icon("income"), Rect2(32, 964, 87, 87))
	pending_label = label("", Vector2(136, 966), Vector2(308, 80), 28)
	collect_button = control_button("收取金币", Vector2(460, 965), Vector2(234, 82), func() -> void:
		var amount: int = service.store.collect_income()
		notice.emit("收取了 %d 金币" % amount if amount > 0 else "还没有可收取的收益")
		economy_changed.emit()
		refresh(), Flat.YELLOW)
	collect_button.name = "CafeCollect"
	collect_button.add_theme_font_size_override("font_size", 29)
	_plate(Rect2(0, 1068, 720, 212), Flat.SOFT, 42)
	_plate(Rect2(0, 1238, 720, 42), Flat.SOFT)
	_art(Flat.icon("shift"), Rect2(29, 1073, 58, 58))
	roster_title = label("", Vector2(94, 1078), Vector2(604, 50), 22)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(24, 1138)
	scroll.size = Vector2(672, 116)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(scroll)
	roster = HBoxContainer.new()
	roster.add_theme_constant_override("separation", 12)
	scroll.add_child(roster)

func _process(delta: float) -> void:
	poll += delta
	if poll >= .25 and is_visible_in_tree():
		poll = 0.0
		refresh()

func _style_menu() -> void:
	Flat.skin(menu_select, Flat.SOFT, 23)
	menu_select.add_theme_color_override("font_hover_color", Color(Flat.INK))
	menu_select.add_theme_color_override("font_focus_color", Color(Flat.INK))
	menu_select.add_theme_constant_override("modulate_arrow", 1)
	# OptionButton manages its own item icons, so keep the menu badge separate.
	menu_select.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_art(Flat.icon("menu"), Rect2(35, 197, 50, 50))
	var popup := menu_select.get_popup()
	var panel := Flat.box(Flat.PAPER, 24, "eadfc9", 2)
	panel.set_content_margin_all(16)
	popup.add_theme_stylebox_override("panel", panel)
	popup.add_theme_stylebox_override("hover", Flat.box(Flat.MINT, 18))
	popup.add_theme_constant_override("v_separation", 32)
	popup.add_theme_font_override("font", Flat.font())
	popup.add_theme_font_size_override("font_size", 24)
	popup.add_theme_color_override("font_color", Color(Flat.INK))
	popup.add_theme_color_override("font_hover_color", Color(Flat.INK))

func _plate(area: Rect2, fill: String, radius := 0) -> void:
	var node := Panel.new()
	node.position = area.position
	node.size = area.size
	node.mouse_filter = MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", Flat.box(fill, radius))
	add_child(node)

func _art(texture: Texture2D, area: Rect2) -> void:
	var node := TextureRect.new()
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.texture = texture
	node.position = area.position
	node.size = area.size
	node.mouse_filter = MOUSE_FILTER_IGNORE
	node.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(node)

func _portrait(cat: Dictionary) -> Texture2D:
	var art := AtlasTexture.new()
	art.atlas = Roster.SHEET
	art.region = Roster.REGIONS[Roster.coat_for(cat)]
	art.filter_clip = true
	return art

func _button_icon(button: Button, texture: Texture2D, width: int) -> void:
	button.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	button.icon = texture
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", width)
	button.add_theme_constant_override("h_separation", 6)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT

func label(text: String, position: Vector2, dimensions: Vector2, font_size := 22, color := Flat.INK) -> Label:
	var node := Label.new()
	node.text = text
	node.position = position
	node.size = dimensions
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.clip_text = true
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.add_theme_font_override("font", Flat.font())
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", Color(color))
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node

func control_button(text: String, position: Vector2, dimensions: Vector2, action: Callable, fill := Flat.SOFT) -> Button:
	var node := Button.new()
	node.text = text
	node.position = position
	node.size = dimensions
	node.clip_text = true
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	Flat.skin(node, fill, 23, int(dimensions.y * .5))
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
	balance_label.text = str(service.store.coins)
	balance_label.add_theme_font_size_override("font_size", 22 if balance_label.text.length() > 7 else 28)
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
			node.text = "%s\n%s" % [cat.name, cat.quality] if not cat.is_empty() else "安排猫咪"
			node.custom_minimum_size = Vector2(216, 102)
			node.mouse_filter = MOUSE_FILTER_PASS
			node.clip_text = true
			node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			Flat.skin(node, Flat.PAPER, 22, 42)
			_button_icon(node, _portrait(cat) if not cat.is_empty() else Flat.icon("plus"), 84 if not cat.is_empty() else 48)
			if not cat.is_empty():
				Roster.tint_button_icon(node, cat)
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
	modal.position = Vector2(0, 106)
	modal.size = Vector2(720, 1174)
	var paper := Flat.box(Flat.PAPER, 0)
	paper.set_content_margin_all(36)
	paper.content_margin_top = 12
	modal.add_theme_stylebox_override("panel", paper)
	modal.visible = false
	modal.z_index = 30
	add_child(modal)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	modal.add_child(column)
	var header := TextureRect.new()
	header.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	header.texture = Flat.banner(3)
	header.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	header.custom_minimum_size.y = 158
	column.add_child(header)
	modal_icon = TextureRect.new()
	modal_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	modal_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	modal_icon.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	modal_icon.position = Vector2(22, 39)
	modal_icon.size = Vector2(92, 92)
	header.add_child(modal_icon)
	modal_title = Label.new()
	modal_title.clip_text = true
	modal_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	modal_title.position = Vector2(118, 44)
	modal_title.size = Vector2(364, 72)
	modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	modal_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	modal_title.add_theme_font_override("font", Flat.display_font())
	modal_title.add_theme_font_size_override("font_size", 36)
	modal_title.add_theme_color_override("font_color", Color(Flat.INK))
	header.add_child(modal_title)
	modal_scroll = ScrollContainer.new()
	modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(modal_scroll)
	modal_content = VBoxContainer.new()
	modal_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_content.add_theme_constant_override("separation", 18)
	modal_scroll.add_child(modal_content)
	var close := Button.new()
	close.name = "CafeModalClose"
	close.text = "返回猫咖"
	close.custom_minimum_size.y = 84
	Flat.skin(close, Flat.INK, 27, 42, Flat.PAPER)
	close.pressed.connect(modal.hide)
	column.add_child(close)

func _open(title: String, texture: Texture2D) -> void:
	for child in modal_content.get_children():
		modal_content.remove_child(child)
		child.queue_free()
	modal_title.text = title
	modal_title.add_theme_font_size_override("font_size", 28 if title.length() > 10 else 36)
	modal_icon.texture = texture
	modal_icon.self_modulate = Color.WHITE
	modal_scroll.scroll_vertical = 0
	modal.show()

func _line(text: String, color := Flat.MUTED) -> Label:
	var node := Label.new()
	node.text = text
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_override("font", Flat.font())
	node.add_theme_font_size_override("font_size", 23)
	node.add_theme_constant_override("line_spacing", 6)
	node.add_theme_color_override("font_color", Color(color))
	modal_content.add_child(node)
	return node

func _section(text: String) -> void:
	var title := _line(text, Flat.INK)
	title.add_theme_font_size_override("font_size", 26)
	var style := Flat.box(Flat.SOFT, 26)
	style.set_content_margin_all(10)
	style.content_margin_left = 22
	title.add_theme_stylebox_override("normal", style)

func _action(text: String, action: Callable, node_name: String, fill := Flat.MINT) -> Button:
	var node := Button.new()
	node.name = node_name
	node.text = text
	node.custom_minimum_size.y = 86
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Flat.skin(node, fill, 24, 40)
	node.pressed.connect(action)
	modal_content.add_child(node)
	return node

func show_assignment(slot: int) -> void:
	_open("安排营业猫咪", Flat.icon("shift"))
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
		_button_icon(node, _portrait(cat), 76)
		Roster.tint_button_icon(node, cat)
		node.disabled = slot < 0 or (not reason.is_empty() and not treat)

func show_cat(id: int) -> void:
	var cat: Dictionary = service.store.get_cat(id)
	if cat.is_empty():
		return
	_open("%s · 营业猫咪" % cat["name"], _portrait(cat))
	modal_icon.self_modulate = Roster.tint_for(cat)
	_section("%s   ·   %s" % [cat.breed, cat.quality])
	_line("健康   %d      心情   %d      饱腹   %d\n亲密度   %d      疲劳   %d      房间清洁   %d" % [
		int(cat["health"]), int(cat["mood"]), int(cat["satiety"]), int(cat["bond"]),
		int(cat.get("cafe_fatigue", 0)), service.store.room_cleanliness], Flat.INK)
	_line("猫窝越舒适，疲劳恢复越快。猫爬架提高互动评价，窗台吸引拍照客人，绿植改善满意度。")
	if bool(cat.get("at_cafe", false)):
		var feed := _action("喂食 · 消耗 1 份猫粮", func() -> void:
			if service.store.feed(id):
				economy_changed.emit()
				show_cat(id), "CafeFeed", Flat.YELLOW)
		_button_icon(feed, Flat.icon("bowl"), 60)
		feed.disabled = service.store.food_stock < 1 or int(cat.satiety) >= 100
		if service.store.room_cleanliness < 20:
			var cost: int = service.store.cleaning_cost()
			var clean := _action("清洁房间 · %d 金币" % cost, func() -> void:
				if service.store.clean_room():
					economy_changed.emit()
					show_cat(id), "CafeClean")
			_button_icon(clean, Flat.icon("clean"), 60)
			clean.disabled = service.store.coins < cost
		_action("撤下猫咖", func() -> void:
			var slot: int = service.store.cafe_slots.find(id)
			if slot >= 0:
				service.store.remove_from_cafe(slot)
			service.refresh_configuration()
			modal.hide()
			economy_changed.emit()
			refresh(), "CafeRemoveCat", "ffd8c9")

func show_guest(id: int) -> void:
	for customer in service.customers:
		if int(customer["id"]) != id:
			continue
		_open(String(customer["name"]), Flat.icon("to_cafe"))
		_section(Customer.STATE_LABELS[customer["state"]])
		_line("等待时间   %d 秒\n本次菜单   %s" % [int(customer["waited"]),
			service.MENUS[customer["menu"]]["label"]], Flat.INK)
		_line("客人会自行找座位、和猫咪互动、享用甜点并到收银台结账。")
		return

func show_promotions() -> void:
	_open("猫咖宣传", Flat.icon("promo"))
	_line("每次活动持续 10 分钟，离线期间按剩余时长计算。同一时间只能开启一个活动。")
	var active: Dictionary = service.promotion_definition()
	if not active.is_empty():
		_section(service.promotion_label())
	for key in service.PROMOTIONS:
		var promotion: Dictionary = service.PROMOTIONS[key]
		_line("客流 +%d%%    ·    评价 +%d" % [roundi((float(promotion.demand) - 1.0) * 100), int(promotion.satisfaction)], Flat.INK)
		var node := _action("%s · %d 金币" % [promotion["label"], int(promotion["cost"])], func() -> void:
			if service.start_promotion(key):
				notice.emit("宣传活动已开始")
				economy_changed.emit()
				refresh()
				show_promotions(), "CafePromo_%s" % key)
		node.disabled = not active.is_empty() or service.store.coins < int(promotion["cost"])

func show_report() -> void:
	_open("猫咖营业报告", Flat.icon("report"))
	var daily: Dictionary = service.daily
	_section("今日经营    ·    收入 %d 金币" % int(daily.income))
	_line("到店 %d 人    接待 %d 人    离开 %d 人\n菜单收入 %d 金币    小费 %d 金币\n满意度 %d%%    待收取 %d 金币" % [
		int(daily["visitors"]), int(daily["served"]), int(daily["lost"]), int(daily["sales"]),
		int(daily["tips"]), int(service.store.cafe_operation["satisfaction"]), int(service.store.cafe_pending)], Flat.INK)
	var report: Dictionary = service.store.cafe_operation["last_report"]
	if report.is_empty():
		_line("暂无离线记录。下次回来时，会按相同的客流和消费规则结算。")
	else:
		_section("上次离线经营")
		var income := int(report.get("income", 0))
		var tips := int(report.get("tips", 0))
		_line("离线 %d 分钟 · 接待 %d 人\n菜单收入 %d 金币 · 小费 %d 金币\n新增收益 %d 金币" % [
			int(report.get("seconds", 0)) / 60, int(report.get("served", 0)), int(report.get("sales", income - tips)), tips, income])
		if report.has("satisfaction_before") and report.has("satisfaction_after"):
			_line("满意度 %d%% → %d%%" % [int(report.satisfaction_before), int(report.satisfaction_after)])
		if bool(report.get("capped", false)):
			_line("离线超过 12 小时，收益已按 12 小时封顶。")
	_section("家具效果")
	_line("咖啡桌   提高客流与消费\n猫爬架   提高猫咪互动评价\n猫窝       加快疲劳恢复\n窗台       吸引拍照客人\n绿植       提高客流与环境评价")
