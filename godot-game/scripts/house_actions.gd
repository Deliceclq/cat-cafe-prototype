extends RefCounted
## Cattery actions and the breeding panel shared by both rooms.

const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const Economy = preload("res://scripts/cafe_economy.gd")
const Dispatch = preload("res://scripts/dispatch.gd")
const Progression = preload("res://scripts/progression.gd")
const Guide = preload("res://scripts/first_steps.gd")
const TRIP_ICONS := ["leaf", "camera", "star"]
const TRIP_COLORS := ["ffedc3", "d5eddf", "dcedf3"]
const Nursery = preload("res://scripts/breeding_view.gd")
const RESCUE_NAMES := [
	"蓝莓", "云朵", "小麦", "花卷", "可可", "芝麻", "松果", "桃酥",
	"银星", "麦芽", "黑糖", "小雪", "奶茶"
]
const Competition = preload("res://scripts/competition.gd")
const CompetitionBracket = preload("res://scripts/competition_bracket.gd")

var _ui
var _timers: Array[Dictionary] = []
var _nursery := Nursery.new()
var _adoption := preload("res://scripts/adoption_view.gd").new()
var _shown_cleanliness := -1
var _shown_wish := {}
var _competition_playing := false
var _competition_timer_pending := false

func open(key: String, main, context: Dictionary = {}) -> void:
	if not GameState.unlocked(key):
		return
	_ui = main
	if key != "competition":
		_competition_playing = false
		_competition_timer_pending = false
	_timers.clear()
	match key:
		"clinic": _clinic()
		"dispatch": _dispatch()
		"market": _market()
		"clean": _clean()
		"house": _house()
		"care": _care()
		"breed": _nursery.open(main, _capacity_hint(), context.get("ids", []), context.get("focus", {}))
		"adoption": _adoption.open(main, context.get("order", ""))
		"competition": _competition()

func _competition() -> void:
	# The competition panel can be opened from a stale shortcut while another
	# modal is closing. Keep the page rebuild bounded and avoid holding a stale
	# reference to the scene HUD.
	if not is_instance_valid(_ui):
		return
	GameState.competition_reset_day()
	# Saves created during the first competition prototype may contain a
	# partial `competition` dictionary. Treat it as an empty run instead of
	# trying to cast malformed bracket/match values while building the panel.
	if not _competition_data_valid(GameState.competition):
		GameState.competition = {}
		GameState.save_game()
	_ui.panel_start("competition", "猫咪大赛", "每日 3 次 · 8 猫淘汰赛 · 参赛不影响猫咖、繁育和派遣")
	if not GameState.competition.is_empty():
		var current: Dictionary = GameState.competition
		var status := "已完成" if current.get("finished", false) else "正在进行：%s" % Competition.round_name(int(current.get("round", 0)))
		_ui.panel_line("%s  ·  %s  ·  已击败 %d 只" % [String(current.get("cat_name", "我的猫")), status, int(current.get("beaten", 0))])
		_competition_tree(current)
		if current.get("finished", false):
			var outcome := "赢下决赛" if current.get("eliminated", "") == "冠军" else "淘汰于" + String(current.get("eliminated", ""))
			_ui.panel_line(outcome + " · 奖励已领取")
			_ui.add_feature_button("选择另一只猫", _competition_replace, false, "back", Flat.MINT)
		elif not _competition_playing:
			_queue_competition_round()
		return
	_ui.panel_line("今日剩余 %d 次 · 选择一只猫参赛" % GameState.competition_available())
	# A malformed/old save should never create an unbounded panel and make the
	# local game appear frozen. Only owned cats can enter, and the roster is
	# capped to the first 24 rows with a clear hint for the rest.
	var visible_cats := mini(GameState.cats.size(), 24)
	for index in visible_cats:
		var cat: Dictionary = GameState.cats[index]
		if cat.is_empty():
			continue
		var reason := "生病或治疗中" if cat.sick or cat.get("treatment", false) else ""
		var label := "%s · %s · 吸引力 %s" % [cat.name, cat.breed, Economy.attraction_text(cat)]
		if not reason.is_empty(): label += "\n不可参赛：" + reason
		_ui.add_feature_button(label, _competition_start.bind(int(cat.id)), not reason.is_empty(), "star", Flat.MINT, Roster.coat_for(cat))
	if GameState.cats.size() > visible_cats:
		_ui.panel_line("还有 %d 只猫咪，请先从「我的猫咪」选择参赛猫" % (GameState.cats.size() - visible_cats))

func _competition_start(id: int) -> void:
	if GameState.start_competition(id):
		_competition_playing = true
		_competition()
		_queue_competition_round()
	else: _ui.show_notice("今天的参赛次数已用完，或这只猫暂时不能参赛")

func _competition_round() -> void:
	_competition_timer_pending = false
	var result := GameState.play_competition_round()
	if result.is_empty():
		_competition_playing = false
		return
	_competition()
	_ui.show_notice("%s：%s" % [result.round_name, "晋级" if result.won else "淘汰"])
	if bool(result.get("finished", false)):
		_competition_playing = false
	else:
		_queue_competition_round()

func _queue_competition_round() -> void:
	if _competition_timer_pending or not _competition_playing or not is_instance_valid(_ui) or _ui._page != "competition":
		return
	_competition_timer_pending = true
	_ui.get_tree().create_timer(1.35).timeout.connect(_competition_round)

func _competition_line(parent: Control, from: Vector2, to: Vector2) -> void:
	var line := ColorRect.new()
	line.color = Color("d5b47a")
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var delta := to - from
	line.size = Vector2(delta.length(), 4)
	line.position = (from + to) * 0.5
	line.pivot_offset = Vector2(line.size.x * 0.5, 2)
	line.rotation = delta.angle()
	parent.add_child(line)

