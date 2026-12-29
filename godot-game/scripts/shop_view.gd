extends RefCounted
## The shop only sells items. Room layout and furniture upgrades live in
## the editor and inventory, regardless of which scene opened this sheet.

const Flat = preload("res://scripts/flat_ui.gd")
const Layout = preload("res://scripts/room_editor.gd")
const FILTERS := {"all": "全部", "food": "猫粮", "health": "护理", "toy": "玩具", "boost": "加速", "house": "家具"}
const GOODS := {
	"food": {"name": "普通猫粮", "icon": "food", "stock": "food_stock", "group": "food", "unit": "份",
		"effect": "饱腹 +20，心情 +3，健康 +2"},
	"premium": {"name": "高级猫粮", "icon": "bowl", "stock": "premium_food", "group": "food", "unit": "份",
		"effect": "饱腹 +40，心情 +3，健康 +2\n1 小时内自然饱腹消耗减半"},
	"health": {"name": "营养护理包", "icon": "health", "stock": "health_items", "group": "health", "unit": "份",
		"effect": "使用后健康 +25。健康低于 60 时可使用，不能替代治疗室"},
	"toy": {"name": "普通玩具", "icon": "wand", "stock": "toy_uses", "group": "toy", "unit": "次",
		"effect": "每次陪玩增加 12 点心情，也可用于繁育照护"},
	"breed": {"name": "繁育加速", "icon": "breed", "stock": "breed_boosts", "group": "boost", "unit": "份",
		"effect": "每份减少本窝确认时长的 10%，每窝最多使用 3 份"},
	"clinic": {"name": "治疗加速", "icon": "clinic", "stock": "treatment_boosts", "group": "boost", "unit": "份",
		"effect": "给治疗中的猫咪使用 1 份，立即康复"}
}
const TINT := {"food": "ffedc0", "health": "f7dfd4", "toy": "fce0d8", "boost": "e8e4f6", "house": "deefe6", "cafe": "e2edf4"}
const ACTIVITIES := {
	"cat_tree": "摆好后，猫咪会跳上顶层探头张望",
	"coffee_table": "摆好后，猫咪会跳上桌垫舔爪洗脸",
	"bed": "摆好后，猫咪会窝在软垫上打盹",
	"window": "摆好后，猫咪会跳上窗台看风景"
}

var _ui
var _names: Dictionary
var _effect: Callable
var _category := "all"
var _origin := ""
var _offset := 0
var _selected := ""

func open(main, category: String, names: Dictionary, effect: Callable) -> void:
	_ui = main
	_names = names
	_effect = effect
	_origin = main._page if main._page in ["care", "clinic", "breed", "decor"] else ""
	_catalog(category)

func _products() -> Array:
	var products: Array
	if _category == "all":
		products = ["food", "premium", "health", "toy"] + Layout.ROOMS.house + GameState.BOOST_PRICES.keys()
	elif _category in Layout.ROOMS:
		products = Layout.ROOMS[_category]
	else:
		products = GOODS.keys().filter(func(key): return GOODS[key].group == _category)
	return products.filter(_available)

func _available(key: String) -> bool:
	if key == "breed":
		return GameState.unlocked("breed")
	return GOODS.has(key) or (Layout.FOOTPRINT.has(key) and GameState.unlocked("decor"))

func _price(key: String) -> int:
	match key:
		"food": return GameState.FOOD_PRICE
		"premium": return GameState.PREMIUM_FOOD_PRICE
		"health": return GameState.HEALTH_ITEM_PRICE
		"toy": return GameState.TOY_PRICE
		"breed", "clinic": return GameState.boost_price(key)
	return GameState.FURNITURE_PRICE

func _item(key: String) -> Dictionary:
	if GOODS.has(key):
		var item: Dictionary = GOODS[key].duplicate()
		item.owned = int(GameState.get(item.stock))
		item.art = Flat.icon(item.icon)
		return item
	var size: Vector2i = Layout.FOOTPRINT[key]
	var level := maxi(1, int(GameState.furniture[key]))
	var tip := "已有同款，增购不叠加" if int(GameState.furniture_counts[key]) > 0 else "拥有即生效，同款不叠加"
	var effect := "%d × %d 格   ·   %d 级   ·   %s\n%s" % [size.x, size.y, level, tip, _effect.call(key, level)]
	return {"name": _names[key], "owned": int(GameState.furniture_counts[key]), "unit": "件",
		"group": "cafe" if key in Layout.ROOMS.cafe else "house", "effect": effect,
		"art": load("res://assets/ui/room_furniture/%s.png" % key)}

func _row(key: String, height: int) -> Control:
	var row := Control.new()
	row.name = key
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(578, height)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ui.feature_actions.add_child(row)
	return row

