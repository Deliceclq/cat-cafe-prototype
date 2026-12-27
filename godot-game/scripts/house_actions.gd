extends RefCounted
## Cattery actions and the breeding panel shared by both rooms.

const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const Economy = preload("res://scripts/cafe_economy.gd")
const Dispatch = preload("res://scripts/dispatch.gd")
const Nursery = preload("res://scripts/breeding_view.gd")
const RESCUE_NAMES := [
	"蓝莓", "云朵", "小麦", "花卷", "可可", "芝麻", "松果", "桃酥",
	"银星", "麦芽", "黑糖", "小雪", "奶茶"
]

var _ui
var _timers: Array[Dictionary] = []
var _nursery := Nursery.new()
var _adoption := preload("res://scripts/adoption_view.gd").new()

func open(key: String, main) -> void:
	_ui = main
	_timers.clear()
	match key:
		"clinic": _clinic()
		"dispatch": _dispatch()
		"market": _market()
		"clean": _clean()
		"house": _house()
		"care": _care()
		"breed": _nursery.open(main, _capacity_hint())
		"adoption": _adoption.open(main)

func refresh_adoption(new_day: bool) -> void:
	_adoption.refresh(new_day)

func _done(key: String, message: String) -> void:
	open(key, _ui)
	_ui.refresh_ui()
	_ui.show_notice(message)

func _countdown(text: String, finish: float) -> void:
	var label: Label = _ui.panel_line(_remaining(text, finish))
	_timers.append({"label": label, "text": text, "finish": finish})

func _remaining(text: String, finish: float) -> String:
	var seconds := maxi(0, ceili(finish - Time.get_unix_time_from_system()))
	return "%s   ·   %02d:%02d" % [text, floori(seconds / 60.0), seconds % 60]

func tick() -> void:
	_nursery.tick()
	for timer in _timers:
		if is_instance_valid(timer.label) and timer.label.is_visible_in_tree():
			timer.label.text = _remaining(timer.text, timer.finish)

func _capacity_hint() -> String:
	for level in range(GameState.house_level + 1, GameState.MAX_TIER + 1):
		if GameState.house_capacity(level) > GameState.house_capacity():
			return "%d 级可养 %d 只" % [level, GameState.house_capacity(level)]
	return "猫位已达上限"

func _cat_name(id: int) -> String:
	return String(GameState.get_cat(id).get("name", "小猫"))

func _clinic() -> void:
	var capacity := GameState.treatment_capacity()
	var occupied := GameState.treatment_slots.size()
	_ui.panel_start("clinic", "治疗室", "治疗床位  %d / %d    ·    每次治疗 2 分钟" % [occupied, capacity])
	for job in GameState.treatment_slots:
		var id := int(job.cat_id)
		_countdown("%s 正在治疗" % _cat_name(id), float(job.finish))
		_ui.add_feature_button("免费加速  ·  %s" % _cat_name(id), _boost.bind(id), false, "health", Flat.MINT)
	var waiting := 0
	for cat in GameState.cats:
		if cat.sick and not cat.get("treatment", false):
			waiting += 1
			var action := "床位已满" if occupied >= capacity else "送治"
			var button: Button = _ui.add_feature_button("%s   ·   %s   健康 %d" % [action, cat.name, cat.health], _treat.bind(int(cat.id)), occupied >= capacity, "", "ffe1d5", Roster.coat_for(cat))
			Roster.tint_button_icon(button, cat)
	if waiting == 0 and occupied == 0:
		_ui.empty_note("目前没有需要送治的猫咪", "health")
	if capacity < 5:
		var cost := 300 + GameState.house_level * 250
		_ui.add_feature_button("增设 1 个床位   ·   %d 金币" % cost, _expand_clinic, false, "clinic", Flat.YELLOW)
	else:
		_ui.panel_line("治疗室已满级")

func _treat(id: int) -> void:
	var started := GameState.start_treatment(id)
	_done("clinic", "%s 已入住治疗室" % _cat_name(id) if started else "暂时无法送治")

func _boost(id: int) -> void:
	if GameState.use_treatment_boost(id):
		GameState.process_treatments()
		_done("clinic", "%s 已恢复健康" % _cat_name(id))

func _expand_clinic() -> void:
	_done("clinic", "床位已增加" if GameState.upgrade_treatment_room() else "金币不足或治疗室已满级")

func _active_route(line: int) -> Array:
	return GameState.dispatches.filter(func(job): return int(job.line) == line)

