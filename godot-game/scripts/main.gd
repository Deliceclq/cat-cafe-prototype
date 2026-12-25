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
var art_root: Control
var art_background: TextureRect
var art_scene: TextureRect
var art_dragging := false
var art_drag_start := Vector2.ZERO
var art_scene_start := Vector2.ZERO
var art_zoom: float = 1.0
var art_assets := {"main": "res://assets/ui/main_menu.png", "cafe": "res://assets/ui/cafe.png", "cattery": "res://assets/ui/cattery.png"}
var art_icon_buttons: Array[Button] = []
var login_panel: PanelContainer
var logged_in := false
var cafe_panel_open := false
var top_hud: Control
var bottom_nav: Control
var scene_badge: Button
var collect_income_button: Button
var event_badge: BaseButton
var task_badge: BaseButton
var cafe_back_button: Button
var my_cats_panel: Control
const PORTRAIT_VIEWPORT := Vector2(720, 1280)
const PANORAMA_VIEW_SIZE := Vector2(2275.556, 1280)

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#faf4e9"))
	cafe_service = CafeServiceScript.new()
	var offline_report: Dictionary = cafe_service.start()
	build_ui()
	build_art_scene()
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
	# The reference UI keeps the illustrated room visible under the fixed HUD.
	# Individual panels provide the cream backgrounds, so this legacy strip must
	# remain transparent instead of covering the top of the room.
	top.color = Color(1, 1, 1, 0)
	top.position = Vector2(0, 0)
	top.size = Vector2(720, 150)
	top.visible = false
	hud.add_child(top)
	title_label = make_label("", Vector2(28, 18), 30)
	title_label.visible = false
	title_label.visible = false
	coins_label = make_label("", Vector2(30, 78), 24)
	coins_label.visible = false
	resource_label = make_label("", Vector2(330, 82), 18)
	resource_label.visible = false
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
	# The art-driven layout uses image buttons instead of the old text nav bar.
	house.visible = false
	cafe.visible = false
	care.visible = false
	more.visible = false
	build_art_buttons()
	build_reference_hud()
	var minus := make_button("−", Vector2(310, 180), Vector2(54, 54))
	var plus := make_button("＋", Vector2(374, 180), Vector2(54, 54))
	minus.pressed.connect(func(): _art_zoom(-0.1))
	plus.pressed.connect(func(): _art_zoom(0.1))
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
	close.pressed.connect(func():
		detail_panel.visible = false
		if is_instance_valid(my_cats_panel): my_cats_panel.visible = true
	)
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
	cafe_back_button = Button.new()
	cafe_back_button.name = "CafeBackToRoom"
	cafe_back_button.position = Vector2(18, 18)
	cafe_back_button.size = Vector2(150, 58)
	cafe_back_button.text = "← 返回场景"
	cafe_back_button.add_theme_font_size_override("font_size", 20)
	cafe_back_button.add_theme_color_override("font_color", Color("#6b493b"))
	cafe_back_button.add_theme_stylebox_override("normal", hud_panel_style("#fff4df", "#c88d5d", 18))
	cafe_back_button.add_theme_stylebox_override("pressed", hud_panel_style("#f4d0a0", "#bc774a", 18))
	cafe_back_button.visible = false
	cafe_back_button.pressed.connect(func():
		cafe_panel_open = false
		cafe_view.modal.hide()
		cafe_view.visible = false
		cafe_back_button.visible = false
		top_hud.visible = logged_in
		refresh_ui())
	hud.add_child(cafe_back_button)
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
	feature_close.pressed.connect(func():
		feature_panel.visible = false
		top_hud.visible = logged_in
	)
	build_my_cats_panel()

func make_texture_button(path: String, rect: Rect2, action: Callable) -> TextureButton:
	var button := TextureButton.new()
	button.position = rect.position
	button.size = rect.size
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_SCALE
	button.texture_normal = load(path)
	button.texture_hover = button.texture_normal
	button.texture_pressed = button.texture_normal
	button.pressed.connect(action)
	return button

