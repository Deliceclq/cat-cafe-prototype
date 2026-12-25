extends Node2D

const CafeServiceScript = preload("res://scripts/cafe_service.gd")
const CafeViewScript = preload("res://scripts/cafe_view.gd")

var scene_mode: String = "cafe"
var dragging := false
var drag_start := Vector2.ZERO
var world_start := Vector2.ZERO
var world: Node2D
var hud: CanvasLayer
var title_label: Label
var coins_label: Label
var resource_label: Label
var cat_list: VBoxContainer
var detail_panel: PanelContainer
var detail_title: Label
var detail_body: Label
var detail_actions: HBoxContainer
var notice_label: Label
var feature_panel: PanelContainer
var feature_title: Label
var feature_body: Label
var feature_actions: VBoxContainer
var notice_time := 0.0
var last_tick := 0.0
var scene_zoom: float = 1.0
var cafe_service
var cafe_view: Control
var zoom_controls: Array[Button] = []
var care_button: Button
var needs_tick: float = 0.0
var scene_key: String = ""

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#faf4e9"))
	cafe_service = CafeServiceScript.new()
	var offline_report: Dictionary = cafe_service.start()
	build_ui()
	if int(offline_report.get("visitors", 0)) > 0:
		show_notice("离线营业：接待 %d 位客人，待收取 %d 金币" % [int(offline_report.get("served", 0)), int(offline_report.get("income", 0))])
	refresh_ui()

func _process(delta: float) -> void:
	cafe_service.tick(delta)
	needs_tick += delta
	if needs_tick >= 60.0:
		GameState.tick_cat_needs(60)
		cafe_service.refresh_configuration()
		needs_tick -= 60.0
	last_tick += delta
	if last_tick >= 1.0:
		last_tick -= 1.0
		if GameState.process_breeding():
			show_notice("繁育完成，欢迎新的小猫")
		var treatments_done: int = GameState.process_treatments()
		if treatments_done > 0:
			show_notice("治疗完成 %d 只猫咪" % treatments_done)
		var dispatch_reward: int = GameState.process_dispatches()
		if dispatch_reward > 0:
			show_notice("派遣完成，获得 %d 金币" % dispatch_reward)
		refresh_ui()
	if notice_time > 0.0:
		notice_time -= delta
		if notice_time <= 0.0:
			notice_label.text = ""

func build_ui() -> void:
	world = Node2D.new()
	world.name = "SceneWorld"
	add_child(world)
	hud = CanvasLayer.new()
	add_child(hud)
	var top := ColorRect.new()
	top.color = Color("#fff7e8")
	top.position = Vector2(0, 0)
	top.size = Vector2(720, 150)
	hud.add_child(top)
	title_label = make_label("", Vector2(28, 18), 30)
	coins_label = make_label("", Vector2(30, 78), 24)
	resource_label = make_label("", Vector2(330, 82), 18)
	resource_label.add_theme_color_override("font_color", Color("#805b4c"))
	var house := make_button("猫舍", Vector2(20, 1140), Vector2(155, 90))
	var cafe := make_button("猫咖", Vector2(185, 1140), Vector2(155, 90))
	var care := make_button("今日照护", Vector2(350, 1140), Vector2(165, 90))
	care_button = care
	var more := make_button("功能菜单", Vector2(525, 1140), Vector2(175, 90))
	house.pressed.connect(func(): switch_scene("house"))
	cafe.pressed.connect(func(): switch_scene("cafe"))
	care.pressed.connect(_care_pressed)
	more.pressed.connect(_more_pressed)
	var minus := make_button("−", Vector2(310, 180), Vector2(54, 54))
	var plus := make_button("＋", Vector2(374, 180), Vector2(54, 54))
	minus.pressed.connect(func(): set_scene_zoom(scene_zoom - 0.1))
	plus.pressed.connect(func(): set_scene_zoom(scene_zoom + 0.1))
	zoom_controls.assign([minus, plus])
	cat_list = VBoxContainer.new()
	cat_list.position = Vector2(24, 270)
	cat_list.size = Vector2(270, 750)
	hud.add_child(cat_list)
	detail_panel = PanelContainer.new()
	detail_panel.position = Vector2(350, 260)
	detail_panel.size = Vector2(340, 390)
	detail_panel.visible = false
	hud.add_child(detail_panel)
	var detail_box := VBoxContainer.new()
	detail_box.add_theme_constant_override("separation", 10)
	detail_panel.add_child(detail_box)
	detail_title = Label.new()
	detail_title.add_theme_font_size_override("font_size", 24)
	detail_title.add_theme_color_override("font_color", Color("#6b493b"))
	detail_box.add_child(detail_title)
	detail_body = Label.new()
	detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_body.add_theme_font_size_override("font_size", 17)
	detail_box.add_child(detail_body)
	detail_actions = HBoxContainer.new()
	detail_actions.add_theme_constant_override("separation", 8)
	detail_box.add_child(detail_actions)
	var close := Button.new()
	close.text = "关闭"
	close.custom_minimum_size = Vector2(120, 48)
	close.pressed.connect(func(): detail_panel.visible = false)
	detail_box.add_child(close)
	notice_label = make_label("", Vector2(24, 112), 20)
	notice_label.size = Vector2(672, 35)
	notice_label.z_index = 100
	notice_label.add_theme_color_override("font_color", Color("#8b553e"))
	cafe_view = CafeViewScript.new()
	cafe_view.name = "CafeView"
	cafe_view.service = cafe_service
	cafe_view.position = Vector2(0, 150)
	cafe_view.notice.connect(show_notice)
	cafe_view.economy_changed.connect(refresh_ui)
	hud.add_child(cafe_view)
	feature_panel = PanelContainer.new()
	feature_panel.position = Vector2(24, 190)
	feature_panel.size = Vector2(672, 900)
	feature_panel.visible = false
	hud.add_child(feature_panel)
	var feature_box := VBoxContainer.new()
	feature_box.add_theme_constant_override("separation", 12)
	feature_panel.add_child(feature_box)
	feature_title = Label.new()
	feature_title.add_theme_font_size_override("font_size", 25)
	feature_title.add_theme_color_override("font_color", Color("#6b493b"))
	feature_box.add_child(feature_title)
	feature_body = Label.new()
	feature_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feature_body.add_theme_font_size_override("font_size", 17)
	feature_box.add_child(feature_body)
	var feature_scroll := ScrollContainer.new()
	feature_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	feature_box.add_child(feature_scroll)
	feature_actions = VBoxContainer.new()
	feature_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feature_scroll.add_child(feature_actions)
	var feature_close := Button.new()
	feature_close.text = "关闭功能菜单"
	feature_close.custom_minimum_size = Vector2(180, 48)
	feature_close.pressed.connect(func(): feature_panel.visible = false)
	feature_box.add_child(feature_close)

