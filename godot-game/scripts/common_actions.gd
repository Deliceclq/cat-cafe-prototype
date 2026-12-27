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
			_furniture_line(key, int(GameState.furniture[key]), _stock_text(key, room), true)
	_ui.add_feature_button("装饰当前%s" % ROOM_NAMES[_ui.scene_mode], _decor, false, "decor", Flat.YELLOW)

func _album() -> void:
	# Several breeds share an animation sheet. Collection progress follows the
	# breed, and selling the last cat only changes the current head count.
	GameState.record_owned_breeds()
	var counts := {}
	for cat in GameState.cats:
		var breed := GameState.canonical_breed(cat.breed)
		if breed in GameState.BREEDS:
			counts[breed] = int(counts.get(breed, 0)) + 1
	_ui.panel_start("album", "猫咪图鉴", "已点亮 %d / %d    ·    当前持有 %d 种" % [
		GameState.collected_breeds.size(), GameState.BREEDS.size(), counts.size()])
	for tier in range(1, GameState.MAX_TIER + 1):
		var breeds := GameState.breeds_at_tier(tier)
		var lit := 0
		for breed in breeds:
			if GameState.collected_breeds.has(breed):
				lit += 1
		var available := GameState.house_level >= tier
		var heading := Label.new()
		heading.text = "%d 阶猫咪     %d / %d" % [tier, lit, breeds.size()]
		heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		heading.add_theme_font_override("font", Flat.font())
		heading.add_theme_color_override("font_color", Color(Flat.INK))
		heading.add_theme_font_size_override("font_size", 24)
		var band := Flat.box(Flat.MINT if lit == breeds.size() else ("ffebad" if available else Flat.SOFT), 26)
		band.content_margin_left = 22
		heading.add_theme_stylebox_override("normal", band)
		heading.custom_minimum_size = Vector2(0, 52)
		_ui.feature_actions.add_child(heading)
		var hint := "市场已开放" if available else "猫舍 %d 级开放" % tier
		var status: Label = _ui.top_hud.text(heading, hint, Rect2(0, 0, 250, 52), 20, Flat.MUTED)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
		status.position.x -= 22
		var grid := GridContainer.new()
		grid.columns = 3
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		grid.add_theme_constant_override("h_separation", 10)
		_ui.feature_actions.add_child(grid)
		for breed in breeds:
			_album_card(grid, breed, int(counts.get(breed, 0)))

func _album_card(grid: GridContainer, breed: String, total: int) -> void:
	var cat := {"breed": breed, "id": 0}
	var lit := GameState.collected_breeds.has(breed)
	var card := Control.new()
	card.name = "Breed_" + breed
	card.custom_minimum_size = Vector2(182, 190)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_child(card)
	_ui.top_hud.plate(card, Rect2(31, 0, 120, 120), "ffebad" if lit else "ece5d8", 60)
	var texture := AtlasTexture.new()
	texture.atlas = Roster.SHEET
	texture.region = Roster.REGIONS[Roster.coat_for(cat)]
	texture.filter_clip = true
	var image: TextureRect = _ui.top_hud.image(card, texture, Rect2(37, 2, 108, 110))
	image.self_modulate = Roster.tint_for(cat) if lit else Color.BLACK
	_ui.top_hud.text(card, breed, Rect2(0, 121, 182, 35), 22, Flat.INK if lit else Flat.MUTED)
	var status := "持有 ×%d" % total if total else ("已点亮" if lit else "未点亮")
	_ui.top_hud.text(card, status, Rect2(0, 155, 182, 31), 19, Flat.MUTED)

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

func _stock_text(key: String, room: String) -> String:
	return "已摆放 %d / %d" % [GameState.furniture_placed_count(room, key), int(GameState.furniture_counts[key])]

func _furniture_icon(item: Button, key: String) -> void:
	item.icon = load("res://assets/ui/room_furniture/%s.png" % key)
	item.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	item.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	item.alignment = HORIZONTAL_ALIGNMENT_LEFT
	item.expand_icon = true
	item.add_theme_constant_override("icon_max_width", 74)
	item.add_theme_constant_override("h_separation", 14)
	item.custom_minimum_size.y = 98

func _furniture_line(key: String, level: int, placement := "", clickable := false) -> void:
	var status := "%d 级" % level if level > 0 else "未拥有"
	if level >= GameState.FURNITURE_MAX_LEVEL:
		status = "%d 级 · 已满级" % level
	var caption := "%s   ·   %s" % [NAMES[key], status]
	caption += "\n" + _effect_text(key, maxi(1, level)) if placement.is_empty() else "     " + placement
	if clickable:
		var item: Button = _ui.add_feature_button(caption + "    详情", _furniture_detail.bind(key))
		item.name = "Furniture_" + key
		_furniture_icon(item, key)
		return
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
	var line: Label = _ui.panel_line(caption)
	line.reparent(row, false)
	line.custom_minimum_size.x = 0
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _effect_text(key: String, level: int) -> String:
	match key:
		"coffee_table": return "客流 +%d%%，消费 +%d%%" % [4 * level, 4 * level]
		"window": return "拍照客权重 +%s，客流 +%d%%" % [String.num(0.65 * level, 2), 3 * level]
		"plant": return "客流 +%s%%，环境评分 +%s" % [String.num(2.5 * level, 1), String.num(1.2 * level, 1)]
		"cat_tree": return "互动评分 +%s，拍照客权重 +%s" % [String.num(0.04 * level, 2), String.num(0.25 * level, 2)]
		"bed": return "疲劳恢复 +%s / 秒，环境评分 +%s" % [String.num(0.35 * level, 2), String.num(0.5 * level, 1)]
	return "猫舍装饰，无经营加成"