func _dispatch() -> void:
	_timers.clear()
	_ui.panel_start("dispatch", "派遣任务", "每队 1 至 3 只，出发扣饱腹，完成自动入账。\n派遣不影响营业、繁育和治疗，期间不能出售。")
	for line in Dispatch.ROUTES.size():
		var route: Dictionary = Dispatch.ROUTES[line]
		var jobs := _active_route(line)
		if jobs.is_empty():
			var label := "%s  ·  %d 分钟  ·  饱腹 −%d\n%s" % [route.name, route.minutes, route.cost, Dispatch.reward_text([route])]
			_ui.add_feature_button(label, _choose.bind(line, []), false,
				["leaf", "camera", "star"][line], ["ffedc3", "d5eddf", "dcedf3"][line])
			continue
		var names := PackedStringArray()
		var finish := 0.0
		for job in jobs:
			names.append(_cat_name(int(job.cat_id)))
			finish = maxf(finish, float(job.finish))
		_countdown("%s  ·  %s" % [route.name, "、".join(names)], finish)
		_ui.panel_line("预计  " + Dispatch.reward_text(jobs))
	if not GameState.last_dispatch_reward.is_empty():
		_ui.panel_line("上次带回  " + GameState.last_dispatch_reward)

func _trip_reward(line: int, selected: Array) -> String:
	var jobs := []
	for id in selected:
		var cat := GameState.get_cat(int(id))
		if not cat.is_empty():
			jobs.append(Dispatch.quote(cat, line))
	return Dispatch.reward_text(jobs)

func _trip_slots(selected: Array) -> void:
	var slots := Control.new()
	slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slots.custom_minimum_size.y = 76
	_ui.feature_actions.add_child(slots)
	for slot in Dispatch.LIMIT:
		var cat := GameState.get_cat(int(selected[slot])) if slot < selected.size() else {}
		var card: Panel = _ui.top_hud.plate(slots, Rect2(slot * 195, 0, 181, 76),
			Flat.SOFT if cat.is_empty() else "d5eddf", 30)
		var portrait: Texture2D = Flat.icon("paw") if cat.is_empty() else Roster.portrait_for(cat)
		var icon: TextureRect = _ui.top_hud.image(card, portrait, Rect2(7, 7, 62, 62))
		if cat.is_empty():
			icon.modulate.a = 0.45
		var name: Label = _ui.top_hud.text(card, cat.get("name", "空位"), Rect2(72, 7, 98, 62), 22, Flat.MUTED)
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

func _choose(line: int, selected: Array) -> void:
	var route: Dictionary = Dispatch.ROUTES[line]
	var prompt := "已选 %d / %d  ·  %d 分钟  ·  每只饱腹 −%d\n等级、心情、擅长派遣和%s影响金币" % [
		selected.size(), Dispatch.LIMIT, route.minutes, route.cost, route.tag]
	_ui.panel_start("dispatch", route.name, prompt)
	var preview := _trip_reward(line, selected)
	_ui.add_feature_button("确认派遣\n" + preview if not selected.is_empty() else "确认派遣  ·  请选择猫咪",
		_send.bind(line, selected, preview), selected.is_empty(), "dispatch", Flat.YELLOW)
	_trip_slots(selected)
	for cat in GameState.cats:
		var id := int(cat.id)
		var reason := GameState.dispatch_unavailable_reason(cat, line)
		var chosen := selected.has(id)
		if not chosen and reason.is_empty() and selected.size() >= Dispatch.LIMIT:
			reason = "队伍已满"
		var action := "已选" if chosen else ("选择" if reason.is_empty() else reason)
		var updated := selected.duplicate()
		if chosen:
			updated.erase(id)
		else:
			updated.append(id)
		var primary := GameState.cat_unavailable_reason(cat)
		if cat.at_cafe:
			primary = "营业中"
		if not primary.is_empty():
			action = primary + "  ·  " + action
		var label := "%s  Lv.%d   ·   %s\n饱腹 %d  ·  心情 %d" % [cat.name, Economy.level(cat), action, cat.satiety, cat.mood]
		if reason.is_empty():
			label += "  ·  %d 金币" % Dispatch.quote(cat, line).reward
			var matches := PackedStringArray()
			for tag in ["擅长派遣", route.tag]:
				if Dispatch.tag_rank(cat, tag) > 0:
					matches.append(tag)
			if not matches.is_empty():
				label += "\n" + "、".join(matches) + " 加成"
		var button: Button = _ui.add_feature_button(label, _choose.bind(line, updated), not chosen and not reason.is_empty(),
			"", Flat.MINT if chosen else "f8ebce", Roster.coat_for(cat))
		Roster.tint_button_icon(button, cat)
	_ui.add_feature_button("返回路线列表", _dispatch, false, "back")

