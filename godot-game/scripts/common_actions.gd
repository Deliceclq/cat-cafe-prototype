extends RefCounted
## Shared shortcuts. Purchases and layout changes are deliberately separate.

const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const ROOMS = preload("res://scripts/room_editor.gd").ROOMS
const NAMES := {
	"coffee_table": "咖啡桌", "window": "窗台", "plant": "绿植",
	"litter_box": "猫砂盆", "cat_tree": "猫爬架", "bed": "猫窝"
}
const ROOM_NAMES := {"cafe": "猫咖", "house": "猫舍"}
const EFFECTS := {
	"coffee_table": "每级客流 +4%，消费 +4%",
	"window": "每级拍照客出现权重 +0.65，客流 +3%",
	"plant": "每级客流 +2.5%，环境评分 +1.2",
	"litter_box": "猫舍装饰，无经营加成",
	"cat_tree": "每级互动评分 +0.04，拍照客出现权重 +0.25",
	"bed": "每级疲劳恢复 +0.35 / 秒，环境评分 +0.5"
}
const TASKS := {
	"daily_feed": {"name": "每日喂食", "target": 3, "unit": "次"},
	"daily_play": {"name": "每日陪玩", "target": 2, "unit": "次"},
	"weekly_collect": {"name": "每周收取猫咖收益", "target": 500, "unit": "金币"}
}

var _ui

func open(key: String, main) -> void:
	_ui = main
	match key:
		"manager": _manager()
		"bag": _bag()
		"album": _album()
		"event": _events()
		"task": _tasks()
		"shop": _shop()
		"decor": _decor()

func _manager() -> void:
	_ui.panel_start("manager", "店长设置", "店长 %d 级    ·    声望 %d    ·    距升级还差 %d\n猫咖 %d 级    ·    猫舍 %d 级" % [
		1 + floori(GameState.reputation / 25.0), GameState.reputation, 25 - GameState.reputation % 25,
		GameState.cafe_level, GameState.house_level])
	_ui.panel_line("当前使用本机存档。返回登录页会自动保存进度。")
	_ui.add_feature_button("关闭角标提醒" if GameState.settings.badges else "开启角标提醒", _toggle_badges, false, "event", Flat.MINT)
	_ui.add_feature_button("保存并返回登录页", _ui.logout, false, "back")

func _toggle_badges() -> void:
	GameState.settings.badges = not GameState.settings.badges
	GameState.save_game()
	_ui.refresh_ui()
	_manager()

func _bag() -> void:
	_ui.panel_start("bag", "我的物品", "猫粮 %d 份    ·    玩具剩余 %d 次" % [GameState.food_stock, GameState.toy_uses])
	for room in ROOM_NAMES:
		var owned: Array = ROOMS[room].filter(func(k): return GameState.furniture.get(k, 0) > 0)
		var heading: Label = _ui.panel_line(ROOM_NAMES[room] + "家具")
		heading.add_theme_color_override("font_color", Color(Flat.INK))
		heading.add_theme_font_size_override("font_size", 28)
		if owned.is_empty():
			_ui.panel_line("暂无家具")
		for key in owned:
			var state := "已摆放" if GameState.room_layouts[room].has(key) else "已收起"
			_furniture_line(key, int(GameState.furniture[key]), state)
	_ui.add_feature_button("装饰当前%s" % ROOM_NAMES[_ui.scene_mode], _decor, false, "decor", Flat.YELLOW)

func _coat(breed: String) -> String:
	for alias in Roster.COATS:
		if breed.contains(alias):
			return Roster.COATS[alias]
	return ""