func _catalog(category: String, offset := 0) -> void:
	var decor := GameState.unlocked("decor")
	if not decor and category in Layout.ROOMS:
		category = "all"
	_category = category
	_selected = ""
	var cafe := category == "cafe"
	var subtitle := "持有 %d 金币" % GameState.coins
	_ui.panel_start("shop", "商店", subtitle)
	var hud = _ui.top_hud
	var tabs := Control.new()
	tabs.name = "ShopRooms"
	hud.place(_ui.feature_tabs, tabs, Rect2(0, 0, 578, 78))
	hud.plate(tabs, Rect2(0, 0, 578, 78), Flat.SOFT, 39)
	if not decor:
		hud.image(tabs, Flat.icon("to_house"), Rect2(25, 10, 58, 58))
		hud.text(tabs, "猫舍用品", Rect2(86, 0, 130, 78), 26)
		hud.text(tabs, "店长 %d 级可购买家具" % GameState.Manager.required("decor"), Rect2(244, 0, 310, 78), 22, Flat.MUTED)
	for i in (2 if decor else 0):
		var target := "all" if i == 0 else "cafe"
		var tab: Button = hud.button(tabs, "Shop_" + target, Rect2(i * 289, 0, 289, 78), _catalog.bind(target))
		tab.mouse_filter = Control.MOUSE_FILTER_PASS
		if cafe == (i == 1):
			hud.plate(tab, Rect2(4, 4, 281, 70), Flat.MINT, 35)
		hud.image(tab, Flat.icon("to_cafe" if i else "to_house"), Rect2(49, 10, 58, 58))
		hud.text(tab, "猫咖用品" if i else "猫舍用品", Rect2(112, 0, 119, 78), 26)
	if not cafe:
		# Keep the category row inside the sheet when all six filters are shown.
		# A horizontal scroller prevents the last tab from spilling past the
		# rounded panel on narrow phone screens.
		var filter_scroll := ScrollContainer.new()
		filter_scroll.name = "ShopFiltersScroll"
		# Hide the scrollbar itself so the 63 px tab row keeps its full height.
		# Dragging/touch scrolling remains available for the overflow tabs.
		filter_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		filter_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		filter_scroll.clip_contents = true
		hud.place(_ui.feature_tabs, filter_scroll, Rect2(0, 92, 578, 63))
		filter_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
		var visible_count := 0
		for key in FILTERS:
			if decor or key != "house":
				visible_count += 1
		var step := 117 if decor else 146
		var inset := 16
		var filters := Control.new()
		filters.name = "ShopFilters"
		filters.custom_minimum_size = Vector2(inset * 2 + visible_count * step, 63)
		filters.mouse_filter = Control.MOUSE_FILTER_IGNORE
		filter_scroll.add_child(filters)
		var i := 0
		for key in FILTERS:
			if not decor and key == "house":
				continue
			var tab: Button = hud.button(filters, "Filter_" + key, Rect2(inset + i * step, 0, step - 7, 63), _catalog.bind(key))
			tab.mouse_filter = Control.MOUSE_FILTER_STOP
			Flat.skin(tab, Flat.YELLOW if key == category else Flat.SOFT, 23, 31)
			tab.text = FILTERS[key]
			i += 1
	else:
		hud.text(_ui.feature_tabs, "猫咖家具   ·   在家具布局中摆放，同款效果不叠加", Rect2(0, 92, 578, 63), 22, Flat.MUTED)
	var grid := GridContainer.new()
	grid.name = "ShopGrid"
	grid.columns = 3
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 13)
	grid.add_theme_constant_override("v_separation", 16)
	# Keep partial rows aligned to the first column.
	grid.custom_minimum_size.x = 578
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ui.feature_actions.add_child(grid)
	for key in _products():
		_card(grid, key)
	if category == "toy" and GameState.unlocked("task"):
		_ui.panel_line("高级玩具可通过任务或猫咪展会获得")
	if not _origin.is_empty():
		_ui.add_feature_button("返回" + _ui.top_hud.LABELS[_origin], _ui.open_action.bind(_origin), false, "back").name = "ShopReturn"
	_ui._fit_sheet()
	if offset:
		# The previous detail sheet had a shorter scroll range. Restore the
		# position once this grid has been measured, only if it is still open.
		await grid.get_tree().process_frame
		if is_instance_valid(grid) and grid.is_visible_in_tree():
			_ui._scroll.scroll_vertical = offset