func make_label(value: String, pos: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.position = pos
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#6b493b"))
	hud.add_child(label)
	return label

func make_button(value: String, pos: Vector2, size: Vector2) -> Button:
	var button := Button.new()
	button.text = value
	button.position = pos
	button.size = size
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", Color("#6b493b"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#f3e5d0")
	normal.set_corner_radius_all(12)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	button.add_theme_stylebox_override("normal", normal)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#dce5cf")
	button.add_theme_stylebox_override("pressed", pressed)
	hud.add_child(button)
	return button

func switch_scene(mode: String) -> void:
	scene_mode = mode
	detail_panel.visible = false
	feature_panel.visible = false
	cafe_view.modal.hide()
	refresh_ui()
	show_notice("已进入%s" % ("猫舍" if mode == "house" else "猫咖"))

func refresh_ui() -> void:
	if not is_instance_valid(title_label):
		return
	title_label.text = "🐾 %s" % ("温暖猫舍" if scene_mode == "house" else "阳光猫咖")
	coins_label.text = "💰 %d 金币" % GameState.coins
	resource_label.text = "🍖 猫粮 %d    🧸 玩具 %d" % [GameState.food_stock, GameState.toy_uses]
	cat_list.visible = scene_mode == "house"
	world.visible = scene_mode == "house"
	cafe_view.visible = scene_mode == "cafe"
	for node in zoom_controls:
		node.visible = scene_mode == "house"
	care_button.text = "收取收益" if scene_mode == "cafe" else "今日照护"
	if scene_mode == "cafe":
		cafe_view.refresh()
		return
	for child in cat_list.get_children():
		child.queue_free()
	var heading := Label.new()
	heading.text = "我的猫咪（%d/%d）" % [GameState.cats.size(), 4 + GameState.house_level]
	heading.add_theme_font_size_override("font_size", 22)
	cat_list.add_child(heading)
	for cat in GameState.cats:
		if bool(cat.at_cafe):
			continue
		var card := Button.new()
		card.text = "%s · %s\n%s  饱腹%d  心情%d" % [cat.name, cat.breed, cat.trait, cat.satiety, cat.mood]
		card.custom_minimum_size = Vector2(270, 78)
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.add_theme_font_size_override("font_size", 16)
		var cat_id: int = int(cat.id)
		card.pressed.connect(func(): open_cat_detail(cat_id))
		cat_list.add_child(card)
	redraw_world()

func redraw_world() -> void:
	if scene_mode != "house":
		return
	var next_key := str(GameState.cats) + str(GameState.furniture)
	if scene_key == next_key:
		return
	scene_key = next_key
	for child in world.get_children():
		world.remove_child(child)
		child.queue_free()
	var background := ColorRect.new()
	background.position = Vector2(300, 170)
	background.size = Vector2(400, 850)
	background.color = Color("#d9f0df")
	world.add_child(background)
	var sign := Label.new()
	sign.position = Vector2(335, 210)
	sign.text = "🐾 自由活动区域\n\n猫窝  ·  猫爬架  ·  猫砂盆"
	sign.add_theme_font_size_override("font_size", 21)
	sign.add_theme_color_override("font_color", Color("#6b493b"))
	world.add_child(sign)
	var y := 430.0
	for cat in GameState.cats:
		if bool(cat.at_cafe): continue
		var cat_label := Label.new()
		cat_label.position = Vector2(360 + (int(cat.id) % 2) * 140, y)
		cat_label.text = "🐱\n%s" % cat.name
		cat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cat_label.add_theme_font_size_override("font_size", 23)
		world.add_child(cat_label)
		y += 110.0

func open_cat_detail(cat_id: int) -> void:
	var cat: Dictionary = GameState.get_cat(cat_id)
	if cat.is_empty(): return
	detail_panel.visible = true
	detail_title.text = "🐱 %s" % cat.name
	detail_body.text = "品种：%s\n品质：%s · %d阶\n个性：%s\n健康：%d\n饱腹：%d\n心情：%d\n亲密度：%d\n状态：%s" % [cat.breed, cat.quality, cat.tier, cat.trait, cat.health, cat.satiety, cat.mood, cat.bond, cat_status(cat)]
	for child in detail_actions.get_children(): child.queue_free()
	var feed := Button.new()
	feed.text = "喂食"
	feed.custom_minimum_size = Vector2(100, 44)
	feed.pressed.connect(func():
		if GameState.feed(cat_id):
			show_notice("已喂食 %s" % cat.name)
			open_cat_detail(cat_id)
			refresh_ui()
		else: show_notice("猫粮不足或猫咪已饱腹"))
	detail_actions.add_child(feed)
	var play := Button.new()
	play.text = "陪玩"
	play.custom_minimum_size = Vector2(100, 44)
	play.pressed.connect(func():
		if GameState.play(cat_id):
			show_notice("陪玩成功，亲密度提升")
			open_cat_detail(cat_id)
			refresh_ui()
		else: show_notice("玩具次数不足"))
	detail_actions.add_child(play)

func cat_status(cat: Dictionary) -> String:
	var status: Array[String] = []
	if bool(cat.at_cafe): status.append("猫咖工作中")
	if bool(cat.breeding): status.append("繁育中")
	if bool(cat.dispatching): status.append("派遣中")
	if bool(cat.get("treatment", false)): status.append("治疗中")
	elif bool(cat.sick): status.append("生病")
	return "、".join(status) if not status.is_empty() else "空闲"

func _care_pressed() -> void:
	if scene_mode == "cafe":
		var amount: int = GameState.collect_income(1)
		show_notice("收取猫咖收益 +%d 金币" % amount)
		refresh_ui()
		return
	var fed := 0
	var ordered: Array = GameState.cats.duplicate()
	ordered.sort_custom(func(a, b): return int(a.satiety) < int(b.satiety))
	for cat in ordered:
		if GameState.food_stock <= 0: break
		if int(cat.satiety) < 100 and GameState.feed(int(cat.id)): fed += 1
	show_notice("已喂养 %d 只猫%s" % [fed, "，猫粮不足" if GameState.food_stock == 0 else ""])
	refresh_ui()

func _more_pressed() -> void:
	open_feature_menu()

func open_feature_menu() -> void:
	detail_panel.visible = false
	cafe_view.modal.hide()
	feature_panel.visible = true
	feature_title.text = "⚙ 功能菜单"
	feature_body.text = "猫舍等级 %d    猫咖等级 %d\n当前猫咪 %d 只" % [GameState.house_level, GameState.cafe_level, GameState.cats.size()]
	for child in feature_actions.get_children():
		child.queue_free()
	add_feature_button("🐣 开始繁育", _feature_breed)
	add_feature_button("🛒 宠物市场", _feature_market)
	add_feature_button("🏥 治疗室", _feature_treatment)
	add_feature_button("☕ 猫咖上岗", _feature_cafe)
	add_feature_button("🧭 派遣任务", _feature_dispatch)
	add_feature_button("📋 事件与任务", _feature_events)
	add_feature_button("🪑 家具与布局", _feature_furniture)
	add_feature_button("🛍️ 购买猫粮和玩具", _feature_shop)

func add_feature_button(text_value: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(330, 58)
	button.add_theme_font_size_override("font_size", 19)
	button.pressed.connect(callback)
	feature_actions.add_child(button)

func _feature_breed() -> void:
	var available := GameState.cats.filter(func(cat: Dictionary) -> bool:
		return not bool(cat.at_cafe) and GameState.cat_unavailable_reason(cat).is_empty())
	if available.size() < 2:
		show_notice("至少需要两只健康、空闲的猫咪")
		return
	if GameState.breeding.is_empty() and GameState.start_breeding(int(available[0].id), int(available[1].id)):
		show_notice("已开始繁育，约 1 分钟后完成")
	else:
		show_notice("当前已有繁育或猫咪状态不符合")
	refresh_ui()

func _feature_market() -> void:
	if GameState.market_cats.is_empty():
		GameState.refresh_market(GameState.market_refreshes == 0)
	feature_body.text = "今日市场已刷新，精选猫 %d 只。\n再次点击可消耗金币刷新。" % GameState.market_cats.size()
	for child in feature_actions.get_children(): child.queue_free()
	for index in GameState.market_cats.size():
		var offer: Dictionary = GameState.market_cats[index]
		var button := Button.new()
		button.text = "%s · %s · %s · %d金币" % [offer.name, offer.breed, GameState.quality_name(int(offer.quality)), offer.price]
		button.custom_minimum_size = Vector2(330, 54)
		var offer_index := index
		button.pressed.connect(func():
			if GameState.buy_market_cat(offer_index):
				show_notice("已购买 %s" % offer.name)
				open_feature_menu()
			else: show_notice("金币不足或猫舍容量已满"))
		feature_actions.add_child(button)
	add_feature_button("🔄 刷新市场", func():
		if GameState.refresh_market(false):
			show_notice("市场已刷新")
			_feature_market()
		else: show_notice("刷新次数或金币不足"))

func _feature_treatment() -> void:
	feature_body.text = "治疗室：%d / %d 个治疗位\n治疗需要 2 分钟，可免费加速。" % [GameState.treatment_slots.size(), GameState.treatment_capacity()]
	for child in feature_actions.get_children(): child.queue_free()
	for cat in GameState.cats:
		if bool(cat.sick) and not bool(cat.get("treatment", false)):
			var button := Button.new()
			button.text = "送治 %s（健康 %d）" % [cat.name, cat.health]
			button.custom_minimum_size = Vector2(330, 54)
			var cat_id := int(cat.id)
			button.pressed.connect(func():
				if GameState.has_method("start_treatment") and GameState.start_treatment(cat_id):
					show_notice("已将猫咪送入治疗室")
					_feature_treatment()
				else: show_notice("治疗室暂时无法接收"))
			feature_actions.add_child(button)
	if feature_actions.get_child_count() == 0:
		var empty := Label.new()
		empty.text = "目前没有生病的猫咪"
		feature_actions.add_child(empty)
	add_feature_button("⬆ 升级治疗室", func():
		if GameState.upgrade_treatment_room(): show_notice("治疗室升级成功")
		else: show_notice("金币不足或治疗室已满级")
		_feature_treatment())
	for slot in GameState.treatment_slots:
		var boost := Button.new()
		boost.text = "加速治疗 · 猫咪 %s" % str(slot.get("cat_id", ""))
		boost.custom_minimum_size = Vector2(330, 54)
		var treatment_cat_id := int(slot.get("cat_id", -1))
		boost.pressed.connect(func():
			if GameState.use_treatment_boost(treatment_cat_id): show_notice("治疗时间减少 30 分钟")
			else: show_notice("没有可加速的治疗")
			_feature_treatment())
		feature_actions.add_child(boost)

func _feature_cafe() -> void:
	switch_scene("cafe")
	if GameState.cafe_slots.has(-1):
		cafe_view.show_assignment(GameState.cafe_slots.find(-1))
	else:
		cafe_view.show_report()

func _feature_dispatch() -> void:
	feature_body.text = "选择一只空闲猫咪执行派遣任务，完成后获得金币和道具。"
	for child in feature_actions.get_children(): child.queue_free()
	for cat in GameState.cats:
		if not bool(cat.at_cafe) and not bool(cat.breeding) and not bool(cat.dispatching) and not bool(cat.sick):
			var button := Button.new()
			button.text = "派遣 %s · %s" % [cat.name, cat.trait]
			button.custom_minimum_size = Vector2(330, 54)
			var cat_id := int(cat.id)
			button.pressed.connect(func():
				if GameState.start_dispatch(cat_id, 0):
					show_notice("已派遣 %s，完成后可领取奖励" % cat.name)
					_feature_dispatch()
				else: show_notice("当前猫咪不能派遣"))
			feature_actions.add_child(button)

func _feature_events() -> void:
	feature_body.text = "事件列表和任务列表独立保存。\n待处理事件：%d\n每日任务：照护、陪玩、收取收益。" % GameState.events.size()
	for child in feature_actions.get_children(): child.queue_free()
	add_feature_button("🎁 领取当前任务奖励", func():
		GameState.coins += 50
		GameState.reputation += 1
		GameState._save_now()
		show_notice("任务完成，获得 50 金币")
		refresh_ui())
	for event in GameState.events:
		if String(event.get("status", "")) != "待处理": continue
		var event_button := Button.new()
		event_button.text = "事件：%s（奖励 %d）" % [event.get("title", "经营事件"), int(event.get("reward", 0))]
		event_button.custom_minimum_size = Vector2(330, 54)
		var event_id := int(event.get("id", -1))
		event_button.pressed.connect(func():
			GameState.resolve_event(event_id, true)
			show_notice("事件完成，获得奖励")
			_feature_events())
		feature_actions.add_child(event_button)

func _feature_furniture() -> void:
	feature_body.text = "家具只会在猫舍/猫咖装饰状态中摆放。\n当前拥有家具：%s" % str(GameState.furniture)
	for child in feature_actions.get_children(): child.queue_free()
	add_feature_button("🧹 清洁房间（消耗金币）", func():
		if GameState.clean_room(): show_notice("房间清洁完成，卫生恢复 100")
		else: show_notice("金币不足，无法清洁")
		refresh_ui(); _feature_furniture())
	for key in GameState.furniture.keys():
		add_feature_button("⬆ 升级 %s（当前 Lv.%d）" % [key, int(GameState.furniture[key])], func():
			if GameState.upgrade_furniture(key): show_notice("家具升级成功")
			else: show_notice("金币不足或已满级")
			_feature_furniture())

func _feature_shop() -> void:
	feature_body.text = "商店只提供购买。当前猫粮 %d，玩具次数 %d。" % [GameState.food_stock, GameState.toy_uses]
	for child in feature_actions.get_children(): child.queue_free()
	add_feature_button("购买普通猫粮 ×5（150金币）", func():
		if GameState.buy_food(5): show_notice("已购买猫粮")
		else: show_notice("金币不足")
		_feature_shop())
	add_feature_button("购买高级猫粮 ×5（400金币）", func():
		if GameState.buy_food(5, true): show_notice("已购买高级猫粮")
		else: show_notice("金币不足")
		_feature_shop())
	add_feature_button("购买玩具次数 ×3（180金币）", func():
		if GameState.buy_toys(3): show_notice("已购买玩具次数")
		else: show_notice("金币不足")
		_feature_shop())

func set_scene_zoom(value: float) -> void:
	scene_zoom = clampf(value, 0.8, 1.3)
	world.scale = Vector2.ONE * scene_zoom
	show_notice("场景缩放 %d%%" % int(scene_zoom * 100.0))

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	if event.keycode == KEY_M:
		if GameState.refresh_market(GameState.market_cats.is_empty() and GameState.market_refreshes == 0):
			show_notice("宠物市场已刷新")
		else:
			show_notice("市场刷新失败，金币或次数不足")
	elif event.keycode == KEY_D:
		for cat in GameState.cats:
			if GameState.start_dispatch(int(cat.id), 0):
				show_notice("已派遣 %s 执行任务" % cat.name)
				break

func show_notice(value: String) -> void:
	notice_label.text = value
	notice_time = 3.0

func _input(event: InputEvent) -> void:
	if scene_mode != "house" or detail_panel.visible or feature_panel.visible:
		dragging = false
		return
	if event is InputEventMouseButton and event.pressed and event.position.x < 300:
		return
	if event is InputEventScreenTouch:
		dragging = event.pressed
		if dragging:
			drag_start = event.position
			world_start = world.position
	elif event is InputEventScreenDrag and dragging:
		world.position = (world_start + event.position - drag_start).clamp(Vector2(-100, -120), Vector2(100, 120))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = event.pressed
		if dragging:
			drag_start = event.position
			world_start = world.position
	elif event is InputEventMouseMotion and dragging:
		world.position = (world_start + event.position - drag_start).clamp(Vector2(-100, -120), Vector2(100, 120))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and cafe_service != null:
		GameState.save_game()