func _send(line: int, selected: Array, preview: String) -> void:
	if preview != _trip_reward(line, selected):
		_choose(line, selected)
		_ui.show_notice("猫咪状态变化，已更新预计奖励")
		return
	var sent := GameState.start_dispatch_team(selected, line)
	_done("dispatch", "已派遣 %d 只猫咪" % selected.size() if sent else "请检查猫咪状态或路线")

func market_free() -> bool:
	return GameState.tasks.get("market_day", "") != Time.get_date_string_from_system()

func _market() -> void:
	if GameState.market_cats.is_empty() and market_free():
		_refresh_offers(true, false)
	var free := market_free()
	var count := 0 if free else GameState.market_refreshes
	var full := GameState.free_cat_spaces() == 0
	var space := "剩余空位 %d" % GameState.free_cat_spaces()
	if full:
		space = "已为幼猫预留空位" if not GameState.breeding.is_empty() else "猫舍已满"
	_ui.panel_start("market", "宠物市场", "%s   ·   金币 %d\n开放至 %d 阶   ·   今日付费刷新 %d / 10" % [space, GameState.coins, GameState.house_level, count])
	var label := "免费刷新一次" if free else "刷新市场   ·   %d 金币" % [100 * (count + 1)]
	_ui.add_feature_button("今日刷新次数已用完" if count >= 10 else label, _refresh_offers.bind(free), count >= 10, "arrow", Flat.YELLOW)
	var today := Time.get_date_string_from_system()
	if GameState.tasks.get("stray_day", "") != today:
		var available_breeds := GameState.unlocked_breeds()
		var pick := posmod(today.hash(), available_breeds.size())
		var stray := [RESCUE_NAMES[pick % RESCUE_NAMES.size()], available_breeds[pick]]
		_ui.panel_line("流浪猫救助  ·  领养后记得喂食和陪玩")
		var rescue := _rescue_cat(stray)
		var adopt: Button = _ui.add_feature_button("免费领养   ·   %s   ·   %s\nLv.1  ·  普通 %d阶  ·  吸引力 %s" % [stray[0], stray[1], rescue.tier, Economy.attraction_text(rescue)],
			_rescue.bind(today, rescue), full, "", "caeadb", Roster.coat_for(rescue))
		Roster.tint_button_icon(adopt, rescue)
	_ui.panel_line("精选猫咪   ·   %d 只" % GameState.market_cats.size())
	for index in GameState.market_cats.size():
		var offer := GameState.market_cats[index]
		var preview := GameState.market_preview(offer)
		var text := "%s  ·  %s  ·  %d 金币\nLv.1  ·  %s %d阶  ·  吸引力 %s" % [offer.name, offer.breed,
			offer.price, preview.quality, offer.tier, Economy.attraction_text(preview)]
		var buy: Button = _ui.add_feature_button(text, _purchase.bind(offer), full, "", "f8ebd1", Roster.coat_for(offer))
		Roster.tint_button_icon(buy, offer)

func _refresh_offers(free: bool, reopen := true) -> void:
	if market_free() != free:
		_market()
		return
	if free:
		GameState.tasks.market_day = Time.get_date_string_from_system()
		GameState.market_refreshes = 0
	if not GameState.refresh_market(free):
		_ui.show_notice("金币不足或刷新次数已用完")
		return
	if reopen:
		_done("market", "市场已刷新")

func _purchase(offer: Dictionary) -> void:
	var index := GameState.market_cats.find(offer)
	if GameState.buy_market_cat(index):
		_done("market", "新的猫咪来到了猫舍")
	else:
		_ui.show_notice("金币不足或猫舍容量已满")

func _rescue_cat(stray: Array) -> Dictionary:
	var cat := GameState.make_cat(0, stray[0], stray[1], "普通", 1, "亲人")
	cat.health = 45
	cat.satiety = 25
	cat.mood = 30
	return cat

func _rescue(today: String, cat: Dictionary) -> void:
	if GameState.free_cat_spaces() == 0 or GameState.breed_tier(cat.breed) > GameState.house_level \
			or GameState.tasks.get("stray_day", "") == today or today != Time.get_date_string_from_system():
		_market()
		return
	cat.id = GameState.next_cat_id()
	GameState.cats.append(cat)
	GameState.tasks.stray_day = today
	GameState.save_game()
	_done("market", "%s 到家了，快去照顾它吧" % cat.name)

