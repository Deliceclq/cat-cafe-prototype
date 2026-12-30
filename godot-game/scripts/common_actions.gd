extends RefCounted
## Shared shortcuts. Purchases and layout changes are deliberately separate.

const Flat = preload("res://scripts/flat_ui.gd")
const Care = preload("res://scripts/care.gd")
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
const Tasks = preload("res://scripts/tasks.gd")
const Guide = preload("res://scripts/first_steps.gd")

var _ui
var _visitors := preload("res://scripts/visitor_view.gd").new()
var _shop := preload("res://scripts/shop_view.gd").new()
var _weekly := false
var _event_index := 0
var _bag_room := "house"
var _bag_category := "furniture"

# The inventory deliberately follows the shop taxonomy.  Keep the stock key
# next to the presentation data so adding a new consumable does not require a
# second, long inventory row in the panel.
const BAG_CATEGORIES := {
	"furniture": "家具",
	"food": "食物",
	"health": "护理",
	"toy": "玩具",
	"boost": "加速道具",
}
const BAG_GOODS := {
	"food": {"name": "普通猫粮", "icon": "food", "stock": "food_stock", "unit": "份", "hint": "饱腹 +20 · 心情 +3 · 健康 +2"},
	"premium": {"name": "高级猫粮", "icon": "bowl", "stock": "premium_food", "unit": "份", "hint": "饱腹 +40 · 自然消耗减半"},
	"health": {"name": "营养护理包", "icon": "health", "stock": "health_items", "unit": "份", "hint": "使用后恢复 25 点健康"},
	"toy": {"name": "普通玩具", "icon": "wand", "stock": "toy_uses", "unit": "次", "hint": "每次陪玩增加 12 点心情"},
	"premium_toys": {"name": "高级玩具", "icon": "wand", "stock": "premium_toys", "unit": "次", "hint": "每次陪玩增加更多心情"},
	"breed": {"name": "繁育加速", "icon": "breed", "stock": "breed_boosts", "unit": "份", "hint": "减少本窝繁育等待时间"},
	"clinic": {"name": "治疗加速", "icon": "clinic", "stock": "treatment_boosts", "unit": "份", "hint": "缩短治疗室等待时间"},
}

func open(key: String, main) -> void:
	if not GameState.unlocked(key):
		return
	_ui = main
	match key:
		"manager": _manager()
		"bag": _bag()
		"album": _album()
		"event": _events()
		"task": _tasks(Tasks.available_reward(GameState, true) and not Tasks.available_reward(GameState, false))
		"shop": open_shop(main)
		"decor": _decor()

func _manager() -> void:
	var rank := GameState.manager_level()
	var base := GameState.Manager.threshold(rank)
	var need := GameState.Manager.threshold(rank+1) - base
	var earned := GameState.manager_xp() - base
	_ui.panel_start("manager", "店长设置", "声望 %d    ·    猫咖 %d 级    ·    猫舍 %d 级" % [
		GameState.reputation, GameState.cafe_level, GameState.house_level])
	var row: Control = _ui.meter("", earned, need, "star")
	var hud = _ui.top_hud
	var title: String = GameState.manager.name
	var width := ceilf(Flat.font().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x)
	var edit: Button = hud.button(row, "RenameManager", Rect2(76, 0, maxf(134, width + 68), 84), _ui.open_rename)
	edit.mouse_filter = Control.MOUSE_FILTER_PASS
	hud.text(edit, title, Rect2(14, 5, width + 4, 51), 28).name = "ManagerName"
	hud.image(edit, Flat.FEATHER, Rect2(width + 24, 16, 30, 30)).name = "Feather"
	var level: Label = hud.text(row, "Lv.%d" % rank, Rect2(144 + width, 11, 86, 39), 22, "32634f")
	level.add_theme_stylebox_override("normal", Flat.box("ddf0e5", 20))
	var xp: Label = hud.text(row, "经验  %d / %d" % [earned, need], Rect2(398, 5, 160, 51), 23, Flat.MUTED)
	xp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if rank < Guide.FEATURES.size() - 1:
		_ui.panel_line("再得 %d 经验，解锁%s" % [need-earned, Guide.FEATURES[rank+1]])
	_ui.add_feature_button("查看解锁等级和经验来源", _milestones, false, "shine", Flat.YELLOW).name = "Milestones"
	var resume := "开启新手引导"
	if GameState.manager.birth > 0 and GameState.manager.house_steps.size() < GameState.Manager.HOUSE_XP.size():
		resume = "继续新手引导  ·  探索猫舍"
	_ui.add_feature_button("跳过新手引导" if GameState.guide_active() else resume, _toggle_guide, false, "paw", Flat.MINT).name = "ToggleGuide"
	_ui.add_feature_button("关闭角标提醒" if GameState.settings.badges else "开启角标提醒", _toggle_badges, false, "event", Flat.MINT)
	_ui.add_feature_button("保存到本机并返回登录页", _ui.logout, false, "back")
	_ui.add_feature_button("删除本机存档", _delete_save, false, "close", "f3c7b6").name = "DeleteSave"