func build_my_cats_panel() -> void:
	my_cats_panel = Control.new()
	my_cats_panel.name = "MyCatsPanel"
	my_cats_panel.position = Vector2(18, 40)
	my_cats_panel.size = Vector2(684, 1100)
	my_cats_panel.visible = false
	my_cats_panel.z_index = 80
	hud.add_child(my_cats_panel)
	var frame := TextureRect.new()
	frame.texture = load("res://assets/ui/my_cats/frame_dialog_large.png")
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	my_cats_panel.add_child(frame)
	var title := TextureRect.new()
	title.texture = load("res://assets/ui/my_cats/title_signpost.png")
	title.position = Vector2(132, 24)
	title.size = Vector2(420, 140)
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	my_cats_panel.add_child(title)
	my_cats_panel.add_child(make_texture_button("res://assets/ui/my_cats/btn_close_red_wood.png", Rect2(575, 30, 78, 78), func(): my_cats_panel.visible = false; top_hud.visible = logged_in))
	var capacity := TextureRect.new()
	capacity.texture = load("res://assets/ui/my_cats/badge_cattery_capacity.png")
	capacity.position = Vector2(102, 168)
	capacity.size = Vector2(480, 75)
	capacity.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	capacity.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	capacity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	my_cats_panel.add_child(capacity)
	my_cats_panel.add_child(make_texture_button("res://assets/ui/my_cats/btn_cta_batch_feed_all.png", Rect2(287, 985, 385, 100), _batch_feed_from_cats))
	var footer := TextureRect.new()
	footer.texture = load("res://assets/ui/my_cats/footer_total_cats_capsule.png")
	footer.position = Vector2(42, 995)
	footer.size = Vector2(270, 66)
	footer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	footer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	my_cats_panel.add_child(footer)

