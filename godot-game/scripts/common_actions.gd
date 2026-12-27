extends RefCounted
## Shared shortcuts. Purchases and layout changes are deliberately separate.

const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const Genetics = preload("res://scripts/breeding.gd")
const Regulars = preload("res://scripts/cafe_regulars.gd")
const Dispatch = preload("res://scripts/dispatch.gd")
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
	_ui.add_feature_button("繁育限定图鉴   ·   %d / %d" % [GameState.collected_coats.size(), GameState.BREEDS.size()],
		rare_album.bind(_ui), false, "shine", "ffe7c8").name = "RareAlbum"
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
	var image: TextureRect = _ui.top_hud.image(card, Roster.portrait_for(cat), Rect2(37, 2, 108, 110))
	if not lit:
		image.self_modulate = Color.BLACK
	_ui.top_hud.text(card, breed, Rect2(0, 121, 182, 35), 22, Flat.INK if lit else Flat.MUTED)
	var status := "持有 ×%d" % total if total else ("已点亮" if lit else "未点亮")
	_ui.top_hud.text(card, status, Rect2(0, 155, 182, 31), 19, Flat.MUTED)

func rare_album(main) -> void:
	_ui = main
	GameState.record_owned_breeds()
	_ui.panel_start("album", "繁育限定图鉴", "限定色  %d / %d    ·    异瞳  %d / %d\n同品种连续 5 只未出限定色，第 6 只必出" % [
		GameState.collected_coats.size(), GameState.BREEDS.size(), GameState.collected_eyes.size(), GameState.BREEDS.size()])
	_ui.add_feature_button("返回品种图鉴", _album, false, "back")
	for tier in range(1, GameState.MAX_TIER + 1):
		var open := tier <= GameState.house_level
		var heading: Label = _ui.panel_line("%d 阶  ·  %s" % [tier, "点击查看限定外观" if open else "猫舍 %d 级开放" % tier])
		heading.add_theme_stylebox_override("normal", Flat.box("daeee3" if open else Flat.SOFT, 23))
		var grid := GridContainer.new()
		grid.columns = 3
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		grid.add_theme_constant_override("h_separation", 10)
		_ui.feature_actions.add_child(grid)
		for breed in GameState.breeds_at_tier(tier):
			var coat := GameState.collected_coats.has(breed)
			var eyes := GameState.collected_eyes.has(breed)
			var rare := Genetics.rare_name(breed)
			var cat := {"breed": breed, "coat_variant": rare, "odd_eyes": eyes}
			var card: Button = _ui.top_hud.button(grid, "Rare_" + breed, Rect2(), _rare_detail.bind(breed))
			card.custom_minimum_size = Vector2(182, 243)
			_ui.top_hud.plate(card, Rect2(0, 0, 182, 243), "f8ebce" if coat else "f2ece3", 22)
			var preview: TextureRect = _ui.top_hud.image(card, Roster.portrait_for(cat), Rect2(32, 5, 118, 118))
			if not coat:
				preview.self_modulate = Color.BLACK
			_ui.top_hud.text(card, breed, Rect2(0, 122, 182, 32), 21)
			_ui.top_hud.text(card, rare, Rect2(0, 153, 182, 32), 21, "914530")
			var mark := "已点亮" if coat else "未点亮"
			_ui.top_hud.text(card, mark + (" · 异瞳" if eyes else ""), Rect2(0, 192, 182, 36), 19, "246854" if coat or eyes else Flat.MUTED)