func _toggle_guide() -> void:
	GameState.set_guide(not GameState.guide_active())
	_ui._close_page()

func _delete_save() -> void:
	_ui.panel_start("manager", "删除本机存档", "当前存档的猫咪、金币和经营进度都会清除。\n删除后无法恢复，确定要重新开始吗？")
	_ui.add_feature_button("取消，保留存档", _manager, false, "back", Flat.MINT).name = "CancelDeleteSave"
	var confirm: Button = _ui.add_feature_button("确认删除并重新开始", _confirm_delete, true, "close", "eaa18c")
	confirm.name = "ConfirmDeleteSave"
	confirm.get_tree().create_timer(0.4).timeout.connect(confirm.set_disabled.bind(false))

func _confirm_delete() -> void:
	if not GameState.delete_save():
		_ui.show_notice("未能删除本机存档，当前进度已保留")
		return
	# GameState is an autoload. Replace its data and restart the scene so no
	# active customer, old receipt or cached UI can carry over to the new game.
	GameState.reset_for_new_game()
	_ui.get_tree().reload_current_scene()

func _milestones() -> void:
	var rank := GameState.manager_level()
	_ui.panel_start("manager", "店长成长", "%s Lv.%d    ·    累计 %d 经验\n收款每 20 金币 +1 经验，花金币不扣经验" % [GameState.manager.name, rank, GameState.manager_xp()])
	_ui.add_feature_button("返回店长设置", _manager, false, "back", Flat.MINT)
	var hud = _ui.top_hud
	var icons := ["", "cats", "breed", "task", "decor", "event", "dispatch", "market", "menu", "promo", "heart_note"]
	for i in range(1, Guide.FEATURES.size()):
		var row := Control.new()
		row.custom_minimum_size = Vector2(578, 73)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.feature_actions.add_child(row)
		hud.plate(row, Rect2(0, 0, 578, 73), "ffecb6" if i == rank+1 else ("e2f2e9" if i <= rank else Flat.SOFT), 24)
		hud.image(row, Flat.icon(icons[i]), Rect2(13, 6, 61, 61))
		hud.text(row, "Lv.%d" % i, Rect2(81, 11, 88, 50), 23, "387362")
		var label: Label = hud.text(row, Guide.FEATURES[i], Rect2(186, 10, 230, 52), 25)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var status := "已解锁" if i <= rank else "%d 经验" % GameState.Manager.threshold(i)
		hud.text(row, status, Rect2(405, 12, 157, 50), 22, "387362" if i <= rank else "805238")
	_ui.panel_line("首次收款、首次手动排班各 +10 经验\n首次喂食不同的猫，前 3 只各 +5，前 2 次陪玩各 +5\n揭晓小猫前 3 窝各 +15，以后每窝 +4")
	_ui.panel_line("猫舍首次检查照护 +15，检查清洁度和床位各 +10\n首次保存猫舍布局 +20，重复操作不再增加")
	_ui.panel_line("完成派遣或处理事件各 +5 经验\n领取每日任务 +5，每周任务 +15\n店长经验和声望分开计算，声望会吸引更多客人")

func _toggle_badges() -> void:
	GameState.settings.badges = not GameState.settings.badges
	GameState.save_game()
	_ui.refresh_ui()
	_manager()