func _card(grid: GridContainer, key: String) -> void:
	var item := _item(key)
	var hud = _ui.top_hud
	var card := Control.new()
	card.name = "Item_" + key
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(184, 302)
	grid.add_child(card)
	hud.plate(card, Rect2(0, 0, 184, 302), "f6efdf", 29)
	hud.plate(card, Rect2(36, 12, 112, 112), TINT[item.group], 56)
	hud.image(card, item.art, Rect2(32, 8, 120, 120)).name = "Art"
	hud.text(card, item.name, Rect2(2, 124, 180, 37), 25)
	hud.text(card, "已有 %d %s" % [item.owned, item.unit], Rect2(3, 161, 178, 30), 19, Flat.MUTED).name = "Stock"
	var price_value := _price(key)
	var price := str(price_value)
	var width := Flat.font().get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var left := floorf((184 - width - 39) / 2)
	hud.image(card, Flat.icon("coin"), Rect2(left, 193, 36, 36))
	hud.text(card, price, Rect2(left + 36, 190, width + 8, 40), 24,
		Flat.price_color(price_value, GameState.coins)).name = "Price"
	var buy: Button = hud.button(card, "Buy_" + key, Rect2(10, 231, 164, 62), _preview.bind(key))
	Flat.skin(buy, Flat.YELLOW, 24, 31)
	buy.text = "购买"
	# Tapping the illustration also previews the order. Neither gesture spends coins.
	var inspect: Button = hud.button(card, "Inspect", Rect2(0, 0, 184, 230), _preview.bind(key))
	for button: Button in [inspect, buy]:
		button.mouse_filter = Control.MOUSE_FILTER_PASS

func _preview(key: String) -> void:
	if not _available(key):
		return
	_offset = _ui._scroll.scroll_vertical
	_selected = key
	_detail(key, 1)

func _detail(key: String, count: int) -> void:
	var item := _item(key)
	var unit_price := _price(key)
	var total := count * unit_price
	var description := "持有 %d 金币   ·   已有 %d %s" % [GameState.coins, item.owned, item.unit]
	_ui.panel_start("shop", "购买" + item.name, description)
	var hud = _ui.top_hud
	var preview := _row("Preview", 326)
	hud.plate(preview, Rect2(0, 0, 578, 326), TINT[item.group], 32)
	hud.image(preview, item.art, Rect2(163, 12, 252, 245))
	var unit_price_label: Label = hud.text(preview, "单价 %d 金币 / %s" % [unit_price, item.unit],
		Rect2(8, 258, 562, 50), 25, Flat.price_color(unit_price, GameState.coins))
	unit_price_label.name = "UnitPrice"
	var activity: String = ACTIVITIES.get(key, "")
	var effect: Label = _ui.panel_line(item.effect)
	effect.custom_minimum_size.y = 204 if activity.is_empty() else 135
	if not activity.is_empty():
		var hint: Label = _ui.panel_line(activity)
		hint.add_theme_color_override("font_color", Color("286958"))
	var quantity := _row("Quantity", 82)
	var prefix := "Item" if GOODS.has(key) else "Furniture"
	for i in 2:
		var next := count + (1 if i else -1)
		var step: Button = hud.button(quantity, prefix + ("Plus" if i else "Minus"), Rect2(i * 432, 0, 146, 82),
			_detail.bind(key, next))
		Flat.skin(step, Flat.MINT, 34, 36)
		step.text = "+" if i else "−"
		step.disabled = next < 1 or next > GameState.coins / unit_price
	hud.text(quantity, "%d %s" % [count, item.unit], Rect2(146, 0, 286, 82), 30).name = "Count"
	var label := "确认购买   ·   %d 金币" % total
	if total > GameState.coins:
		label += "（金币不足）"
	var confirm: Button = _ui.add_feature_button(label, _confirm.bind(key, count, unit_price), total > GameState.coins, "coin", Flat.YELLOW)
	Flat.price_button(confirm, total, GameState.coins)
	confirm.name = "Confirm" + prefix
	_ui.add_feature_button("返回商店", back, false, "back").name = "BackToShop"
	_ui._fit_sheet()

func back() -> void:
	_catalog(_category, _offset)

func _confirm(key: String, count: int, unit_price: int) -> void:
	if _selected != key or not _available(key) or _ui._page != "shop" or not _ui.feature_panel.visible:
		return
	if _price(key) != unit_price:
		_detail(key, 1)
		_ui.show_notice("单价有变化，请重新确认")
		return
	_selected = ""
	var bought := false
	match key:
		"food", "premium": bought = GameState.buy_food(count, key == "premium")
		"toy": bought = GameState.buy_toys(count)
		"health": bought = GameState.buy_health_items(count)
		"breed", "clinic": bought = GameState.buy_boost(key, count)
		_:
			bought = GameState.buy_furniture(key, count)
			if bought:
				_ui.cafe_service.refresh_configuration()
	if bought and not _origin.is_empty():
		_ui.open_action(_origin)
	else:
		back()
	if bought:
		var item := _item(key)
		_ui.show_notice("已购入%s ×%d，剩余 %d 金币" % [item.name, count, GameState.coins])
	else:
		_ui.show_notice("金币不足")
	_ui.refresh_ui()