func _furniture_detail(key: String) -> void:
	var level := int(GameState.furniture.get(key, 0))
	if level <= 0:
		_bag()
		return
	var room := "cafe" if key in ROOMS.cafe else "house"
	_ui.panel_start("bag", "%s详情" % NAMES[key], "持有 %d 金币    ·    同款家具共享等级" % GameState.coins)
	_furniture_line(key, level, "%s · %s" % [ROOM_NAMES[room], _stock_text(key, room)])
	_ui.panel_line("当前效果    %s" % _effect_text(key, level))
	var cost := GameState.furniture_upgrade_cost(key)
	if cost > 0:
		_ui.panel_line("升级后    %s" % _effect_text(key, level + 1))
		var label := "升级至 %d 级    ·    %d 金币" % [level + 1, cost]
		if GameState.coins < cost:
			label += "（金币不足）"
		var upgrade: Button = _ui.add_feature_button(label, _upgrade_furniture.bind(key), GameState.coins < cost, "coin", Flat.YELLOW)
		upgrade.name = "UpgradeFurniture"
	else:
		_ui.panel_line("已达到最高等级")
	_ui.add_feature_button("返回我的物品", _bag, false, "back")

func _upgrade_furniture(key: String) -> void:
	if GameState.upgrade_furniture(key):
		_ui.cafe_service.refresh_configuration()
		_ui.show_notice("%s已升至 %d 级" % [NAMES[key], int(GameState.furniture[key])])
		_ui.refresh_ui()
	else:
		_ui.show_notice("金币不足或家具已满级")
	_furniture_detail(key)

func _shop() -> void:
	_ui.panel_start("shop", "商店", "持有 %d 金币    ·    猫粮 %d 份    ·    玩具 %d 次" % [
		GameState.coins, GameState.food_stock, GameState.toy_uses])
	_ui.add_feature_button("普通猫粮 ×5   ·   150 金币", _buy.bind(GameState.buy_food.bind(5), "普通猫粮"), GameState.coins < 150, "food", "fff0c6")
	_ui.add_feature_button("高级猫粮 ×5   ·   400 金币", _buy.bind(GameState.buy_food.bind(5, true), "高级猫粮"), GameState.coins < 400, "bowl", "ffe0c3")
	_ui.add_feature_button("玩具 3 次   ·   180 金币", _buy.bind(GameState.buy_toys.bind(3), "玩具"), GameState.coins < 180, "wand", "d9eee6")
	_ui.panel_line("%s家具    ·    购买后可在装饰中摆放" % ROOM_NAMES[_ui.scene_mode])
	for key in ROOMS[_ui.scene_mode]:
		var caption := "购买%s    ·    %d 金币    ·    已有 %d 件" % [NAMES[key], GameState.FURNITURE_PRICE, GameState.furniture_counts[key]]
		var item: Button = _ui.add_feature_button(caption, _purchase_detail.bind(key))
		item.name = "Buy_" + key
		_furniture_icon(item, key)

func _purchase_detail(key: String, quantity := 1) -> void:
	var cost := GameState.FURNITURE_PRICE * quantity
	_ui.panel_start("shop", "购买%s" % NAMES[key], "持有 %d 金币    ·    已有 %d 件" % [GameState.coins, GameState.furniture_counts[key]])
	_furniture_line(key, int(GameState.furniture[key]))
	_ui.panel_line("单价 %d 金币    ·    同款效果不叠加" % GameState.FURNITURE_PRICE)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_ui.feature_actions.add_child(row)
	for delta in [-1, 0, 1]:
		if delta == 0:
			var count: Label = _ui.panel_line("%d 件" % quantity)
			count.reparent(row, false)
			count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			continue
		var next: int = quantity + delta
		var step: Button = _ui.add_feature_button("+" if delta > 0 else "-", _purchase_detail.bind(key, next),
			next < 1 or next * GameState.FURNITURE_PRICE > GameState.coins, "", Flat.MINT)
		step.name = "FurniturePlus" if delta > 0 else "FurnitureMinus"
		step.reparent(row, false)
		step.custom_minimum_size.x = 110
	var label := "确认购买    ·    %d 金币" % cost
	if cost > GameState.coins:
		label += "（金币不足）"
	var confirm: Button = _ui.add_feature_button(label, _purchase_furniture.bind(key, quantity), cost > GameState.coins, "coin", Flat.YELLOW)
	confirm.name = "ConfirmFurniture"
	_ui.add_feature_button("返回商店", _shop, false, "back")

func _purchase_furniture(key: String, quantity: int) -> void:
	if GameState.buy_furniture(key, quantity):
		_ui.cafe_service.refresh_configuration()
		_ui.show_notice("已购入%s ×%d，可前往装饰摆放" % [NAMES[key], quantity])
		_ui.refresh_ui()
	else:
		_ui.show_notice("金币不足")
	_shop()

func _buy(purchase: Callable, item: String) -> void:
	if purchase.call():
		_ui.show_notice("已购入%s" % item)
		_ui.refresh_ui()
	else:
		_ui.show_notice("金币不足")
	_shop()

func _decor() -> void:
	var room: String = _ui.scene_mode
	_ui.panel_start("decor", "%s装饰" % ROOM_NAMES[room], "选择已拥有的家具，拖动到合适的位置，保存后生效。")
	_ui.add_feature_button("开始装饰", _ui.begin_decor, false, "decor", Flat.YELLOW)
	for key in ROOMS[room]:
		var level := int(GameState.furniture.get(key, 0))
		_furniture_line(key, level, _stock_text(key, room) if level else "")
	_ui.add_feature_button("去商店购买家具", _shop, false, "shop", Flat.MINT)