func _bag() -> void:
	if _ui.scene_mode in ROOM_NAMES:
		_bag_room = _ui.scene_mode
	_bag_view(_bag_room, _bag_category)

func _bag_view(room: String, category: String) -> void:
	_bag_room = room if ROOM_NAMES.has(room) else "house"
	var allowed := _bag_categories_for(_bag_room)
	_bag_category = category if category in allowed else String(allowed[0])
	var total := _bag_total_items()
	_ui.panel_start("bag", "我的物品", "已拥有 %d 类物品 · 选择分类查看库存，家具可直接进入装饰" % total)
	var hud = _ui.top_hud
	var tabs := Control.new()
	tabs.name = "BagTabs"
	tabs.position = Vector2.ZERO
	tabs.size = Vector2(578, 154)
	tabs.custom_minimum_size = Vector2(578, 154)
	tabs.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hud.plate(tabs, Rect2(0, 0, 578, 154), Flat.SOFT, 28)
	for i in 2:
		var target := "house" if i == 0 else "cafe"
		var tab: Button = hud.button(tabs, "BagRoom_" + target, Rect2(i * 289, 0, 289, 68), _bag_view.bind(target, "furniture"))
		Flat.skin(tab, Flat.MINT if target == _bag_room else Flat.PAPER, 24, 30)
		tab.text = ROOM_NAMES[target] + "用品"
		if not GameState.unlocked("decor"):
			tab.disabled = true
	for i in allowed.size():
		var key := String(allowed[i])
		var width := floorf(578.0 / allowed.size())
		var tab: Button = hud.button(tabs, "BagCategory_" + key, Rect2(i * width, 76, width - 6, 62), _bag_view.bind(_bag_room, key))
		Flat.skin(tab, Flat.YELLOW if key == _bag_category else Flat.PAPER, 19, 25)
		tab.text = BAG_CATEGORIES[key]
	_ui.feature_tabs.add_child(tabs)
	if _bag_category == "furniture":
		if GameState.unlocked("decor"):
			_render_bag_furniture(_bag_room)
		else:
			_ui.empty_note("店长 4 级开放家具和装饰", "decor")
	else:
		_render_bag_goods(_bag_category)

func _bag_categories_for(room: String) -> Array:
	if room == "cafe":
		return ["furniture"]
	var result: Array = ["furniture", "food", "health", "toy"]
	if GameState.unlocked("breed"):
		result.append("boost")
	return result

func _bag_total_items() -> int:
	var count := 0
	for room in ROOM_NAMES:
		for key in ROOMS[room]:
			if int(GameState.furniture_counts.get(key, 0)) > 0:
				count += 1
	for group in ["food", "health", "toy", "boost"]:
		for key in _bag_goods_for(group):
			if int(GameState.get(String(BAG_GOODS[key].stock))) > 0:
				count += 1
	return count

func _bag_goods_for(category: String) -> Array:
	match category:
		"food": return ["food", "premium"]
		"health": return ["health"]
		"toy": return ["toy", "premium_toys"]
		"boost": return ["breed", "clinic"]
	return []

func _render_bag_goods(category: String) -> void:
	var grid := GridContainer.new()
	grid.name = "BagGoodsGrid"
	grid.columns = 3
	grid.custom_minimum_size.x = 578
	grid.add_theme_constant_override("h_separation", 13)
	grid.add_theme_constant_override("v_separation", 14)
	_ui.feature_actions.add_child(grid)
	for key in _bag_goods_for(category):
		_bag_goods_card(grid, key)

func _bag_goods_card(grid: GridContainer, key: String) -> void:
	var data: Dictionary = BAG_GOODS[key]
	var card := Control.new()
	card.name = "BagItem_" + key
	card.custom_minimum_size = Vector2(184, 228)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_child(card)
	_ui.top_hud.plate(card, Rect2(0, 0, 184, 228), "f6efdf", 26)
	_ui.top_hud.plate(card, Rect2(37, 10, 110, 110), "ffedc0" if key in ["food", "premium"] else "f7dfd4", 55)
	_ui.top_hud.image(card, Flat.icon(String(data.icon)), Rect2(43, 16, 98, 98))
	_ui.top_hud.text(card, String(data.name), Rect2(5, 121, 174, 31), 21)
	var amount := int(GameState.get(String(data.stock)))
	_ui.top_hud.text(card, "已拥有 ×%d %s" % [amount, data.unit], Rect2(5, 154, 174, 29), 18, Flat.INK if amount > 0 else Flat.MUTED)
	_ui.top_hud.text(card, String(data.hint), Rect2(7, 184, 170, 34), 14, Flat.MUTED)