func build_reference_hud() -> void:
	# The room is the main play space. This HUD stays in the screen canvas and
	# follows the familiar portrait management-game layout from the reference.
	top_hud = Control.new()
	top_hud.name = "PortraitTopHud"
	top_hud.position = Vector2.ZERO
	top_hud.size = PORTRAIT_VIEWPORT
	top_hud.visible = false
	# Only the individual HUD buttons should receive input. The transparent
	# root lets touch/mouse drags continue to reach the panorama below.
	top_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(top_hud)
	var manager := Button.new()
	manager.position = Vector2(18, 18)
	manager.size = Vector2(246, 104)
	manager.add_theme_stylebox_override("normal", hud_panel_style("#fff4df", "#c88d5d", 18))
	manager.add_theme_stylebox_override("pressed", hud_panel_style("#f4d0a0", "#bc774a", 18))
	manager.text = ""
	manager.clip_contents = true
	manager.pressed.connect(_more_pressed)
	top_hud.add_child(manager)
	var manager_box := HBoxContainer.new()
	manager_box.position = Vector2(10, 7)
	manager_box.size = Vector2(226, 90)
	manager_box.add_theme_constant_override("separation", 8)
	manager.add_child(manager_box)
	var manager_icon := TextureRect.new()
	manager_icon.texture = load("res://assets/ui/badge_01_manager.png")
	manager_icon.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	manager_icon.position = Vector2.ZERO
	manager_icon.size = Vector2(82, 90)
	manager_icon.custom_minimum_size = Vector2.ZERO
	manager_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	manager_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	manager_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	manager_box.add_child(manager_icon)
	var manager_text := VBoxContainer.new()
	manager_text.add_theme_constant_override("separation", 2)
	manager_box.add_child(manager_text)
	manager_text.add_child(hud_label("店长设置", 17, "#6b493b"))
	manager_text.add_child(hud_label("Lv.%d" % GameState.house_level, 24, "#a7653e"))
	var xp := ProgressBar.new()
	xp.custom_minimum_size = Vector2(125, 14)
	xp.value = minf(100.0, float(GameState.reputation) * 4.0)
	xp.show_percentage = false
	xp.add_theme_stylebox_override("background", hud_panel_style("#e8c8a0", "#d1a071", 7))
	xp.add_theme_stylebox_override("fill", hud_panel_style("#efb44e", "#c78438", 7))
	manager_text.add_child(xp)
	var coin_panel := PanelContainer.new()
	coin_panel.position = Vector2(456, 18)
	coin_panel.size = Vector2(246, 64)
	coin_panel.add_theme_stylebox_override("panel", hud_panel_style("#fff4df", "#c88d5d", 18))
	top_hud.add_child(coin_panel)
	var coin_box := HBoxContainer.new()
	coin_box.add_theme_constant_override("separation", 8)
	coin_panel.add_child(coin_box)
	var coin_icon := Label.new()
	coin_icon.text = "🪙"
	coin_icon.add_theme_font_size_override("font_size", 31)
	coin_box.add_child(coin_icon)
	var coin_text := VBoxContainer.new()
	coin_box.add_child(coin_text)
	coin_text.add_child(hud_label("我的金币", 15, "#80624e"))
	var coin_value := hud_label("", 25, "#8d542d")
	coin_value.name = "CoinValue"
	coin_text.add_child(coin_value)
	coins_label = coin_value
	var income_panel := PanelContainer.new()
	income_panel.position = Vector2(456, 88)
	income_panel.size = Vector2(246, 58)
	income_panel.add_theme_stylebox_override("panel", hud_panel_style("#f29b54", "#c56a36", 16))
	top_hud.add_child(income_panel)
	var income_box := HBoxContainer.new()
	income_box.add_theme_constant_override("separation", 6)
	income_panel.add_child(income_box)
	income_box.add_child(hud_label("☕", 26, "#fff8e9"))
	var income_value := hud_label("", 20, "#fff8e9")
	income_value.name = "IncomeValue"
	income_box.add_child(income_value)
	resource_label = income_value
	var scene_title := Button.new()
	scene_title.position = Vector2(250, 184)
	scene_title.size = Vector2(220, 68)
	scene_title.text = "阳光猫咖\n点击前往经营"
	scene_title.add_theme_font_size_override("font_size", 20)
	scene_title.add_theme_color_override("font_color", Color("#6b493b"))
	scene_title.add_theme_stylebox_override("normal", hud_panel_style("#ffe6b8", "#b77748", 18))
	scene_title.add_theme_stylebox_override("pressed", hud_panel_style("#f3c987", "#a96740", 18))
	scene_title.pressed.connect(func(): switch_scene("house" if scene_mode == "cafe" else "cafe"))
	top_hud.add_child(scene_title)
	scene_badge = scene_title
	var task_panel := hud_action_badge("res://assets/ui/badge_02_task.png", Vector2(16, 265), Vector2(102, 105), "任务", func():
		open_feature_menu()
		_feature_events())
	task_badge = task_panel
	var event_panel := hud_action_badge("res://assets/ui/badge_03_event.png", Vector2(16, 390), Vector2(102, 105), "事件", func():
		open_feature_menu()
		_feature_events())
	event_badge = event_panel
	hud_action_badge("res://assets/ui/badge_07_market.png", Vector2(602, 276), Vector2(102, 105), "宠物市场", func():
		open_feature_menu()
		_feature_market())
	var collect := Button.new()
	collect.position = Vector2(535, 1010)
	collect.size = Vector2(165, 78)
	collect.text = "🪙 +1\n一键迎客"
	collect.add_theme_font_size_override("font_size", 22)
	collect.add_theme_color_override("font_color", Color("#fff8e9"))
	collect.add_theme_stylebox_override("normal", hud_panel_style("#e89142", "#b86431", 24))
	collect.add_theme_stylebox_override("pressed", hud_panel_style("#c87332", "#9a4e28", 24))
	collect.pressed.connect(_care_pressed)
	top_hud.add_child(collect)
	collect_income_button = collect
	build_bottom_nav()

func build_bottom_nav() -> void:
	bottom_nav = PanelContainer.new()
	bottom_nav.name = "PortraitBottomNav"
	bottom_nav.position = Vector2(0, 1140)
	bottom_nav.size = Vector2(720, 140)
	bottom_nav.add_theme_stylebox_override("panel", hud_panel_style("#fff8ed", "#e4c9a8", 24))
	top_hud.add_child(bottom_nav)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_nav.add_child(nav)
	make_nav_button(nav, "res://assets/ui/badge_06_my_cats.png", "猫咪", _open_cat_menu)
	make_nav_button(nav, "res://assets/ui/badge_05_breeding.png", "繁育", _open_breeding_menu)
	make_nav_button(nav, "res://assets/ui/badge_02_task.png", "任务", _open_task_menu)
	make_nav_button(nav, "res://assets/ui/badge_07_market.png", "商店", _open_store_menu)