func _competition_card(parent: Control, rect: Rect2, name: String, portrait: Texture2D, state: String, active := false) -> void:
	var card: Panel = _ui.top_hud.plate(parent, rect, "d7f1e7" if active else "fff7e7", 18)
	if portrait:
		_ui.top_hud.image(card, portrait, Rect2(5, 5, 47, 47))
	var title: Label = _ui.top_hud.text(card, name, Rect2(55, 5, rect.size.x - 61, 25), 16, Flat.INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var note: Label = _ui.top_hud.text(card, state, Rect2(55, 30, rect.size.x - 61, 20), 14, "4f806c" if active else Flat.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

func _competition_tree(data: Dictionary) -> void:
	var tree := CompetitionBracket.new()
	tree.name = "CompetitionBracket"
	var entrants: Array[String] = [String(data.get("cat_name", "我的猫"))]
	var portraits: Array[Texture2D] = []
	var player := GameState.get_cat(int(data.get("cat_id", -1)))
	if not player.is_empty():
		portraits.append(Roster.portrait_for(player, true))
	var others := GameState.cats.filter(func(cat): return int(cat.id) != int(data.get("cat_id", -1)))
	others.shuffle()
	for i in range(1, 8):
		if i - 1 < others.size():
			entrants.append(String(others[i - 1].name))
			portraits.append(Roster.portrait_for(others[i - 1], true))
		else:
			entrants.append("挑战者 %d" % (i + 1))
			portraits.append(null)
	var view_data := data.duplicate(true)
	view_data["entrants"] = entrants
	view_data["portraits"] = portraits
	tree.setup(view_data)
	_ui.feature_actions.add_child(tree)

func _competition_replace() -> void:
	GameState.competition = {}
	GameState.save_game()
	_competition()

func _competition_data_valid(data: Dictionary) -> bool:
	if data.is_empty():
		return true
	if not data.has("cat_id") or not data.has("bracket") or not data.has("matches"):
		return false
	var bracket: Variant = data.get("bracket")
	var matches: Variant = data.get("matches")
	if not bracket is Array or bracket.size() < 3 or not matches is Array:
		return false
	for entry in bracket:
		if not entry is Dictionary:
			return false
	for entry in matches:
		if not entry is Dictionary:
			return false
	return true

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
	if seconds >= 3600:
		return "%s   ·   %d:%02d:%02d" % [text, seconds / 3600, seconds % 3600 / 60, seconds % 60]
	return "%s   ·   %02d:%02d" % [text, floori(seconds / 60.0), seconds % 60]

func tick() -> void:
	_nursery.tick()
	_adoption.tick()
	if is_instance_valid(_ui) and _ui._page in ["clean", "house"] and _shown_cleanliness != GameState.room_cleanliness:
		open(_ui._page, _ui)
	if is_instance_valid(_ui) and _ui._page == "care" and _shown_wish != GameState.care_wish():
		open("care", _ui)
	for timer in _timers:
		if is_instance_valid(timer.label) and timer.label.is_visible_in_tree():
			timer.label.text = _remaining(timer.text, timer.finish)

func _capacity_hint() -> String:
	for level in range(GameState.house_level + 1, Progression.RELEASE_LEVEL + 1):
		if GameState.house_capacity(level) > GameState.house_capacity():
			return "%d 级可养 %d 只" % [level, GameState.house_capacity(level)]
	return "本期猫位已全部解锁"

func _cat_name(id: int) -> String:
	return String(GameState.get_cat(id).get("name", "小猫"))

func _inspection(key: String, label: String) -> void:
	if key in GameState.manager.house_steps or GameState.manager.legacy and not GameState.guide_active():
		return
	var caption := "%s   ·   首次 +%d 经验" % [label, GameState.Manager.HOUSE_XP[key]]
	_ui.add_feature_button(caption, _inspect.bind(key), false, "check", Flat.MINT).name = "Inspect_" + key

func _inspect(key: String) -> void:
	if _ui._page != key or key in GameState.manager.house_steps:
		return
	var guided := not Guide.house_step("house").is_empty()
	GameState.manager_record(key)
	GameState.save_game()
	var step := Guide.next("house")
	# Inspection never spends food or coins. Navigate only to another free
	# preview, and leave a sick cat's treatment options on screen.
	if guided and step.get("action", "") in ["house", "clinic", "decor", "breed", "shift", "dispatch"]:
		_ui._guide_from_page(step)
	else:
		_ui.open_action(key)
	_ui.show_notice("检查完成  ·  +%d 经验  ·  店长 Lv.%d" % [GameState.Manager.HOUSE_XP[key], GameState.manager_level()])

func _clinic() -> void:
	var capacity := GameState.treatment_capacity()
	var occupied := GameState.treatment_slots.size()
	_ui.panel_start("clinic", "治疗室", "治疗床位  %d / %d    ·    每次治疗 2 分钟" % [occupied, capacity])
	for job in GameState.treatment_slots:
		var id := int(job.cat_id)
		_countdown("%s 正在治疗" % _cat_name(id), float(job.finish))
		var label := "立即康复  ·  消耗 1 份加速  ·  持有 %d" % GameState.treatment_boosts if GameState.treatment_boosts else "去商店补充治疗加速"
		_ui.add_feature_button(label, _boost.bind(id), false, "health", Flat.MINT)
	var waiting := 0
	for cat in GameState.cats:
		if cat.sick and not cat.get("treatment", false):
			waiting += 1
			var action := "床位已满" if occupied >= capacity else "送治"
			var button: Button = _ui.add_feature_button("%s   ·   %s   健康 %d" % [action, cat.name, cat.health], _treat.bind(int(cat.id)), occupied >= capacity, "", "ffe1d5", Roster.coat_for(cat))
			Roster.tint_button_icon(button, cat)
	if waiting == 0 and occupied == 0:
		_ui.empty_note("目前没有需要送治的猫咪", "health")
	_inspection("clinic", "确认空床 %d 个" % (capacity - occupied))
	if capacity < 5:
		var cost := 300 + GameState.house_level * 250
		var expand: Button = _ui.add_feature_button("增设 1 个床位   ·   %d 金币" % cost, _expand_clinic,
			GameState.coins < cost, "clinic", Flat.YELLOW)
		Flat.price_button(expand, cost, GameState.coins)
	else:
		_ui.panel_line("治疗室已满级")

func _treat(id: int) -> void:
	var started := GameState.start_treatment(id)
	_done("clinic", "%s 已入住治疗室" % _cat_name(id) if started else "暂时无法送治")

func _boost(id: int) -> void:
	if GameState.treatment_boosts <= 0:
		_ui.common_actions.open_shop(_ui, "boost")
		return
	if GameState.use_treatment_boost(id):
		GameState.process_treatments()
		_done("clinic", "%s 已恢复健康" % _cat_name(id))

func _expand_clinic() -> void:
	_done("clinic", "床位已增加" if GameState.upgrade_treatment_room() else "金币不足或治疗室已满级")

func _active_route(line: int) -> Array:
	return GameState.dispatches.filter(func(job): return int(job.line) == line)

func _trip_bonus() -> String:
	var percent := Progression.manager_bonus(GameState.manager_level())
	var manager := "店长加成 +%d%%" % percent if percent > 0 else "店长 10 级后加成"
	return "猫舍 %d 级定价  ·  %s" % [GameState.house_level, manager]

func _dispatch() -> void:
	_timers.clear()
	_ui.panel_start("dispatch", "派遣任务", _trip_bonus() + "\n每队 1 至 3 只   ·   5 分钟至 8 小时可选\n派遣不影响营业、繁育和治疗，期间不能出售。")
	if GameState.guide_active():
		if Guide.first_dispatch():
			_ui.panel_line("推荐先选「街区散步」，5 分钟就能带回猫粮。")
		else:
			_ui.add_guide_link(["done", "breed", "shift"])
	for line in Dispatch.ROUTES.size():
		var route: Dictionary = Dispatch.ROUTES[line]
		var jobs := _active_route(line)
		if jobs.is_empty():
			var base := GameState.dispatch_quote({}, line)
			var label := "%s   ·   选择时长与猫咪\n每只 5 分钟   %s" % [route.name, Dispatch.reward_text([base])]
			_ui.add_feature_button(label, _choose.bind(line, []), false,
				TRIP_ICONS[line], TRIP_COLORS[line])
			continue
		var names := PackedStringArray()
		var finish := 0.0
		for job in jobs:
			names.append(_cat_name(int(job.cat_id)))
			finish = maxf(finish, float(job.finish))
		var row := _trip_card(line, "、".join(names), "预计   " + Dispatch.reward_text(jobs))
		var clock: Label = _ui.top_hud.text(row, _remaining("还剩", finish), Rect2(322, 12, 238, 40), 22, "945132")
		_timers.append({"label": clock, "text": "还剩", "finish": finish})
	if not GameState.dispatch_history.is_empty():
		_ui.add_feature_button("查看各队上次带回的奖励   ·   已入账", _history, false, "bag", Flat.MINT).name = "TripHistory"

func _trip_card(line: int, names: String, rewards: String) -> Control:
	var row := Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(578, 144)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ui.feature_actions.add_child(row)
	var hud = _ui.top_hud
	hud.plate(row, Rect2(Vector2.ZERO, row.custom_minimum_size), TRIP_COLORS[line], 30)
	hud.plate(row, Rect2(14, 25, 94, 94), Flat.PAPER, 47)
	hud.image(row, Flat.icon(TRIP_ICONS[line]), Rect2(23, 34, 76, 76))
	hud.text(row, Dispatch.ROUTES[line].name, Rect2(125, 12, 188, 40), 26).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var cats: Label = hud.text(row, names, Rect2(125, 53, 432, 37), 22, Flat.MUTED)
	cats.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	cats.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hud.text(row, rewards, Rect2(125, 91, 432, 42), 22, "266552").horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return row

func show_history(main) -> void:
	_ui = main
	_history()

func _history() -> void:
	_timers.clear()
	_ui.panel_start("dispatch", "派遣收获", "每条路线保留最近一次结果，奖励已自动入账。")
	for line in Dispatch.ROUTES.size():
		var result: Dictionary = GameState.dispatch_history.get(str(line), {})
		if result.is_empty():
			continue
		var row := _trip_card(line, result.names, Dispatch.reward_text([result]))
		if int(result.minutes) > 0:
			_ui.top_hud.text(row, Dispatch.duration_label(int(result.minutes)), Rect2(237, 12, 89, 40), 19, Flat.MUTED)
		if not result.extra.is_empty():
			_ui.top_hud.plate(row, Rect2(336, 10, 226, 46), Flat.PAPER, 23)
			_ui.top_hud.text(row, "额外  " + result.extra, Rect2(336, 10, 226, 46), 21, "a4492d")
	_ui.add_feature_button("返回路线列表", _dispatch, false, "back", Flat.MINT)

func _trip_quotes(line: int, selected: Array, minutes: int) -> Array:
	var jobs := []
	for id in selected:
		var cat := GameState.get_cat(int(id))
		if not cat.is_empty():
			jobs.append(GameState.dispatch_quote(cat, line, minutes))
	return jobs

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

func _duration_picker(line: int, selected: Array, current: int) -> void:
	var row := Control.new()
	row.name = "TripDurations"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(578, 91)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ui.feature_actions.add_child(row)
	var x := 0
	for minutes in Dispatch.DURATIONS:
		var active: bool = minutes == current
		var action: Button = _ui.top_hud.button(row, "Minutes%d" % minutes, Rect2(x, 0, 110, 91),
			_set_duration.bind(line, selected, minutes))
		_ui.top_hud.plate(action, Rect2(0, 0, 110, 91), Flat.MINT if active else Flat.SOFT, 26)
		_ui.top_hud.text(action, Dispatch.duration_label(minutes), Rect2(0, 8, 110, 38), 23)
		var jobs := _trip_quotes(line, selected, minutes)
		var pay := int(GameState.dispatch_quote({}, line, minutes).reward) if jobs.is_empty() else Dispatch.crew_coins(jobs)
		var eligible := selected.all(func(id): return GameState.dispatch_unavailable_reason(
			GameState.get_cat(int(id)), line, minutes).is_empty())
		var caption := str(pay) + (" 金" if pay >= 100000 else " 金币") if eligible else "饱腹不足"
		_ui.top_hud.text(action, caption, Rect2(0, 45, 110, 34), 18,
			"205844" if active else Flat.MUTED)
		x += 117

func _set_duration(line: int, selected: Array, minutes: int) -> void:
	var valid := selected.filter(func(id): return GameState.dispatch_unavailable_reason(
		GameState.get_cat(int(id)), line, minutes).is_empty())
	_choose(line, valid, minutes)
	if valid.size() != selected.size():
		_ui.show_notice("已移除饱腹不足或无法出发的猫咪")

func _choose(line: int, selected: Array, minutes := Dispatch.DEFAULT_MINUTES) -> void:
	var route: Dictionary = Dispatch.ROUTES[line]
	var team := selected.map(func(id): return GameState.get_cat(int(id)))
	var bonus := Dispatch.extra_label(line)
	if not team.is_empty():
		bonus += " ×%d" % Dispatch.extra_amount(team, minutes)
	var prompt := "已选 %d / %d  ·  %s  ·  每只饱腹 −%d\n整队 %d%% 概率带回%s" % [
		selected.size(), Dispatch.LIMIT, Dispatch.duration_label(minutes), Dispatch.satiety_cost(line, minutes),
		GameState.dispatch_extra_chance(minutes), bonus]
	_ui.panel_start("dispatch", route.name, _trip_bonus() + "\n" + prompt)
	var preview := Dispatch.reward_text(_trip_quotes(line, selected, minutes))
	var base := GameState.dispatch_quote({}, line, minutes)
	_ui.add_feature_button("确认派遣\n" + preview if not selected.is_empty() else "请选择猫咪\n每只基础   " + Dispatch.reward_text([base]),
		_send.bind(line, selected, preview, minutes), selected.is_empty(), "dispatch", Flat.YELLOW)
	_trip_slots(selected)
	_duration_picker(line, selected, minutes)
	var ranked_cats: Array = []
	for cat in GameState.cats:
		var quote := GameState.dispatch_quote(cat, line, minutes)
		var reason := GameState.dispatch_unavailable_reason(cat, line, minutes)
		var selected_cat := selected.has(int(cat.id))
		# Keep selected cats at the top, then show available cats by the exact
		# reward the player will receive. Unavailable cats remain at the bottom
		# with their reason visible.
		var score := int(quote.reward) * 100 + Economy.level(cat)
		ranked_cats.append({"cat": cat, "reason": reason, "selected": selected_cat,
			"available": reason.is_empty(), "score": score})
	ranked_cats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a.selected) != bool(b.selected):
			return bool(a.selected)
		if bool(a.available) != bool(b.available):
			return bool(a.available)
		if int(a.score) != int(b.score):
			return int(a.score) > int(b.score)
		return int(a.cat.id) < int(b.cat.id))
	for entry in ranked_cats:
		var cat: Dictionary = entry.cat
		var id := int(cat.id)
		var reason: String = entry.reason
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
			label += "  ·  %d 金币" % GameState.dispatch_quote(cat, line, minutes).reward
			var matches := PackedStringArray()
			for tag in ["擅长派遣", route.tag]:
				if Dispatch.tag_rank(cat, tag) > 0:
					matches.append(tag)
			if int(cat.bond) >= 20:
				matches.append("亲密")
			if not matches.is_empty():
				label += "\n" + "、".join(matches) + " 加成"
		var button: Button = _ui.add_feature_button(label, _choose.bind(line, updated, minutes), not chosen and not reason.is_empty(),
			"", Flat.MINT if chosen else "f8ebce", Roster.coat_for(cat))
		Roster.tint_button_icon(button, cat)
	_ui.panel_line("猫舍等级提高基础金币，出发后锁定。品阶、等级、心情、亲密、擅长派遣和%s影响金币。" % route.tag)
	_ui.panel_line("店长金币加成最高 +50%。派遣至少 2 小时，店长等级还会提升额外道具概率。")
	_ui.panel_line("队中最高等级达 4、7、10 级时，额外道具可带回 2、3、4 份。需分别派遣至少 2、4、8 小时。")
	_ui.add_feature_button("返回路线列表", _dispatch, false, "back")