func _render_bag_furniture(room: String) -> void:
	var grid := GridContainer.new()
	grid.name = "BagFurnitureGrid"
	grid.columns = 3
	grid.custom_minimum_size.x = 578
	grid.add_theme_constant_override("h_separation", 13)
	grid.add_theme_constant_override("v_separation", 14)
	_ui.feature_actions.add_child(grid)
	for key in ROOMS[room]:
		_bag_furniture_card(grid, key, room)

func _bag_furniture_card(grid: GridContainer, key: String, room: String) -> void:
	var card := Control.new()
	card.name = "BagFurniture_" + key
	card.custom_minimum_size = Vector2(184, 282)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_child(card)
	_ui.top_hud.plate(card, Rect2(0, 0, 184, 282), "f6efdf", 26)
	_ui.top_hud.plate(card, Rect2(34, 9, 116, 116), "deefe6", 58)
	_ui.top_hud.image(card, load("res://assets/ui/room_furniture/%s.png" % key), Rect2(33, 8, 118, 118))
	_ui.top_hud.text(card, NAMES[key], Rect2(5, 128, 174, 30), 21)
	var owned := int(GameState.furniture_counts.get(key, 0))
	var placed := GameState.furniture_placed_count(room, key)
	_ui.top_hud.text(card, "已拥有 ×%d" % owned, Rect2(6, 160, 86, 27), 17, Flat.INK if owned > 0 else Flat.MUTED)
	_ui.top_hud.text(card, "已摆放 %d" % placed, Rect2(94, 160, 84, 27), 16, Flat.MUTED)
	var detail: Button = _ui.top_hud.button(card, "Detail", Rect2(8, 196, 78, 63), _furniture_detail.bind(key))
	Flat.skin(detail, Flat.PAPER, 18, 22)
	detail.text = "详情"
	var decorate: Button = _ui.top_hud.button(card, "Decorate", Rect2(96, 196, 80, 63), _decorate_room.bind(room))
	Flat.skin(decorate, Flat.YELLOW, 18, 22)
	decorate.text = "装饰"
	decorate.disabled = owned <= 0

func _decorate_room(room: String) -> void:
	if not GameState.unlocked("decor"):
		return
	_ui._close_page()
	if _ui.scene_mode == room:
		_ui.open_action("decor")
	else:
		_ui._go_to_room(room, "decor")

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
		var hint := ("市场已开放" if GameState.unlocked("market") else "品阶已开放") if available else "猫舍 %d 级开放" % tier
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
	if not GameState.unlocked("album"):
		return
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
		_ui.top_hud.image(pair, Roster.portrait_for(coat_cat, true), Rect2(x+12, 6, 255, 256))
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

func _event_page_nav(total: int, index: int) -> void:
	if total <= 1:
		return
	var row := Control.new()
	row.name = "EventPager"
	row.custom_minimum_size = Vector2(0, 68)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.feature_actions.add_child(row)
	var previous: Button = _ui.top_hud.button(row, "PreviousEvent", Rect2(0, 0, 180, 68), _events.bind(index - 1))
	Flat.skin(previous, Flat.SOFT, 21, 28)
	previous.text = "‹  上一件"
	previous.disabled = index <= 0
	var counter: Label = _ui.top_hud.text(row, "%d / %d" % [index + 1, total], Rect2(190, 0, 198, 68), 22, Flat.MUTED)
	counter.name = "EventCounter"
	var next: Button = _ui.top_hud.button(row, "NextEvent", Rect2(398, 0, 180, 68), _events.bind(index + 1))
	Flat.skin(next, Flat.MINT, 21, 28)
	next.text = "下一件  ›"
	next.disabled = index >= total - 1