func hud_panel_style(fill: String, border: String, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(fill)
	style.border_color = Color(border)
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

func hud_label(value: String, size: int, color: String) -> Label:
	var node := Label.new()
	node.text = value
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", Color(color))
	return node

func hud_action_badge(path: String, pos: Vector2, dimensions: Vector2, text_value: String, action: Callable) -> BaseButton:
	# These PNGs are complete UI badges, including their label and wood frame.
	# Use them directly as a fixed-size TextureButton so their source size never
	# changes the layout or covers the room.
	var button := TextureButton.new()
	button.position = pos
	button.size = dimensions
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_SCALE
	button.texture_normal = load(path)
	button.texture_hover = button.texture_normal
	button.texture_pressed = button.texture_normal
	button.tooltip_text = text_value
	button.pressed.connect(action)
	top_hud.add_child(button)
	return button

func make_nav_button(parent: Container, path: String, text_value: String, action: Callable) -> void:
	var button := TextureButton.new()
	button.custom_minimum_size = Vector2(166, 116)
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.texture_normal = load(path)
	button.texture_hover = button.texture_normal
	button.texture_pressed = button.texture_normal
	button.tooltip_text = text_value
	button.pressed.connect(action)
	parent.add_child(button)

func build_art_scene() -> void:
	art_root = Control.new()
	art_root.name = "ArtScene"
	art_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The game root is Node2D, so anchors have no Control parent to resolve
	# against. Keep an explicit portrait canvas size for the artwork layer.
	art_root.position = Vector2.ZERO
	art_root.size = PORTRAIT_VIEWPORT
	art_root.clip_contents = true
	art_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_root.z_index = -10
	add_child(art_root)
	art_background = TextureRect.new()
	art_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_background.texture = load(art_assets.main)
	art_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_root.add_child(art_background)
	art_scene = TextureRect.new()
	# The source artwork is a 16:9 panorama. Scale it to the full portrait
	# height, then crop and pan horizontally inside the phone viewport.
	art_scene.position = Vector2((PORTRAIT_VIEWPORT.x - PANORAMA_VIEW_SIZE.x) * .5, 0)
	art_scene.size = PANORAMA_VIEW_SIZE
	art_scene.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_scene.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_scene.texture = load(art_assets.cafe)
	art_scene.mouse_filter = Control.MOUSE_FILTER_PASS
	art_root.add_child(art_scene)
	art_scene.gui_input.connect(_art_scene_input)
	login_panel = PanelContainer.new()
	login_panel.position = Vector2(40, 190)
	login_panel.size = Vector2(640, 570)
	login_panel.z_index = 60
	login_panel.add_theme_stylebox_override("panel", _art_panel_style())
	hud.add_child(login_panel)
	var login_box := VBoxContainer.new()
	login_box.add_theme_constant_override("separation", 16)
	login_box.alignment = BoxContainer.ALIGNMENT_CENTER
	login_panel.add_child(login_box)
	var login_title := Label.new()
	login_title.text = "🐾 猫咪小屋"
	login_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	login_title.add_theme_font_size_override("font_size", 38)
	login_title.add_theme_color_override("font_color", Color("#6b493b"))
	login_box.add_child(login_title)
	var subtitle := Label.new()
	subtitle.text = "欢迎回到你的温暖猫咖"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 20)
	subtitle.add_theme_color_override("font_color", Color("#9b806b"))
	login_box.add_child(subtitle)
	var account := LineEdit.new()
	account.placeholder_text = "账号 / 手机号"
	account.custom_minimum_size = Vector2(520, 62)
	login_box.add_child(account)
	var password := LineEdit.new()
	password.placeholder_text = "密码"
	password.secret = true
	password.custom_minimum_size = Vector2(520, 62)
	login_box.add_child(password)
	var enter := Button.new()
	enter.text = "进入猫咖"
	enter.custom_minimum_size = Vector2(520, 72)
	enter.add_theme_font_size_override("font_size", 24)
	enter.add_theme_stylebox_override("normal", _art_button_style("#d49b72"))
	enter.add_theme_stylebox_override("pressed", _art_button_style("#b97f5b"))
	enter.pressed.connect(func():
		logged_in = true
		top_hud.visible = true
		login_panel.visible = false
		art_background.visible = false
		art_scene.visible = true
		_set_art_buttons_visible(true)
		show_notice("欢迎回来，猫咖已经开门")
		refresh_ui())
	login_box.add_child(enter)
	var links := Label.new()
	links.text = "注册账号    ·    游客体验"
	links.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	links.add_theme_font_size_override("font_size", 17)
	links.add_theme_color_override("font_color", Color("#9b806b"))
	login_box.add_child(links)
	art_scene.visible = false
	_set_art_buttons_visible(false)