func _album() -> void:
	var counts := {}
	for cat in GameState.cats:
		var coat := _coat(cat.breed)
		if not coat.is_empty():
			counts[coat] = int(counts.get(coat, 0)) + 1
	_ui.panel_start("album", "猫咪图鉴", "已点亮 %d / %d    ·    按品阶查看血统" % [counts.size(), GameState.BREEDS.size()])
	# Keep each tier in its own section so progression is immediately readable.
	for tier in [1, 2, 3]:
		var tier_breeds: Array = GameState.BREEDS.filter(func(item: String) -> bool:
			return GameState.breed_tier(item) == tier)
		if tier_breeds.is_empty():
			continue
		var heading := Label.new()
		heading.text = "%d 阶猫咪   ·   %s" % [tier, ["常见血统", "稀有花色", "特殊品种"][tier - 1]]
		heading.add_theme_font_override("font", Flat.font())
		heading.add_theme_color_override("font_color", Color(Flat.INK))
		heading.add_theme_font_size_override("font_size", 27)
		heading.custom_minimum_size = Vector2(0, 42)
		_ui.feature_actions.add_child(heading)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		grid.add_theme_constant_override("h_separation", 18)
		grid.add_theme_constant_override("v_separation", 14)
		_ui.feature_actions.add_child(grid)
		for breed in tier_breeds:
			var coat := _coat(breed)
			var total := int(counts.get(coat, 0))
			var card := VBoxContainer.new()
			grid.add_child(card)
			var portrait := Control.new()
			portrait.custom_minimum_size = Vector2(148, 150)
			portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(portrait)
			var plate := Panel.new()
			plate.add_theme_stylebox_override("panel", Flat.box("ffebad" if total else "ece5d8", 75))
			_ui.top_hud.place(portrait, plate, Rect2(1, 2, 146, 146))
			var texture := AtlasTexture.new()
			texture.atlas = Roster.SHEET
			texture.region = Roster.REGIONS[coat]
			texture.filter_clip = true
			var image: TextureRect = _ui.top_hud.image(portrait, texture, Rect2(15, 11, 118, 120))
			if not total:
				image.self_modulate = Color.BLACK
			var label := Label.new()
			label.text = "%s  ×%d" % [breed, total] if total else "%s  未解锁" % breed
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.add_theme_font_override("font", Flat.font())
			label.add_theme_color_override("font_color", Color(Flat.INK if total else Flat.MUTED))
			label.add_theme_font_size_override("font_size", 20)
			card.add_child(label)

func _events() -> void:
	var pending := GameState.events.filter(func(item): return item.get("status") == "待处理")
	_ui.panel_start("event", "事件列表", "待处理 %d 件" % pending.size() if pending else "")
	if not pending:
		_ui.empty_note("暂时没有待处理的事件", "moon")
	for item in pending:
		_ui.panel_line("%s\n%s" % [item.title, item.description])
		_ui.add_feature_button("接受   ·   获得 %d 金币" % item.reward, _resolve.bind(item, true), false, "check", Flat.MINT)
		_ui.add_feature_button("婉拒", _resolve.bind(item, false), false, "close")

func _resolve(item: Dictionary, accept: bool) -> void:
	if item.status == "待处理" and GameState.resolve_event(int(item.id), accept):
		_ui.show_notice("获得 %d 金币" % item.reward if accept else "已婉拒")
		_ui.refresh_ui()
	_events()

func tick_day() -> void:
	# Compare local calendar dates. Monday belongs to the new week even across a year boundary.
	var date := Time.get_date_dict_from_system()
	var today := Time.get_unix_time_from_datetime_dict(date)
	if GameState.last_daily_reset == today:
		return
	var monday := today - posmod(int(date.weekday) - Time.WEEKDAY_MONDAY, 7) * 86400
	# Older saves have counters but no dates. Keep their progress on first launch.
	if GameState.last_daily_reset > 0:
		_reset_task("daily_feed")
		_reset_task("daily_play")
	if GameState.last_weekly_reset > 0 and GameState.last_weekly_reset != monday:
		_reset_task("weekly_collect")
	GameState.last_daily_reset = today
	GameState.last_weekly_reset = monday
	GameState.save_game()

func _reset_task(key: String) -> void:
	GameState.tasks[key] = 0
	GameState.tasks.erase(key + "_claimed")

func _claimable(key: String) -> bool:
	return not GameState.tasks.get(key + "_claimed", false) and int(GameState.tasks.get(key, 0)) >= int(TASKS[key].target)

func task_ready() -> bool:
	return TASKS.keys().any(_claimable)

