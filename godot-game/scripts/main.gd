extends Node2D

var scene_mode: String = "house"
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
var notice_label: Label
var notice_time := 0.0
var last_tick := 0.0

func _ready() -> void:
	build_ui()
	refresh_ui()

func _process(delta: float) -> void:
	last_tick += delta
	if last_tick >= 1.0:
		last_tick = 0.0
		if GameState.process_breeding():
			show_notice("繁育完成，欢迎新的小猫")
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
	var house := make_button("猫舍", Vector2(20, 1140), Vector2(155, 78))
	var cafe := make_button("猫咖", Vector2(185, 1140), Vector2(155, 78))
	var care := make_button("今日照护", Vector2(350, 1140), Vector2(165, 78))
	var more := make_button("繁育 / 更多", Vector2(525, 1140), Vector2(175, 78))
	house.pressed.connect(func(): switch_scene("house"))
	cafe.pressed.connect(func(): switch_scene("cafe"))
	care.pressed.connect(_care_pressed)
	more.pressed.connect(_more_pressed)
	var minus := make_button("−", Vector2(310, 180), Vector2(54, 54))
	var plus := make_button("＋", Vector2(374, 180), Vector2(54, 54))
	minus.pressed.connect(func(): show_notice("场景缩放 90%"))
	plus.pressed.connect(func(): show_notice("场景缩放 110%"))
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
	var close := Button.new()
	close.text = "关闭"
	close.custom_minimum_size = Vector2(120, 48)
	close.pressed.connect(func(): detail_panel.visible = false)
	detail_box.add_child(close)
	notice_label = make_label("", Vector2(270, 1060), 18)
	notice_label.add_theme_color_override("font_color", Color("#8b553e"))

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
	hud.add_child(button)
	return button

func switch_scene(mode: String) -> void:
	scene_mode = mode
	detail_panel.visible = false
	refresh_ui()
	show_notice("已进入%s" % ("猫舍" if mode == "house" else "猫咖"))

func refresh_ui() -> void:
	title_label.text = "🐾 %s" % ("温暖猫舍" if scene_mode == "house" else "阳光猫咖")
	coins_label.text = "💰 %d 金币" % GameState.coins
	resource_label.text = "🍖 猫粮 %d    🧸 玩具 %d" % [GameState.food_stock, GameState.toy_uses]
	for child in cat_list.get_children():
		child.queue_free()
	var heading := Label.new()
	heading.text = "我的猫咪（%d/%d）" % [GameState.cats.size(), 4 + GameState.house_level]
	heading.add_theme_font_size_override("font_size", 22)
	cat_list.add_child(heading)
	for cat in GameState.cats:
		if scene_mode == "house" and bool(cat.at_cafe):
			continue
		if scene_mode == "cafe" and not bool(cat.at_cafe):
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
	for child in world.get_children():
		child.queue_free()
	var background := ColorRect.new()
	background.position = Vector2(300, 170)
	background.size = Vector2(400, 850)
	background.color = Color("#d9f0df") if scene_mode == "house" else Color("#f6dfb8")
	world.add_child(background)
	var sign := Label.new()
	sign.position = Vector2(335, 210)
	sign.text = "🐾 自由活动区域\n\n" + ("猫窝  ·  猫爬架  ·  猫砂盆" if scene_mode == "house" else "窗台  ·  咖啡桌  ·  休息区")
	sign.add_theme_font_size_override("font_size", 21)
	sign.add_theme_color_override("font_color", Color("#6b493b"))
	world.add_child(sign)
	var y := 430.0
	for cat in GameState.cats:
		if scene_mode == "house" and bool(cat.at_cafe): continue
		if scene_mode == "cafe" and not bool(cat.at_cafe): continue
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

func cat_status(cat: Dictionary) -> String:
	var status: Array[String] = []
	if bool(cat.at_cafe): status.append("猫咖工作中")
	if bool(cat.breeding): status.append("繁育中")
	if bool(cat.dispatching): status.append("派遣中")
	if bool(cat.sick): status.append("生病")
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
	if scene_mode == "house" and GameState.breeding.is_empty() and GameState.cats.size() >= 2:
		if GameState.start_breeding(int(GameState.cats[0].id), int(GameState.cats[1].id)):
			show_notice("已开始繁育，约 1 分钟后完成")
		else: show_notice("当前猫咪无法繁育")
	else:
		show_notice("猫咖每分钟收益 %d 金币" % GameState.cafe_income_per_minute())
	refresh_ui()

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