func _art_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.99, 0.97, 0.92, 0.96)
	style.border_color = Color("#d8b18b")
	style.set_border_width_all(3)
	style.set_corner_radius_all(26)
	style.content_margin_left = 50
	style.content_margin_right = 50
	style.content_margin_top = 35
	style.content_margin_bottom = 35
	return style

func _art_button_style(color: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color)
	style.set_corner_radius_all(18)
	return style

func _art_scene_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		art_dragging = event.pressed
		if art_dragging:
			art_drag_start = event.position
			art_scene_start = art_scene.position
	elif event is InputEventMouseMotion and art_dragging:
		move_art_scene(event.position - art_drag_start)
	elif event is InputEventScreenTouch:
		art_dragging = event.pressed
		if art_dragging:
			art_drag_start = event.position
			art_scene_start = art_scene.position
	elif event is InputEventScreenDrag and art_dragging:
		move_art_scene(event.position - art_drag_start)

func move_art_scene(delta: Vector2) -> void:
	var next := art_scene_start + Vector2(delta.x, 0)
	var min_x := PORTRAIT_VIEWPORT.x - art_scene.size.x * art_zoom

	art_scene.position.x = clampf(next.x, min_x, 0.0)

func set_art_scene(mode: String) -> void:
	art_scene.texture = load(art_assets.cafe if mode == "cafe" else art_assets.cattery)
	art_scene.position = Vector2((PORTRAIT_VIEWPORT.x - art_scene.size.x) * .5, 0)
	art_scene.scale = Vector2.ONE
	art_zoom = 1.0

func _art_zoom(delta: float) -> void:
	art_zoom = clampf(art_zoom + delta, 1.0, 1.35)
	art_scene.scale = Vector2.ONE * art_zoom
	var min_x := PORTRAIT_VIEWPORT.x - art_scene.size.x * art_zoom
	art_scene.position.x = clampf(art_scene.position.x, min_x, 0.0)

func build_art_buttons() -> void:
	# Feature buttons live in the CanvasLayer and therefore stay pinned to the
	# lower-right corner while the artwork underneath is dragged or zoomed.
	var entries := [
		["badge_01_manager.png", "经营", _more_pressed],
		["badge_02_task.png", "任务", _feature_events],
		["badge_03_event.png", "事件", _feature_events],
		["badge_04_dispatch.png", "派遣", _feature_dispatch],
		["badge_05_breeding.png", "繁育", _feature_breed],
		["badge_06_my_cats.png", "猫咪", func() -> void: switch_scene("house")],
		["badge_07_market.png", "市场", _feature_market],
		["badge_08_clinic.png", "治疗", _feature_treatment],
		["badge_09_decor.png", "装饰", _feature_furniture],
		["badge_10_dressup.png", "换装", func() -> void: show_notice("换装功能即将开放")]
	]
	for index in entries.size():
		var item: Array = entries[index]
		var button := make_button("", Vector2(400 + (index % 5) * 64, 1050 + int(index / 5) * 76), Vector2(58, 62))
		set_button_icon(button, "res://assets/ui/%s" % item[0], Vector2(54, 58))

		button.tooltip_text = String(item[1])
		button.pressed.connect(item[2])
		art_icon_buttons.append(button)
	var cafe_switch := make_button("", Vector2(24, 1138), Vector2(68, 68))
	set_button_icon(cafe_switch, "res://assets/ui/switch_02_cafe_512.png", Vector2(64, 64))

	cafe_switch.tooltip_text = "猫咖"
	cafe_switch.pressed.connect(func() -> void: switch_scene("cafe"))
	var house_switch := make_button("", Vector2(100, 1138), Vector2(68, 68))
	set_button_icon(house_switch, "res://assets/ui/switch_01_cattery_512.png", Vector2(64, 64))

	house_switch.tooltip_text = "猫舍"
	house_switch.pressed.connect(func() -> void: switch_scene("house"))