func _clean() -> void:
	_ui.panel_start("clean", "清洁房间", "当前清洁度   %d / 100" % GameState.room_cleanliness)
	_ui.meter("清洁度低于 20 时，猫咪会持续掉健康。", GameState.room_cleanliness, 100, "clean")
	_ui.panel_line("猫舍 %d 级   ·   %d 只猫   ·   持有 %d 金币" % [GameState.house_level, GameState.cats.size(), GameState.coins])
	var clean := GameState.room_cleanliness >= 100
	_ui.add_feature_button("房间已经很干净了" if clean else "清洁至 100   ·   %d 金币" % GameState.cleaning_cost(), _clean_room, clean, "clean", Flat.MINT)

func _clean_room() -> void:
	if GameState.room_cleanliness < 100:
		_done("clean", "房间已清洁" if GameState.clean_room() else "金币不足")

func _house() -> void:
	var level := GameState.house_level
	var capacity := GameState.house_capacity()
	_ui.panel_start("house", "猫舍管理", "猫舍 %d 级   ·   已养 %d / %d 只\n持有 %d 金币" % [level, GameState.cats.size(), capacity, GameState.coins])
	_ui.panel_line("房间清洁度 %d / 100   ·   治疗床位 %d 个" % [GameState.room_cleanliness, GameState.treatment_capacity()])
	if not GameState.breeding.is_empty():
		_ui.panel_line("已为繁育中的小猫预留 1 个位置")
	if GameState.cats.size() > capacity:
		_ui.panel_line("原有猫咪可继续照顾，腾出空位后可再接新猫。")
	if level >= GameState.MAX_TIER:
		_ui.panel_line("猫舍已满级")
	else:
		var next := level + 1
		var gain := GameState.house_capacity(next) - capacity
		var hint := "猫位 +%d" % gain if gain > 0 else "猫位不变，" + _capacity_hint()
		var names := "、".join(GameState.breeds_at_tier(next))
		var cost := GameState.house_upgrade_cost()
		var details := "升至 %d 级   ·   %s\n%d 阶   ·   %s" % [next, hint, next, names]
		if GameState.MARKET_QUALITY_CAPS[level] > GameState.MARKET_QUALITY_CAPS[level - 1]:
			details += "\n市场新增%s品质" % GameState.quality_name(GameState.MARKET_QUALITY_CAPS[level])
		_ui.panel_line(details)
		_ui.meter("扩建资金   %d / %d" % [mini(cost, GameState.coins), cost], mini(cost, GameState.coins), cost, "coin")
		_ui.add_feature_button("升级猫舍   ·   %d 金币" % cost, _upgrade_house.bind(level), false, "plus", Flat.YELLOW)
	_ui.add_feature_button("查看房间清洁", _clean, false, "clean", "ddf0e4")
	_ui.add_feature_button("前往治疗室", _clinic, false, "clinic", "ffe1d6")

func _upgrade_house(level: int) -> void:
	if level != GameState.house_level or level >= GameState.MAX_TIER:
		return
	var capacity := GameState.house_capacity()
	if not GameState.upgrade_house(level):
		_ui.show_notice("还差 %d 金币可升级" % (GameState.house_upgrade_cost() - GameState.coins))
		return
	var message := "已解锁 %d 阶猫咪" % GameState.house_level
	if GameState.house_capacity() > capacity:
		message += "，新增 1 个猫位"
	_done("house", message)

func _needs_care(cat: Dictionary) -> bool:
	return cat.sick or int(cat.satiety) < 60 or int(cat.mood) < 60 or int(cat.health) < 60

func care_count() -> int:
	return GameState.cats.filter(_needs_care).size()

func _care() -> void:
	_ui.panel_start("care", "今日照护", "需要照护 %d 只   ·   猫粮 %d 份   ·   玩具 %d 次" % [care_count(), GameState.food_stock, GameState.toy_uses])
	_ui.add_feature_button("一键全员喂食", func(): _done("care", Roster.feed_all()), false, "bowl", Flat.YELLOW)
	_ui.panel_line("生病或饱腹、心情、健康低于 60 的猫咪")
	var cats := GameState.cats.filter(_needs_care)
	cats.sort_custom(func(a, b): return int(a.satiety) < int(b.satiety))
	if cats.is_empty():
		_ui.empty_note("今天大家的状态都很好", "mood")
	for cat in cats:
		var text := "%s   ·   饱腹 %d   心情 %d   健康 %d" % [cat.name, cat.satiety, cat.mood, cat.health]
		var button: Button = _ui.add_feature_button(text, _ui.open_cat_profile.bind(int(cat.id)), false, "", "f6eacb", Roster.coat_for(cat))
		Roster.tint_button_icon(button, cat)
	if cats.any(func(cat): return cat.sick):
		_ui.add_feature_button("前往治疗室", _clinic, false, "clinic", "ffe1d6")