func _tasks() -> void:
	tick_day()
	_ui.panel_start("task", "任务", "每项奖励 50 金币和 1 声望。每天零点更新每日任务，周一零点更新周任务。")
	for key in TASKS:
		var task: Dictionary = TASKS[key]
		var progress := mini(int(GameState.tasks.get(key, 0)), int(task.target))
		_ui.meter("%s   ·   %d / %d %s" % [task.name, progress, task.target, task.unit],
			progress, int(task.target), {"daily_feed":"bowl", "daily_play":"wand", "weekly_collect":"income"}[key])
		var label := "已领取" if GameState.tasks.get(key + "_claimed", false) else "进行中"
		var ready := _claimable(key)
		_ui.add_feature_button("领取奖励" if ready else label, _claim.bind(key), not ready, "", Flat.YELLOW)

func _claim(key: String) -> void:
	tick_day()
	if _claimable(key):
		GameState.tasks[key + "_claimed"] = true
		GameState.coins += 50
		GameState.reputation += 1
		GameState.save_game()
		_ui.show_notice("获得 50 金币和 1 声望")
		_ui.refresh_ui()
	_tasks()

func _furniture_line(key: String, level: int, placement := "") -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	_ui.feature_actions.add_child(row)
	var icon := TextureRect.new()
	icon.texture = load("res://assets/ui/room_furniture/%s.png" % key)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(98, 98)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var status := "%d 级" % level if level > 0 else "未拥有"
	if level >= 5:
		status = "已满级"
	var caption := "%s   ·   %s" % [NAMES[key], status]
	caption += "\n" + EFFECTS[key] if placement.is_empty() else "     " + placement
	var line: Label = _ui.panel_line(caption)
	line.reparent(row, false)
	line.custom_minimum_size.x = 0
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _shop() -> void:
	_ui.panel_start("shop", "商店", "持有 %d 金币    ·    猫粮 %d 份    ·    玩具 %d 次" % [
		GameState.coins, GameState.food_stock, GameState.toy_uses])
	_ui.add_feature_button("普通猫粮 ×5   ·   150 金币", _buy.bind(GameState.buy_food.bind(5), "普通猫粮"), GameState.coins < 150, "food", "fff0c6")
	_ui.add_feature_button("高级猫粮 ×5   ·   400 金币", _buy.bind(GameState.buy_food.bind(5, true), "高级猫粮"), GameState.coins < 400, "bowl", "ffe0c3")
	_ui.add_feature_button("玩具 3 次   ·   180 金币", _buy.bind(GameState.buy_toys.bind(3), "玩具"), GameState.coins < 180, "wand", "d9eee6")
	_ui.panel_line("%s家具    ·    购买后可在装饰中摆放" % ROOM_NAMES[_ui.scene_mode])
	for key in ROOMS[_ui.scene_mode]:
		var level := int(GameState.furniture.get(key, 0))
		_furniture_line(key, level)
		if level >= 5:
			continue
		var price := 120 + level * 160
		var action := "购买%s" % NAMES[key] if not level else "%s升级至 %d 级" % [NAMES[key], level + 1]
		_ui.add_feature_button("%s    ·    %d 金币" % [action, price],
			_buy.bind(GameState.upgrade_furniture.bind(key), NAMES[key], key), GameState.coins < price, "coin", Flat.YELLOW)

func _buy(purchase: Callable, item: String, furniture_key := "") -> void:
	if purchase.call():
		if furniture_key.is_empty():
			_ui.show_notice("已购入%s" % item)
		else:
			_ui.cafe_service.refresh_configuration()
			var level := int(GameState.furniture[furniture_key])
			_ui.show_notice("已购入%s，可前往装饰摆放" % item if level == 1 else "%s已升至 %d 级" % [item, level])
		_ui.refresh_ui()
	else:
		_ui.show_notice("金币不足或家具已满级")
	_shop()

func _decor() -> void:
	var room: String = _ui.scene_mode
	_ui.panel_start("decor", "%s装饰" % ROOM_NAMES[room], "选择已拥有的家具，拖动到合适的位置，保存后生效。")
	_ui.add_feature_button("开始装饰", _ui.begin_decor, false, "decor", Flat.YELLOW)
	for key in ROOMS[room]:
		_furniture_line(key, int(GameState.furniture.get(key, 0)))
	_ui.add_feature_button("去商店购买或升级家具", _shop, false, "shop", Flat.MINT)