func _set_art_buttons_visible(value: bool) -> void:
	# The old two-row badge bar belongs to the previous layout. The reference HUD
	# uses fixed side badges and the bottom navigation created by
	# `build_reference_hud`, so these legacy controls stay hidden.
	for button in art_icon_buttons:
		button.visible = false
	# The two scene switch buttons are created by the art button builder and
	# remain in the HUD layer. Keep the icon bar visible only after login.
	for node in hud.get_children():
		if node is Button and (node.tooltip_text == "猫咖" or node.tooltip_text == "猫舍"):
			node.visible = false

func set_button_icon(button: Button, path: String, dimensions: Vector2) -> void:
	# Keep the Button as the hit target and draw the PNG as a transparent child.
	# The style is cleared first so the child is never hidden behind a tile
	# background.  (Button has no icon_max_width property in Godot 4.8.)
	var transparent := _art_icon_button_style()
	button.add_theme_stylebox_override("normal", transparent)
	button.add_theme_stylebox_override("hover", transparent)
	button.add_theme_stylebox_override("pressed", transparent)
	button.add_theme_stylebox_override("hover_pressed", transparent)
	button.add_theme_stylebox_override("focus", transparent)
	button.add_theme_stylebox_override("disabled", transparent)
	button.add_theme_color_override("font_color", Color.TRANSPARENT)
	button.add_theme_color_override("font_hover_color", Color.TRANSPARENT)
	button.add_theme_color_override("font_pressed_color", Color.TRANSPARENT)
	button.add_theme_color_override("font_focus_color", Color.TRANSPARENT)
	button.text = ""
	button.clip_contents = false
	var icon := TextureRect.new()
	icon.texture = load(path)
	icon.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	icon.position = (button.size - dimensions) * 0.5
	icon.size = dimensions
	icon.custom_minimum_size = Vector2.ZERO
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.z_index = 2
	button.add_child(icon)

func _art_icon_button_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_width_left = 0
	style.border_width_top = 0
	style.border_width_right = 0
	style.border_width_bottom = 0
	style.content_margin_left = 0
	style.content_margin_right = 0
	style.content_margin_top = 0
	style.content_margin_bottom = 0
	return style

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
	# The illustrated room is the default view. The legacy cafe controls are
	# opened explicitly from the cafe-management action so they do not cover the
	# room while the player is panning it.
	cafe_panel_open = false
	set_art_scene("cafe" if mode == "cafe" else "cattery")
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
	# The portrait HUD uses this slot for the live cafe rate. Stock counts stay
	# available inside the care and shop panels.
	resource_label.text = "%d 金币 / 分钟" % GameState.cafe_income_per_minute()
	if is_instance_valid(scene_badge):
		scene_badge.text = ("阳光猫咖\n点击前往经营" if scene_mode == "cafe" else "温暖猫舍\n点击查看猫咪")
	if is_instance_valid(collect_income_button):
		collect_income_button.text = "🪙 %d\n一键迎客" % GameState.cafe_pending
	# The image scene is the single source of truth for the room presentation.
	# Existing simulation controls remain available through the fixed badge menu.
	cat_list.visible = false
	world.visible = false
	# Keep the legacy cafe controls hidden while the art scene is idle.  When a
	# cafe action opens its modal, `_feature_cafe` turns this layer back on so
	# the previously available assignment/report features remain reachable.
	cafe_view.visible = cafe_panel_open and scene_mode == "cafe"
	art_root.visible = true
	if is_instance_valid(login_panel) and not logged_in:
		login_panel.visible = true
		art_background.visible = true
		art_scene.visible = false
		_set_art_buttons_visible(false)
		return
	if is_instance_valid(login_panel):
		login_panel.visible = false
	art_background.visible = false
	art_scene.visible = true
	_set_art_buttons_visible(true)
	for node in zoom_controls:
		node.visible = false
	top_hud.visible = logged_in and not feature_panel.visible and not cafe_panel_open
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