func _rare_detail(breed: String) -> void:
	var offset: int = _ui._scroll.scroll_vertical
	var rare := Genetics.rare_name(breed)
	var coat := GameState.collected_coats.has(breed)
	var eyes := GameState.collected_eyes.has(breed)
	var cat := {"breed": breed, "coat_variant": rare, "odd_eyes": eyes}
	_ui.panel_start("album", rare, "%s  ·  繁育限定外观%s" % [breed, "" if coat else "预览"])
	var pair := Control.new()
	pair.custom_minimum_size = Vector2(578, 312)
	pair.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ui.feature_actions.add_child(pair)
	for i in 2:
		var x := 299 * i
		_ui.top_hud.plate(pair, Rect2(x, 0, 279, 312), Flat.SOFT if i == 0 else "fae8cc", 32)
		var coat_cat := {"breed": breed} if i == 0 else cat
		_ui.top_hud.image(pair, Roster.portrait_for(coat_cat), Rect2(x+12, 6, 255, 256))
		var title := "常规外观" if i == 0 else rare + (" · 异瞳" if eyes else "")
		_ui.top_hud.text(pair, title, Rect2(x+5, 257, 269, 46), 24, Flat.MUTED if i == 0 else "914530")
	_ui.panel_line("限定色%s    ·    异瞳%s" % ["已点亮" if coat else "未点亮", "已发现" if eyes else "未发现"])
	var tier := GameState.breed_tier(breed)
	if tier > GameState.house_level:
		_ui.panel_line("猫舍升到 %d 级后，才可繁育这个品种。" % tier)
	else:
		_ui.panel_line("选择至少一只%s参与繁育。两只同品种配对时，小猫一定是这个品种，限定色概率额外增加 8 个百分点。" % breed)
		_ui.panel_line("最多再出生 %d 只%s，必得「%s」。" % [Genetics.GUARANTEE - int(GameState.coat_misses.get(breed, 0)), breed, rare])
	_ui.add_feature_button("返回限定图鉴", _back_to_rare.bind(offset), false, "back", Flat.MINT)
	_ui.add_feature_button("前往繁育", _ui.open_action.bind("breed"), false, "breed", Flat.YELLOW)

func _back_to_rare(offset: int) -> void:
	rare_album(_ui)
	_ui._scroll.set_deferred("scroll_vertical", offset)

func _events() -> void:
	var pending := GameState.events.filter(func(item): return item.get("status") == "待处理")
	var friends := GameState.cats.filter(func(cat): return not Regulars.profile(cat).is_empty())
	_ui.panel_start("event", "事件列表", "待处理 %d 件    ·    常客 %d 位" % [pending.size(), friends.size()])
	if not pending:
		_ui.empty_note("今天的信已读完" if friends else "让猫咪上岗接待客人，有机会收到常客来信。", "moon")
	for item in pending:
		if item.get("kind") == "adoption":
			_photo(item)
			continue
		if item.get("kind") == "regular":
			_letter(item)
			continue
		_ui.panel_line("%s\n%s" % [item.title, item.description])
		_ui.add_feature_button("接受   ·   获得 %d 金币" % item.reward, _resolve.bind(item, true), false, "check", Flat.MINT)
		_ui.add_feature_button("婉拒", _resolve.bind(item, false), false, "close")
	if not friends.is_empty():
		_ui.panel_line("常客手记    ·    指名互动后可获得额外小费")
	for cat in friends:
		var record: Dictionary = cat.regular
		var caption := "%s  ×  %s    ·    回访 %d 次\n" % [cat.name, record.name, record.visits]
		if record.stage == Regulars.FINISHED:
			caption += "%s    ·    小费 +%d" % [record.memory, record.tips]
		elif record.pending:
			caption += "等待回信"
		elif not cat.at_cafe:
			caption += "安排上岗后，常客会再来找它"
		else:
			caption += "期待下次见面    ·    小费 +%d" % record.tips
		var button: Button = _ui.add_feature_button(caption, _ui.open_cat_profile.bind(int(cat.id)), false, "", "e5f1e8", Roster.coat_for(cat))
		Roster.tint_button_icon(button, cat)

func _photo(item: Dictionary) -> void:
	var photo := Control.new()
	photo.custom_minimum_size = Vector2(578, 310)
	photo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.feature_actions.add_child(photo)
	var hud = _ui.top_hud
	hud.plate(photo, Rect2(0, 0, 578, 310), "f9ebd5", 28)
	hud.plate(photo, Rect2(18, 26, 220, 258), Flat.PAPER, 16)
	hud.image(photo, Roster.WINDOW, Rect2(28, 35, 200, 173))
	hud.image(photo, Roster.portrait_for(item.cat), Rect2(49, 51, 156, 156))
	hud.image(photo, Flat.icon(item.glyph), Rect2(166, 144, 55, 55))
	hud.text(photo, item.title, Rect2(21, 212, 214, 54), 22, "834835").text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hud.text(photo, item.family + " 来信", Rect2(248, 32, 313, 47), 26, "28594b")
	var letter: Label = hud.text(photo, item.description + " 谢谢你！", Rect2(264, 78, 285, 206), 22)
	letter.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ui.add_feature_button("收下照片", _read_photo.bind(int(item.id)), false, "camera", Flat.MINT).name = "ReadPhoto%d" % item.id