func _events(index := -1) -> void:
	var pending := GameState.events.filter(func(item): return item.get("status") == "待处理")
	var friends := GameState.cats.filter(func(cat): return not Regulars.profile(cat).is_empty())
	_ui.panel_start("event", "事件列表", "待处理 %d 件    ·    常客 %d 位" % [pending.size(), friends.size()])
	if not pending:
		_event_index = 0
		_ui.add_guide_link(["task", "play", "dispatch", "shift", "done"])
		_ui.empty_note("邀请和来信都处理好了。\n有猫上岗营业时，每隔 3～6 分钟会有新邀请。", "moon")
		return
	_event_index = clampi(index if index >= 0 else _event_index, 0, pending.size() - 1)
	_event_page_nav(pending.size(), _event_index)
	# Present one event per page. Resolving it removes it from the pending list,
	# and rebuilding at the same index naturally advances to the next event.
	var item: Dictionary = pending[_event_index]
	if item.get("kind") == "visit":
		_visitors.card(_ui, item)
	elif item.get("kind") == "adoption":
		_photo(item)
	elif item.get("kind") == "regular":
		_letter(item)
	else:
		_ui.panel_line("%s\n%s" % [item.title, item.description])
		_ui.add_feature_button("接受   ·   获得 %d 金币" % item.reward, _resolve.bind(item, true), false, "check", Flat.MINT)
		_ui.add_feature_button("婉拒", _resolve.bind(item, false), false, "close")
	return
	# Kept below the event page for the empty-state view only.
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