func _batch_feed_from_cats() -> void:
	var fed := 0
	var ordered: Array = GameState.cats.duplicate()
	ordered.sort_custom(func(a, b): return int(a.satiety) < int(b.satiety))
	for cat in ordered:
		if GameState.food_stock <= 0: break
		if int(cat.satiety) < 100 and GameState.feed(int(cat.id)): fed += 1
	show_notice("已喂养 %d 只猫%s" % [fed, "，猫粮不足" if GameState.food_stock == 0 else ""])
	refresh_my_cats_panel()
	refresh_ui()

func _more_pressed() -> void:
	open_feature_menu()

func _open_cat_menu() -> void:
	my_cats_panel.visible = true
	top_hud.visible = false
	refresh_my_cats_panel()
	return
	# Legacy text list retained below for fallback data inspection.
	open_feature_menu()
	feature_title.text = "🐱 我的猫咪"
	feature_body.text = "查看猫咪档案、状态、喂食和陪玩。"
	for child in feature_actions.get_children(): child.queue_free()
	for cat in GameState.cats:
		var cat_id := int(cat.id)
		add_feature_button("%s · %s · %s\n健康 %d  饱腹 %d  心情 %d  亲密 %d" % [cat.name, cat.breed, cat.quality, cat.health, cat.satiety, cat.mood, cat.bond], func(): open_cat_detail(cat_id))

func refresh_my_cats_panel() -> void:
	if not is_instance_valid(my_cats_panel): return
	for child in my_cats_panel.get_children():
		if child.name.begins_with("CatRow"):
			child.queue_free()
	var cards := ["card_row_sample_01_orange.png", "card_row_sample_02_tuxedo.png", "card_row_sample_03_siamese.png", "card_row_sample_04_calico.png"]
	for index in GameState.cats.size():
		var row := TextureButton.new()
		row.name = "CatRow%d" % index
		row.position = Vector2(28, 262 + index * 175)
		row.size = Vector2(628, 170)
		row.ignore_texture_size = true
		row.stretch_mode = TextureButton.STRETCH_SCALE
		row.texture_normal = load("res://assets/ui/my_cats/%s" % cards[index % cards.size()])
		row.texture_hover = row.texture_normal
		row.texture_pressed = row.texture_normal
		var cat_id := int(GameState.cats[index].id)
		row.pressed.connect(func():
			my_cats_panel.visible = false
			open_cat_detail(cat_id))
		my_cats_panel.add_child(row)

func _open_breeding_menu() -> void:
	open_feature_menu()
	feature_title.text = "🐣 猫咪繁育"
	_feature_breed()

func _open_task_menu() -> void:
	open_feature_menu()
	feature_title.text = "📋 任务与事件"
	_feature_events()

func _open_store_menu() -> void:
	open_feature_menu()
	feature_title.text = "🛍️ 商店"
	_feature_shop()
	add_feature_button("🐾 宠物市场", _feature_market)

func open_feature_menu() -> void:
	detail_panel.visible = false
	cafe_view.modal.hide()
	cafe_view.visible = false
	top_hud.visible = false
	feature_panel.visible = true
	if is_instance_valid(top_hud): top_hud.visible = false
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
	# CafeView owns the existing assignment, report, promotion, service,
	# collection, and customer interaction flows. Keep it as a full operational
	# overlay so none of the previous cafe functions are lost behind the art.
	cafe_panel_open = true
	cafe_view.visible = true
	top_hud.visible = false
	cafe_back_button.visible = true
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