func _send(line: int, selected: Array, preview: String, minutes: int) -> void:
	if preview != Dispatch.reward_text(_trip_quotes(line, selected, minutes)):
		_set_duration(line, selected, minutes)
		_ui.show_notice("猫咪状态变化，已更新预计奖励")
		return
	var sent := GameState.start_dispatch_team(selected, line, minutes)
	_done("dispatch", "已派遣 %d 只猫咪" % selected.size() if sent else "请检查猫咪状态或路线")

func market_free() -> bool:
	return GameState.market_free()

func _stray_for(today: String) -> Dictionary:
	if GameState.tasks.get("stray_day", "") == today:
		return {}
	var breeds := GameState.unlocked_breeds()
	var pick := posmod(today.hash(), breeds.size())
	return _rescue_cat([RESCUE_NAMES[pick % RESCUE_NAMES.size()], breeds[pick]])

func prepare_market_art() -> void:
	if not OS.has_feature("web") or not GameState.unlocked("market"):
		return
	for offer in GameState.upcoming_market():
		Roster.Portrait.prepare(int(Roster.coat_for(offer)))
	var stray := _stray_for(Time.get_date_string_from_system())
	if not stray.is_empty():
		Roster.Portrait.prepare(int(Roster.coat_for(stray)))

func _market(rescue := false) -> void:
	GameState.ensure_market()
	var free := market_free()
	var count := 0 if free else GameState.market_refreshes
	var space := "空位 %d" % GameState.free_cat_spaces()
	if GameState.free_cat_spaces() == 0:
		space = "幼猫已预留" if GameState.cats.size() < GameState.house_capacity() else "猫舍已满"
	_ui.panel_start("market", "宠物市场", "%s   ·   开放至 %d 阶   ·   金币 %d" % [space, GameState.house_level, GameState.coins])
	var hud = _ui.top_hud
	var tabs: Control = _ui.feature_tabs
	var today := Time.get_date_string_from_system()
	var stray := _stray_for(today)
	var can_rescue := not stray.is_empty()
	hud.plate(tabs, Rect2(0, 0, 578, 70), Flat.SOFT, 35)
	for i in 2:
		var tab: Button = hud.button(tabs, "Featured" if i == 0 else "Rescue", Rect2(i * 289, 0, 289, 70), _market.bind(i == 1))
		if rescue == (i == 1):
			hud.plate(tab, Rect2(4, 4, 281, 62), Flat.MINT, 31)
		hud.image(tab, Flat.icon("star" if i == 0 else "heart_note"), Rect2(37, 10, 50, 50))
		hud.text(tab, "精选猫咪 %d" % GameState.market_cats.size() if i == 0 else "流浪猫救助", Rect2(86, 0, 168, 70), 25)
		if i == 1 and can_rescue and not rescue:
			hud.plate(tab, Rect2(249, 12, 14, 14), Flat.CORAL, 7)
	if rescue:
		hud.text(tabs, "每日可免费领养 1 只", Rect2(0, 84, 578, 66), 23, Flat.MUTED)
		if can_rescue:
			_market_card(_ui.feature_actions, "Stray", stray, _offer_detail.bind(stray, today), 0, "")
			_ui.panel_line("小猫刚获救，接回后记得喂食和陪玩。")
		else:
			_ui.empty_note("今天的小猫已经到家了，明天再来看看吧", "heart_note")
	else:
		var next := "再付费刷新 %d 次，必出双高星猫" % (5 - count % 5)
		hud.text(tabs, "今日付费刷新  %d / 10" % count, Rect2(0, 77, 325, 39), 22).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		hud.text(tabs, next if count < 10 else "明天可再次刷新", Rect2(0, 115, 340, 37), 20, Flat.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var refresh: Button = hud.button(tabs, "Refresh", Rect2(345, 86, 233, 64), _refresh_offers.bind(free, count))
		Flat.skin(refresh, Flat.YELLOW, 22, 32)
		refresh.disabled = count >= 10
		refresh.text = "刷新次数已用完" if refresh.disabled else ("免费刷新一次" if free else "刷新  ·  %d 金币" % [100 * (count + 1)])
		if not free and not refresh.disabled:
			Flat.price_button(refresh, 100 * (count + 1), GameState.coins)
		var grid := GridContainer.new()
		grid.name = "MarketGrid"
		grid.columns = 3
		grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_theme_constant_override("h_separation", 13)
		grid.add_theme_constant_override("v_separation", 14)
		grid.custom_minimum_size.x = 578
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_ui.feature_actions.add_child(grid)
		var rows := range(GameState.market_cats.size())
		if not rows.is_empty() and GameState.market_cats.back().get("highlight") == "精选保底":
			rows.push_front(rows.pop_back())
		for index in rows:
			var offer := GameState.market_cats[index]
			var badge: String = "已锁定" if offer.get("locked", false) else offer.get("highlight", "")
			_market_card(grid, "Offer%d" % index, GameState.market_preview(offer), _offer_detail.bind(offer), offer.price, badge)
		if rows.is_empty():
			_ui.empty_note("猫咪都找到家了", "heart_note")
		if can_rescue:
			Roster.Portrait.prepare(int(Roster.coat_for(stray)))
	_ui._fit_sheet()

func _market_card(parent: Control, key: String, cat: Dictionary, action: Callable, price: int, badge: String) -> void:
	var hud = _ui.top_hud
	var stray := key == "Stray"
	var card: Button = hud.button(parent, key, Rect2(), action)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var w := 322 if stray else 184
	var extra := 146 if stray else 0
	card.custom_minimum_size = Vector2(w, 344 + extra)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hud.plate(card, Rect2(Vector2.ZERO, card.custom_minimum_size), "e1f1e8" if stray else ("fff0cc" if badge else "f6efdf"), 26)
	var span := 136 + extra
	hud.plate(card, Rect2((w - span) * .5, 10, span, span), "fffaf0", span / 2)
	hud.image(card, Roster.portrait_for(cat, true), Rect2((w - span) * .5 - 12, 1, span + 24, span + 24)).name = "Portrait"
	if not badge.is_empty():
		var title: Label = hud.text(card, badge, Rect2(4, 3, 94, 31), 18, "6e3d1d")
		title.name = "Highlight"
		title.add_theme_stylebox_override("normal", Flat.box("ffd485" if badge != "已锁定" else "bde5d6", 16))
	hud.text(card, cat.name, Rect2(2, 148 + extra, w - 4, 36), 25).name = "CatName"
	var breed: Label = hud.text(card, cat.breed, Rect2(2, 181 + extra, w - 4, 30), 20, Flat.MUTED)
	breed.name = "Breed"
	while breed.get_theme_font_size("font_size") > 16 and Flat.font().get_string_size(cat.breed, HORIZONTAL_ALIGNMENT_LEFT, -1, breed.get_theme_font_size("font_size")).x > w - 8:
		breed.add_theme_font_size_override("font_size", breed.get_theme_font_size("font_size") - 1)
	Flat.cat_badges(card, cat, Rect2(w / 2 - 81, 215 + extra, 162, 34))
	hud.text(card, "吸引力 %s" % Economy.attraction_text(cat), Rect2(0, 251 + extra, w, 36), 21, "25634f").name = "Attraction"
	# Both the picture and price open the same preview. Nothing is spent on this page.
	hud.plate(card, Rect2(10, 288 + extra, w - 20, 47), Flat.MINT if stray else Flat.YELLOW, 24)
	if stray:
		hud.text(card, "免费领养", Rect2(10, 288 + extra, w - 20, 47), 23)
	else:
		var width := Flat.font().get_string_size(str(price), HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x
		var x := floorf((w - width - 36) / 2)
		hud.image(card, Flat.icon("coin"), Rect2(x, 295, 34, 34))
		hud.text(card, str(price), Rect2(x + 34, 288, width + 5, 47), 23,
			Flat.price_color(price, GameState.coins)).name = "Price"

func _refresh_offers(free: bool, count: int) -> void:
	if GameState.market_unseen() or market_free() != free or count != GameState.market_refreshes:
		_market()
		return
	if not GameState.refresh_market(free):
		_ui.show_notice("金币不足或刷新次数已用完")
		return
	_done("market", "市场已刷新")

func _offer_detail(offer: Dictionary, rescue_day := "") -> void:
	var stray := not rescue_day.is_empty()
	if GameState.market_unseen() or (not stray and not GameState.market_cats.has(offer)):
		_market()
		return
	var cat := offer if stray else GameState.market_preview(offer)
	var title: String = "流浪猫救助" if stray else offer.get("highlight", "")
	if offer.get("locked", false):
		title = "已锁定"
	_ui.panel_start("market", "猫咪详情" if title.is_empty() else title, "%s   ·   %s   ·   持有 %d 金币" % [
		cat.name, cat.breed, GameState.coins])
	var card := Control.new()
	card.name = "MarketPreview"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(578, 311 + 56 * ceili(cat.traits.size() / 3.0))
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ui.feature_actions.add_child(card)
	var hud = _ui.top_hud
	hud.plate(card, Rect2(0, 0, 578, 295), "e3f1e6" if stray else "fae9cf", 36)
	hud.image(card, Roster.portrait_for(cat, true), Rect2(-8, 0, 290, 290)).name = "Portrait"
	Flat.cat_badges(card, cat, Rect2(272, 17, 205, 43), 23)
	hud.text(card, "Lv.1", Rect2(480, 17, 83, 43), 22, Flat.MUTED)
	hud.text(card, "吸引力  %s" % Economy.attraction_text(cat), Rect2(264, 67, 288, 54), 30, "25634f").name = "Attraction"
	for i in 3:
		var value := int(cat[["health", "satiety", "mood"][i]])
		hud.text(card, ["健康", "饱腹", "心情"][i], Rect2(263, 125 + 52*i, 60, 46), 23)
		hud.plate(card, Rect2(336, 140 + 52*i, 150, 16), "fffcf2", 8)
		hud.plate(card, Rect2(336, 140 + 52*i, 1.5 * value, 16), "64ac91" if value >= 50 else Flat.CORAL, 8)
		hud.text(card, str(value), Rect2(490, 125 + 52*i, 70, 46), 23)
	for i in cat.traits.size():
		var tag: String = cat.traits[i]
		var stars := int(cat.trait_ranks[tag])
		var colors: Array = Flat.QUALITY_COLORS[stars - 1]
		var chip: Label = hud.text(card, "%s %d★" % [tag, stars], Rect2(i % 3 * 195, 308 + 56 * (i / 3), 186, 47), 22, colors[1])
		chip.add_theme_stylebox_override("normal", Flat.box(colors[0], 19))
		chip.name = "Trait%d" % i
	var full := GameState.free_cat_spaces() == 0
	if stray:
		_ui.panel_line("刚获救的小猫有点虚弱，接回后记得喂食、陪玩。")
		_ui.add_feature_button("猫舍暂无空位" if full else "免费领养", _rescue.bind(rescue_day, cat), full, "heart_note", Flat.MINT).name = "AdoptStray"
	else:
		var held := GameState.market_lock()
		var locked := held == offer
		if title in ["精选保底", "今日推荐"]:
			_ui.panel_line("初始吸引力居本档前 10%%   ·   至少 %d 项标签满星" % [1 if title == "今日推荐" else 2])
		var price := int(offer.price)
		var buy := "购买   ·   %d 金币" % price
		if full or GameState.coins < price:
			buy = ("暂无空位" if full else "金币不足") + "   ·   售价 %d 金币" % price
		var buy_button: Button = _ui.add_feature_button(buy, _purchase.bind(offer), full or GameState.coins < price, "coin", Flat.YELLOW)
		# A full cattery is a capacity error, while a red amount specifically
		# communicates that the price is above the current balance.
		if not full:
			Flat.price_button(buy_button, price, GameState.coins)
		buy_button.name = "BuyMarketCat"
		var lock_text := "解除锁定" if locked else "锁定这只猫"
		if not held.is_empty() and not locked:
			lock_text += "   ·   替换「%s」" % held.name
		_ui.add_feature_button(lock_text, _lock_offer.bind(offer), false, "star", Flat.MINT).name = "LockMarketCat"
		_ui.panel_line("锁定占 1 个展示位，刷新和次日换新都会保留。")
	_ui.add_feature_button("返回市场", _market.bind(stray), false, "back").name = "BackToMarket"
	_ui._fit_sheet()

func _lock_offer(offer: Dictionary) -> void:
	if GameState.toggle_market_lock(offer):
		_done("market", "已锁定，刷新后保留" if offer.get("locked", false) else "已解除锁定")
	else:
		_market()

func _purchase(offer: Dictionary) -> void:
	if GameState.market_unseen():
		_market()
		return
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
	_shown_cleanliness = GameState.room_cleanliness
	_ui.panel_start("clean", "清洁房间", "当前清洁度   %d / 100" % GameState.room_cleanliness)
	_ui.meter("清洁度低于 20 时，猫咪会持续掉健康。", GameState.room_cleanliness, 100, "clean")
	_ui.panel_line("猫舍 %d 级   ·   %d 只猫   ·   持有 %d 金币" % [GameState.house_level, GameState.cats.size(), GameState.coins])
	_inspection("clean", "检查清洁度，不花金币")
	var clean := GameState.room_cleanliness >= 100
	var clean_button: Button = _ui.add_feature_button("房间已经很干净了" if clean else "清洁至 100   ·   %d 金币" % GameState.cleaning_cost(), _clean_room,
		clean or GameState.coins < GameState.cleaning_cost(), "clean", Flat.MINT)
	if not clean:
		Flat.price_button(clean_button, GameState.cleaning_cost(), GameState.coins)

func _clean_room() -> void:
	if GameState.room_cleanliness < 100:
		_done("clean", "房间已清洁" if GameState.clean_room() else "金币不足")

func _management_links() -> void:
	var hud = _ui.top_hud
	var row := Control.new()
	row.name = "ManagementLinks"
	row.custom_minimum_size = Vector2(578, 120)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.feature_actions.add_child(row)
	var placed: int = GameState.room_layouts.house.size()
	var visible_count: int = hud.MANAGEMENT.house.filter(func(key): return GameState.unlocked(key)).size()
	var width: float = (578.0 - 10.0 * (visible_count - 1)) / maxi(1, visible_count)
	var guide_clean: bool = Guide.house_step("house").get("action") == "house"
	for i in hud.MANAGEMENT.house.size():
		var key: String = hud.MANAGEMENT.house[i]
		if not GameState.unlocked(key):
			continue
		var cleaning := key == "clean"
		var slot := 0
		for prior in range(i):
			if GameState.unlocked(hud.MANAGEMENT.house[prior]): slot += 1
		var card: Button = hud.button(row, key, Rect2((width + 10) * slot, 0, width, 120), _ui.open_action.bind(key))
		hud.plate(card, Rect2(0, 0, width, 120), "d9efe5" if cleaning else ("e8e0f8" if key == "competition" else "fee9c0"), 26)
		var offset: float = (width - 282) / 2
		hud.image(card, Flat.icon(key), Rect2(offset + 12, 18, 84, 84))
		hud.text(card, "清洁房间" if cleaning else ("猫咪大赛" if key == "competition" else "家具布局"), Rect2(offset + 92, 16, 174, 45), 25)
		var caption := "清洁度 %d / 100" % _shown_cleanliness if cleaning else ("每日 3 次 · 淘汰赛" if key == "competition" else "已摆放 %d 件" % placed)
		if cleaning and guide_clean:
			caption = "检查清洁度  %d" % _shown_cleanliness
		var dirty := cleaning and _shown_cleanliness < 20
		hud.text(card, caption, Rect2(offset + 92, 61, 174, 40), 20, "a13c26" if dirty else Flat.MUTED)
		if dirty and GameState.settings.badges:
			hud.plate(card, Rect2(width - 33, 10, 21, 21), Flat.CORAL, 11).name = "NeedsCleaning"

func _house() -> void:
	_shown_cleanliness = GameState.room_cleanliness
	var level := GameState.house_level
	var capacity := GameState.house_capacity()
	_ui.panel_start("house", "猫舍管理", "猫舍 %d 级   ·   已养 %d / %d 只   ·   %d 金币\n猫咖总吸引力 +%d%%   ·   治疗床位 %d 个" % [
		level, GameState.cats.size(), capacity, GameState.coins, Progression.house_bonus(level), GameState.treatment_capacity()])
	_management_links()
	if Guide.house_step("house").get("action") == "house":
		_ui.panel_line("先点「清洁房间」检查环境，不用花钱扩建。")
	if not GameState.breeding.is_empty():
		_ui.panel_line("已为繁育中的小猫预留 1 个位置" if GameState.cats.size() < capacity else "猫舍已满，小猫出生后可暂住猫篮。")
	elif not GameState.pending_kitten.is_empty():
		var action := "猫篮里有小猫    ·    选择去留" if GameState.basket_ready() else "小猫已出生    ·    点开猫篮"
		_ui.add_feature_button(action, _ui.open_action.bind("breed"), false, "breed", Flat.YELLOW)
	if GameState.cats.size() > capacity:
		_ui.panel_line("原有猫咪可继续照顾，腾出空位后可再接新猫。")
	if level >= Progression.RELEASE_LEVEL:
		_ui.panel_line("猫舍已满级")
	else:
		var next := level + 1
		var gain := GameState.house_capacity(next) - capacity
		var hint := "猫位 +%d" % gain if gain > 0 else _capacity_hint()
		var names := "、".join(GameState.breeds_at_tier(next))
		var cost := GameState.house_upgrade_cost()
		var details := "升至 %d 级   ·   吸引力加成 %d%% → %d%%\n%s" % [next, Progression.house_bonus(level), Progression.house_bonus(next), hint]
		if not names.is_empty():
			details += "\n%d 阶   ·   %s" % [next, names]
		if GameState.unlocked("market") and GameState.market_quality_limit(next) > GameState.market_quality_limit():
			details += "\n市场新增%s品质" % GameState.quality_name(GameState.market_quality_limit(next))
		_ui.panel_line(details)
		_ui.meter("扩建资金   %d / %d" % [mini(cost, GameState.coins), cost], mini(cost, GameState.coins), cost, "coin")
		var upgrade: Button = _ui.add_feature_button("升级猫舍   ·   %d 金币" % cost, _upgrade_house.bind(level),
			GameState.coins < cost, "plus", Flat.YELLOW)
		Flat.price_button(upgrade, cost, GameState.coins)

func _upgrade_house(level: int) -> void:
	if level != GameState.house_level or level >= Progression.RELEASE_LEVEL:
		return
	var capacity := GameState.house_capacity()
	if not GameState.upgrade_house(level):
		_ui.show_notice("还差 %d 金币可升级" % (GameState.house_upgrade_cost() - GameState.coins))
		return
	var message := "猫舍 %d 级，吸引力 +%d%%" % [GameState.house_level, Progression.house_bonus(GameState.house_level)]
	if GameState.house_capacity() > capacity:
		message += "，新增 1 个猫位"
	_done("house", message)

func _needs_care(cat: Dictionary) -> bool:
	return cat.sick or int(cat.satiety) < 60 or int(cat.mood) < GameState.CARE_MOOD or int(cat.health) < 60

func care_count() -> int:
	return GameState.cats.filter(_needs_care).size()

func _care() -> void:
	_ui.panel_start("care", "今日照护", "需要照护 %d 只   ·   猫粮 %d 份   ·   玩具 %d 次   ·   护理包 %d 份" % [care_count(), GameState.food_stock + GameState.premium_food, GameState.toy_uses + GameState.premium_toys, GameState.health_items])
	if not GameState.cats.is_empty() and "care" not in GameState.manager.house_steps and (GameState.guide_active() or not GameState.manager.legacy):
		_ui.panel_line("全员最低值    饱腹 %d    心情 %d    健康 %d" % [
			GameState.cats.map(func(cat): return cat.satiety).min(),
			GameState.cats.map(func(cat): return cat.mood).min(),
			GameState.cats.map(func(cat): return cat.health).min()])
		_inspection("care", "检查全员状态")
	_shown_wish = GameState.care_wish()
	if not _shown_wish.is_empty():
		var cat := GameState.get_cat(_shown_wish.id)
		var text := "%s%s   ·   额外亲密 +%d\n小心愿，不完成也没关系" % [str(cat.name).left(6), _shown_wish.text, _shown_wish.bonus]
		var link: Button = _ui.add_feature_button(text, _ui.open_cat_profile.bind(int(cat.id)), false, "", "ffeadf", Roster.coat_for(cat))
		link.name = "CareWish"
		Roster.tint_button_icon(link, cat)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_ui.feature_actions.add_child(row)
	var feed: Button = _ui.add_feature_button("一键全员喂食", _feed_all, false, "bowl", Flat.YELLOW)
	feed.name = "CareFeedAll"
	var play: Button = _ui.add_feature_button("一键陪玩", func(): _done("care", GameState.play_all()), false, "wand", Flat.MINT)
	play.name = "CarePlayAll"
	var health: Button = _ui.add_feature_button("一键护理", _health_all, false, "health", "d9efe8")
	health.name = "CareHealthAll"
	for action: Button in [feed, play]:
		action.reparent(row)
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action.alignment = HORIZONTAL_ALIGNMENT_CENTER
	health.reparent(row)
	health.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	health.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var amount := GameState.play_needs().size()
	if amount > 0:
		var regular := mini(amount, GameState.toy_uses)
		var premium := mini(amount - regular, GameState.premium_toys)
		if regular + premium == 0:
			_ui.add_feature_button("玩具用完了，去商店补充", _ui.common_actions.open_shop.bind(_ui, "toy"), false, "shop")
		else:
			var cost := "普通玩具 %d 次" % regular if regular else ""
			if premium:
				cost += ("、" if regular else "") + "高级玩具 %d 次" % premium
			_ui.panel_line("心情最低的 %d 只各玩一次，消耗%s" % [regular + premium, cost])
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

func _feed_all() -> void:
	if GameState.food_stock + GameState.premium_food == 0 and GameState.cats.any(func(cat): return cat.satiety < 100):
		_ui.common_actions.open_shop(_ui, "food")
		return
	_done("care", Roster.feed_all())

func _health_all() -> void:
	var waiting := GameState.cats.filter(func(cat: Dictionary) -> bool:
		return not bool(cat.get("treatment", false)) and int(cat.get("health", 100)) < 100)
	waiting.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.health) == int(b.health):
			return int(a.id) < int(b.id)
		return int(a.health) < int(b.health))
	if waiting.is_empty():
		_done("care", "没有需要护理的猫咪")
		return
	if GameState.health_items <= 0:
		_ui.common_actions.open_shop(_ui, "health")
		return
	var used := 0
	for cat in waiting:
		if GameState.health_items <= 0:
			break
		if GameState.use_health_item(int(cat.id)):
			used += 1
	var remaining := waiting.size() - used
	var message := "已护理 %d 只猫咪" % used
	if remaining > 0:
		message += "，护理包不足，还有 %d 只未护理" % remaining
	_done("care", message)

# Public entry point used by the welcome-back page.  Keep the batch action in
# one place so both 今日照护 and 离线回归 use the same sorting, inventory and
# shop fallback rules.
func health_all() -> void:
	_health_all()