## Reopen the event sheet without resetting the current page. Resolving an
## event calls this so the next pending invitation is shown immediately.
func refresh_events() -> void:
	_events(_event_index)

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
	refresh_events()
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
	if step == 1:
		caption = caption % Regulars.photo_reward(item)
	elif step == 3:
		var blocked := Regulars.outing_blocked(GameState, cat)
		if blocked.is_empty():
			var route: Dictionary = Dispatch.ROUTES[Regulars.STREET]
			offer = Regulars.outing_quote(GameState, cat, item)
			caption += "  ·  %d 分钟  ·  饱腹 −%d\n回程共 %s" % [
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
				refresh_events()
				return
			if offer != Regulars.outing_quote(GameState, cat, item):
				_ui.show_notice("猫咪状态变化，已更新预计奖励")
				refresh_events()
				return
		if GameState.resolve_event(int(item.id), accept):
			var message := "已回信，期待下次见面"
			if item.status == "已拒绝":
				message = "已婉拒来信"
			elif int(item.step) == 1 and accept:
				message = "合影完成，获得 %d 金币" % Regulars.photo_reward(item)
			elif int(item.step) == 3 and accept:
				message = "已安排街拍，不影响原有排班"
				_ui.cafe_service.refresh_configuration()
			elif int(item.step) == Regulars.FINISHED - 1:
				message = "已将明信片收进猫咪档案"
			_ui.show_notice(message)
			_ui.refresh_ui()
		refresh_events()
		return
	if item.status == "待处理" and GameState.resolve_event(int(item.id), accept):
		_ui.show_notice("获得 %d 金币" % item.reward if accept else "已婉拒")
		_ui.refresh_ui()
	refresh_events()

func tick_day() -> void:
	if Tasks.roll(GameState):
		GameState.save_game()

func task_ready() -> bool:
	if not GameState.unlocked("task"):
		return false
	if is_instance_valid(_ui) and _ui._page == "task" and _ui.feature_panel.visible:
		_refresh_tasks()
	return Tasks.available_reward(GameState, false) or Tasks.available_reward(GameState, true)

func _tasks(weekly: bool) -> void:
	tick_day()
	_weekly = weekly
	var intro := "零点刷新  ·  猫舍 %d 级  ·  每项 +5 经验和 1 声望" % GameState.tasks.task_day_level
	if weekly:
		intro = "周一刷新  ·  猫舍 %d 级  ·  每项 +15 经验和 3 声望" % GameState.tasks.task_week_level
		intro += "\n每窝 1～4 点，按基础时长计算，加速不减分"
	_ui.panel_start("task", "店长任务", intro)
	var hud = _ui.top_hud
	var tabs := Control.new()
	tabs.name = "TaskTabs"
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs.custom_minimum_size = Vector2(578, 74)
	tabs.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ui.feature_actions.add_child(tabs)
	hud.plate(tabs, Rect2(0, 0, 578, 74), Flat.SOFT, 37)
	for i in 2:
		var tab: Button = hud.button(tabs, "TaskWeekly" if i else "TaskDaily", Rect2(289 * i, 0, 289, 74), _tasks.bind(i == 1))
		if weekly == (i == 1):
			hud.plate(tab, Rect2(4, 4, 281, 66), Flat.MINT, 33)
		hud.text(tab, "", Rect2(0, 0, 289, 74), 24).name = "Caption"
		hud.plate(tab, Rect2(253, 14, 16, 16), Flat.CORAL, 8).name = "Ready"
	for key in Tasks.available(GameState, weekly):
		_task_row(key)
	_refresh_tasks()

func _task_row(key: String) -> void:
	var task := Tasks.definition(key)
	var hud = _ui.top_hud
	var row := Control.new()
	row.name = key
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(578, 128)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ui.feature_actions.add_child(row)
	hud.plate(row, Rect2(0, 0, 578, 128), "f7efe0", 29)
	hud.plate(row, Rect2(13, 17, 94, 94), Flat.PAPER, 47)
	hud.image(row, Flat.icon(task.icon), Rect2(19, 23, 82, 82))
	var title: Label = hud.text(row, task.name, Rect2(123, 7, 180, 39), 25)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var reward: Label = hud.text(row, Tasks.reward_text(key, GameState.tasks), Rect2(123, 46, 283, 35), 20, "8d4c2f")
	reward.name = "Reward"
	reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var progress := ProgressBar.new()
	progress.name = "Progress"
	progress.show_percentage = false
	progress.max_value = Tasks.target(GameState.tasks, key)
	progress.add_theme_stylebox_override("background", Flat.box("e9ddc7", 8))
	progress.add_theme_stylebox_override("fill", Flat.box("64b093", 8))
	hud.place(row, progress, Rect2(123, 92, 277, 16))
	var count: Label = hud.text(row, "", Rect2(305, 8, 250, 39), 20, Flat.MUTED)
	count.name = "Count"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var button: Button = hud.button(row, "Claim_" + key, Rect2(410, 51, 154, 63), _claim.bind(key))
	Flat.skin(button, Flat.YELLOW, 23, 30)

func _refresh_tasks() -> void:
	# Update only labels, meters and claimability while the cafe is running.
	# Keep tap targets stable even if a guest pays during a touch.
	var data := GameState.tasks
	var content: Control = _ui.feature_actions
	for i in 2:
		var tab := content.get_node("TaskTabs/TaskWeekly" if i else "TaskTabs/TaskDaily")
		var keys := Tasks.available(GameState, i == 1)
		var done := 0
		for key in keys:
			if data.get(key + "_claimed", false):
				done += 1
		tab.get_node("Caption").text = "%s   %d / %d" % ["每周任务" if i else "每日任务", done, keys.size()]
		tab.get_node("Ready").visible = Tasks.available_reward(GameState, i == 1)
	for key in Tasks.available(GameState, _weekly):
		if not content.has_node(key):
			_tasks(_weekly)
			return
		var row := content.get_node(key)
		var target := Tasks.target(data, key)
		var count := mini(target, int(data.get(key, 0)))
		row.get_node("Count").text = "%d / %d %s" % [count, target, Tasks.definition(key).unit]
		row.get_node("Progress").value = count
		var button: Button = row.get_node("Claim_" + key)
		button.disabled = not Tasks.claimable(data, key)
		button.text = "已领取" if data.get(key + "_claimed", false) else ("进行中" if button.disabled else "领取奖励")

func _claim(key: String) -> void:
	if Tasks.roll(GameState):
		GameState.save_game()
		_tasks(_weekly)
		_ui.show_notice("任务已刷新，请重新选择")
	elif Tasks.claim(GameState, key):
		_ui.show_notice("%s  ·  经验 +%d  声望 +%d" % [Tasks.reward_text(key, GameState.tasks), Tasks.reputation(key) * 5, Tasks.reputation(key)])
	_ui.refresh_ui()
	if not _ui.feature_actions.has_node("GuideNext"):
		_ui.add_guide_link(["play", "event", "dispatch", "shift", "done"])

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
	# The shared room rating has a cap. Show only the contribution this
	# piece can actually add alongside the player's other furniture.
	var other := 0.0
	match key:
		"litter_box":
			return "清洁度消耗 -%d%%" % (Care.CLEANING_REDUCTION * level)
		"cat_tree":
			return "心情消耗 -%d%%\n互动评分 +%s，拍照客权重 +%s" % [
				Care.MOOD_REDUCTION * level, String.num(Care.TREE_INTERACTION * level, 2), String.num(Care.TREE_PHOTO * level, 2)]
		"bed":
			other = int(GameState.furniture.plant) * Care.PLANT_RATING
			return "每秒恢复疲劳 %s\n顾客评分 +%s" % [String.num(Care.BASE_RECOVERY + Care.BED_RECOVERY * level, 2),
				String.num(minf(Care.RATING_CAP - other, Care.BED_RATING * level), 1)]
		"coffee_table":
			return "餐饮单价 +%d%%，客流 +%d%%" % [Care.TABLE_PERCENT * level, Care.TABLE_PERCENT * level]
		"window":
			return "拍照客权重 +%s，客流 +%d%%" % [String.num(Care.WINDOW_PHOTO * level, 2), Care.WINDOW_TRAFFIC * level]
		"plant":
			other = int(GameState.furniture.bed) * Care.BED_RATING
			return "顾客评分 +%s，客流 +%s%%" % [String.num(minf(Care.RATING_CAP - other, Care.PLANT_RATING * level), 1),
				String.num(Care.PLANT_TRAFFIC * level, 1)]
	return ""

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
		var preview: Label = _ui.panel_line("升级后    %s" % _effect_text(key, level + 1))
		preview.add_theme_color_override("font_color", Color("347961"))
		var label := "升级至 %d 级    ·    %d 金币" % [level + 1, cost]
		if GameState.coins < cost:
			label += "（金币不足）"
		var upgrade: Button = _ui.add_feature_button(label, _upgrade_furniture.bind(key), GameState.coins < cost, "coin", Flat.YELLOW)
		Flat.price_button(upgrade, cost, GameState.coins)
		upgrade.name = "UpgradeFurniture"
	else:
		_ui.panel_line("已达到最高等级")
	_ui.panel_line("拥有即生效，同款效果不叠加")
	_ui.add_feature_button("返回我的物品", _bag, false, "back")

func _upgrade_furniture(key: String) -> void:
	if GameState.upgrade_furniture(key):
		_ui.cafe_service.refresh_configuration()
		_ui.show_notice("%s已升至 %d 级" % [NAMES[key], int(GameState.furniture[key])])
		_ui.refresh_ui()
	else:
		_ui.show_notice("金币不足或家具已满级")
	_furniture_detail(key)

func open_shop(main, category := "all") -> void:
	_ui = main
	_shop.open(main, category, NAMES, _effect_text)

func _decor() -> void:
	if not GameState.unlocked("decor"):
		return
	var room: String = _ui.scene_mode
	var prompt := "选中家具后可拖动或旋转，每次旋转 90°。保存布局后生效。"
	if room == "house" and "decor" not in GameState.manager.house_steps:
		prompt = "试着把猫砂盆拖到绿格，也可以保留原位。\n点「保存布局」生效，首次 +%d 经验。" % GameState.Manager.HOUSE_XP.decor
	_ui.panel_start("decor", "%s装饰" % ROOM_NAMES[room], prompt)
	_ui.add_feature_button("开始装饰", _ui.begin_decor, false, "decor", Flat.YELLOW).name = "StartDecor"
	for key in ROOMS[room]:
		var level := int(GameState.furniture.get(key, 0))
		_furniture_line(key, level, _stock_text(key, room) if level else "")
	_ui.add_feature_button("去商店购买家具", open_shop.bind(_ui, room), false, "shop", Flat.MINT)