func _read_photo(id: int) -> void:
	GameState.resolve_event(id)
	_events()
	_ui.refresh_ui()

func _letter(item: Dictionary) -> void:
	var step := int(item.step)
	var cat := GameState.get_cat(int(item.cat_id))
	if cat.is_empty():
		return
	var title: Label = _ui.panel_line("%s    ·    %d / %d" % [item.title, step + 1, Regulars.FINISHED])
	title.add_theme_color_override("font_color", Color(Flat.INK))
	title.add_theme_stylebox_override("normal", Flat.box("ffe9bb", 24))
	var letter := Panel.new()
	letter.custom_minimum_size.y = 200
	letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	letter.add_theme_stylebox_override("panel", Flat.box("f7efdf", 26))
	_ui.feature_actions.add_child(letter)
	_ui.top_hud.plate(letter, Rect2(26, 36, 136, 136), "fff9ee", 68)
	_ui.top_hud.image(letter, Roster.portrait_for(cat), Rect2(28, 28, 132, 132))
	_ui.top_hud.image(letter, Flat.icon("heart_note"), Rect2(111, 128, 64, 64))
	var message: Label = _ui.top_hud.text(letter, "%s 来信\n%s" % [item.guest, item.description],
		Rect2(187, 8, 374, 184), 22, Flat.INK)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	message.add_theme_constant_override("line_spacing", 3)
	message.minimum_size_changed.connect(func():
		letter.custom_minimum_size.y = maxf(200, message.get_combined_minimum_size().y + 16)
		message.size.y = letter.custom_minimum_size.y - 16)
	var options: Array = Regulars.OPTIONS[step]
	var caption := String(options[0])
	var offer := ""
	if step == 3:
		var blocked := Regulars.outing_blocked(GameState, cat)
		if blocked.is_empty():
			var route: Dictionary = Dispatch.ROUTES[Regulars.STREET]
			offer = Dispatch.reward_text([Dispatch.quote(cat, Regulars.STREET)])
			caption += "  ·  %d 分钟  ·  饱腹 −%d\n%s，不影响营业" % [
				route.minutes, route.cost, offer]
		else:
			caption += "  ·  " + blocked + "，点此重试"
	var icon: String = ["heart_note", "camera", "paw", "dispatch", "yarn", "album"][step]
	_ui.add_feature_button(caption, _resolve.bind(item, true, offer), false, icon, Flat.YELLOW).name = "Reply%d" % item.id
	if options.size() > 1:
		_ui.add_feature_button(options[1], _resolve.bind(item, false), false, "close" if step == 0 else "love").name = "Alternative%d" % item.id

func _resolve(item: Dictionary, accept: bool, offer := "") -> void:
	if item.get("kind") == "regular":
		if int(item.step) == 3 and accept:
			var cat := GameState.get_cat(int(item.cat_id))
			var blocked := Regulars.outing_blocked(GameState, cat)
			if not blocked.is_empty():
				_ui.show_notice(blocked)
				_events()
				return
			if offer != Dispatch.reward_text([Dispatch.quote(cat, Regulars.STREET)]):
				_ui.show_notice("猫咪状态变化，已更新预计奖励")
				_events()
				return
		if GameState.resolve_event(int(item.id), accept):
			var message := "已回信，期待下次见面"
			if item.status == "已拒绝":
				message = "已婉拒来信"
			elif int(item.step) == 3 and accept:
				message = "已安排街拍，不影响原有排班"
				_ui.cafe_service.refresh_configuration()
			elif int(item.step) == Regulars.FINISHED - 1:
				message = "已将明信片收进猫咪档案"
			_ui.show_notice(message)
			_ui.refresh_ui()
		_events()
		return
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
