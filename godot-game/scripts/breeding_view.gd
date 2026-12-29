extends RefCounted
## Pair selection is only a preview. Optional care remains available during
## the wait, and the birth announcement survives an offline birth.

const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const Genetics = preload("res://scripts/breeding.gd")
const Economy = preload("res://scripts/cafe_economy.gd")
const GREEN := "266552"
const PEACH := "a54d37"
var _ui
var _hud
var _selected := [-1, -1]
var _focus := {}
var _clock: Label
var _boost: Button
var _care_label: Label
var _nest: Button
var _toy: Button
var _care_locked_until := 0
var _capacity := ""
var _choice: Control

func open(main, capacity_hint: String, pair: Array = [], focus: Dictionary = {}) -> void:
	_ui = main
	_hud = main.top_hud
	_capacity = capacity_hint
	_clock = null
	_boost = null
	_care_label = null
	_nest = null
	_toy = null
	_selected = [-1, -1]
	_focus = {}
	if not GameState.breeding.is_empty():
		_selected = [int(GameState.breeding.first), int(GameState.breeding.second)]
		_focus = GameState.breeding.get("focus", {})
		_compare(true)
	elif GameState.birth_unread:
		_basket()
	elif GameState.basket_ready():
		_birth()
	else:
		if pair.size() == 2 and pair[0] != pair[1]:
			var a := GameState.get_cat(int(pair[0]))
			var b := GameState.get_cat(int(pair[1]))
			if GameState.cat_unavailable_reason(a).is_empty() and GameState.cat_unavailable_reason(b).is_empty():
				_selected = [int(a.id), int(b.id)]
				var side := int(focus.get("parent", -1))
				if side in [0, 1] and [a, b][side].traits.has(focus.get("tag", "")):
					_focus = focus.duplicate()
		_pick()

func _has_kitten() -> bool:
	return not GameState.get_cat(GameState.last_kitten_id).is_empty()

func tick() -> void:
	if is_instance_valid(_choice) and _choice.is_visible_in_tree() and _ui._page == "breed":
		var kitten := GameState.departure_cat(GameState.last_kitten_id)
		if not kitten.is_empty():
			_refresh_choice(kitten)
	if is_instance_valid(_clock) and _clock.is_visible_in_tree() and _ui._page == "breed" and not GameState.breeding.is_empty():
		var left := maxi(0, ceili(float(GameState.breeding.finish) - Time.get_unix_time_from_system()))
		var space := "猫舍已满，出生后暂住猫篮" if GameState.cats.size() >= GameState.house_capacity() else "已预留 1 个猫位"
		_clock.text = "%s   ·   距出生 %02d:%02d:%02d" % [space, left / 3600, left / 60 % 60, left % 60]
		if is_instance_valid(_boost):
			var seconds := Genetics.boost_seconds(GameState.breeding)
			var used := int(GameState.breeding.get("boosts_used", 0))
			if not seconds or not left:
				_boost.text = "本次加速已用完" if left else "小猫即将出生"
				_boost.disabled = true
			else:
				var effect := "立即出生" if left <= seconds else "缩短 " + Genetics.duration_text(seconds)
				var stock := "持有 %d 份" % GameState.breed_boosts if GameState.breed_boosts else "去商店购买"
				_boost.text = "繁育加速  %d / %d   ·   %s\n%s   ·   每份缩短原时长的 %d%%" % [used, Genetics.BOOST_LIMIT, effect, stock, Genetics.BOOST_PERCENT]
		if is_instance_valid(_nest):
			_update_care()

func _row(height: float) -> Control:
	var row := Control.new()
	row.custom_minimum_size = Vector2(578, height)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.feature_actions.add_child(row)
	return row

func _text(parent: Control, value: String, area: Rect2, size: int, color := Flat.INK) -> Label:
	while size > 17 and Flat.font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > area.size.x - 3:
		size -= 1
	var label: Label = _hud.text(parent, value, area, size, color)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label

func _portrait(parent: Control, cat: Dictionary, area: Rect2) -> void:
	_hud.image(parent, Roster.portrait_for(cat, area.size.x > 120), area).name = "Portrait"

func _pick() -> void:
	var full := GameState.free_cat_spaces() == 0
	var prompt := "从下方选两只猫，看看小猫会像谁"
	if not _selected.has(-1):
		_compare(false)
		return
	if full:
		prompt = "猫舍已满，仍可繁育   ·   猫篮可暂住 1 只"
	elif _selected != [-1, -1]:
		prompt = "再选一只猫，就能预览遗传结果"
	_ui.panel_start("breed", "猫咪繁育", prompt)
	_pair_art(false, true)
	if full and GameState.unlocked("adoption"):
		_ui.add_feature_button("领养委托  ·  为猫咪寻找新家", _ui.open_action.bind("adoption"), false, "heart_note", "d9efe3")
	if _has_kitten():
		_ui.add_feature_button("查看上次出生记录", _birth, false, "note", "ffedbc")
	var ranked_cats: Array = []
	for cat in GameState.cats:
		var id := int(cat.id)
		var reason := GameState.cat_unavailable_reason(cat)
		var quality := GameState.quality_rank(String(cat.get("quality", "普通")))
		var selected := _selected.has(id)
		# Surface high-tier, high-quality parents first. Selected parents stay
		# at the top while the second parent is being chosen.
		var score := int(cat.tier) * 100000 + quality * 10000 + roundi(Economy.attraction(cat) * 100.0) + Economy.level(cat)
		ranked_cats.append({"cat": cat, "reason": reason, "selected": selected,
			"available": reason.is_empty() or cat.at_cafe, "score": score})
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
		if _selected.has(id):
			reason = "已选 · 点此取消"
		var disabled := not reason.is_empty() and not _selected.has(id)
		if cat.at_cafe and reason.is_empty():
			reason = "在岗 · 可选"
		var look := Genetics.appearance(cat)
		var hint := "%d 阶 · %s" % [int(cat.tier), cat.quality]
		if not look.is_empty():
			hint += " · " + look
		if cat.tier > GameState.house_level:
			hint += " · 品种未解锁"
		var caption := "%s  ·  %s     %s\n%s" % [cat.name, cat.breed, reason if reason else "选择", hint]
		var button: Button = _ui.add_feature_button(caption, _select.bind(id), disabled, "",
			"d9efe3" if _selected.has(id) else "f6ecda", Roster.coat_for(cat))
		button.name = "Parent%d" % id
		Roster.tint_button_icon(button, cat)
	if GameState.cats.size() < 2:
		var market := "去猫舍的宠物市场看看吧。" if GameState.unlocked("market") else "店长 %d 级开放宠物市场。" % GameState.Manager.required("market")
		_ui.panel_line("还需要一只猫咪，" + market)
	if GameState.unlocked("album"):
		_ui.add_feature_button("繁育限定图鉴   ·   %d / %d" % [GameState.collected_coats.size(), GameState.BREEDS.size()],
			_ui.common_actions.rare_album.bind(_ui), false, "album", "dfece8")

func _select(id: int) -> void:
	var slot := _selected.find(id)
	if slot >= 0:
		_remove(slot)
		return
	slot = _selected.find(-1)
	if slot < 0:
		return
	_selected[slot] = id
	_pick()

func _remove(side: int) -> void:
	_selected[side] = -1
	if int(_focus.get("parent", -1)) == side:
		_focus = {}
	_pick()

func _pin(side: int, tag: String) -> void:
	var choice := {"parent": side, "tag": tag}
	_focus = {} if _focus == choice else choice
	_compare(false)

func _pair_art(locked: bool, compact: bool) -> void:
	var three_rows := not compact and _selected.any(func(id): return GameState.get_cat(id).traits.size() > 4)
	var height := 220 if compact else (231 if locked else 390)
	var row := _row(height)
	for side in 2:
		var x := side * 298
		var cat := GameState.get_cat(_selected[side])
		var card: Panel = _hud.plate(row, Rect2(x, 0, 280, height), "ffebd8" if side == 0 else "dfefe9", 32)
		card.name = "ParentCard%d" % side
		if cat.is_empty():
			_hud.plate(card, Rect2(82, 23, 116, 116), "fffaf0bc", 58)
			_hud.image(card, Flat.icon("paw"), Rect2(103, 44, 74, 74)).modulate.a = .4
			_text(card, "等待选择", Rect2(8, 148, 264, 46), 23, Flat.MUTED)
			continue
		var portrait_size := 79 if locked else (140 if compact or three_rows else 166)
		var px := 8.0 if locked else (280 - portrait_size) * .5
		_hud.plate(card, Rect2(px, 12, portrait_size, portrait_size), "fffaf0ae", 85)
		_portrait(card, cat, Rect2(px, 6, portrait_size, portrait_size))
		if not locked:
			var remove: Button = _hud.button(card, "ChangeParent%d" % side, Rect2(209, 0, 71, 74), _remove.bind(side))
			_hud.plate(remove, Rect2(10, 10, 48, 48), Flat.PAPER, 24)
			_hud.image(remove, Flat.icon("close"), Rect2(14, 14, 40, 40))
		var y := 11 if locked else portrait_size + 3
		var inset := 86 if locked else 10
		_text(card, "%s  ·  %s" % [cat.name, cat.breed], Rect2(inset, y, 270 - inset, 40), 24)
		var info := "%d 阶  ·  %s  ·  Lv.%d" % [cat.tier, cat.quality, Economy.level(cat)]
		if not compact and not locked:
			info = "%d阶 · %s · 初始吸引力 %s" % [cat.tier, cat.quality, String.num(Economy.initial_attraction(cat), 2)]
		_text(card, info,
			Rect2(inset, y + 37, 270 - inset, 33), 20, Flat.MUTED)
		if compact:
			continue
		var look := Genetics.appearance(cat)
		if not look.is_empty() and not locked:
			_text(card, look, Rect2(22, portrait_size - 32, 236, 34), 19, "784f88").add_theme_stylebox_override("normal", Flat.box("fffaf0ed", 17))
		for index in cat.traits.size():
			var tag: String = cat.traits[index]
			var pinned: bool = int(_focus.get("parent", -1)) == side and _focus.get("tag") == tag
			var step := (43 if three_rows else 62) if locked else (54 if three_rows else 65)
			var top := 96 if locked else portrait_size + 84
			var rect := Rect2(9 + index % 2 * 134, top + floori(index / 2.0) * step, 128, step - 5)
			if cat.traits.size() % 2 == 1 and index == cat.traits.size() - 1:
				rect.position.x = 76
			var chip: Button = _hud.button(card, "Trait%d_%d" % [side, index], rect, _pin.bind(side, tag))
			chip.disabled = locked
			_hud.plate(chip, Rect2(Vector2.ZERO, rect.size), Flat.YELLOW if pinned else "fffaf0e6", 18)
			var rank := int(cat.trait_ranks[tag])
			_text(chip, "%s %d★" % [tag, rank], Rect2(3, 0, 122, rect.size.y), 21, Flat.INK if pinned else GREEN)
	if not locked:
		_hud.image(row, Flat.icon("love"), Rect2(259, 77, 60, 60))

func _compare(waiting: bool) -> void:
	var a := GameState.get_cat(_selected[0])
	var b := GameState.get_cat(_selected[1])
	if a.is_empty() or b.is_empty():
		return
	var odds: Dictionary = GameState.breeding.odds if waiting and GameState.breeding.has("odds") else Genetics.forecast(GameState, a, b)
	var prompt := "各继承一个不同的标签，可点选一个必传"
	if not _focus.is_empty():
		prompt = "必传「%s」 · 另一只猫随机传下一个标签" % _focus.tag
	_ui.panel_start("breed", "期待小猫" if waiting else "猫咪繁育", "" if waiting else prompt)
	_pair_art(waiting, false)
	if odds.outcomes.is_empty() and not waiting:
		_ui.panel_line("两只猫的品种都未解锁，点右上角的叉换一只吧。")
		return
	if waiting:
		_ui.add_guide_link(["care", "house", "clinic", "decor", "dispatch"])
		_care_panel()
	_forecast(odds)
	var slots: Array = GameState.breeding.get("return_slots", []) if waiting else [GameState.cafe_slots.find(int(a.id)), GameState.cafe_slots.find(int(b.id))]
	var shifts := PackedStringArray()
	for slot in slots:
		if int(slot) >= 0:
			shifts.append(str(int(slot) + 1))
	if not shifts.is_empty():
		var warning := "%s 号位暂离" % "、".join(shifts)
		if not waiting and shifts.size() == GameState.cafe_slots.size() - GameState.cafe_slots.count(-1):
			warning = "确认后暂无猫接客"
		var bar := _row(49)
		_hud.plate(bar, Rect2(0, 0, 578, 49), "ffe6d4", 22)
		_text(bar, warning + " · 出生或取消后，健康且原位空闲才回岗", Rect2(8, 0, 562, 49), 20, PEACH).name = "ShiftWarning"
	if waiting:
		_clock = _ui.feature_body
		_boost = _ui.add_feature_button("", _speed_up, false, "shine", Flat.YELLOW)
		_boost.name = "AccelerateBreeding"
		tick()
		_ui.add_feature_button("取消本次繁育", _cancel, false, "close", "ffe0d3")
	else:
		var full := GameState.free_cat_spaces() == 0
		var action := "确认繁育    ·    免费    ·    " + Genetics.duration_text(int(odds.seconds))
		if GameState.unlocked("task") and not GameState.tasks.get("weekly_breed_claimed", false):
			action += "   ·   周任务 +%d" % GameState.Tasks.birth_points(odds.base_minutes)
		if full:
			action += "\n满员时小猫暂住猫篮"
		var confirm: Button = _ui.add_feature_button(action, _confirm.bind(odds), false, "breed", Flat.YELLOW)
		confirm.name = "ConfirmBreeding"
		if full:
			var choices := "留养、送养或出售" if GameState.unlocked("adoption") else "留养或出售"
			_ui.panel_line("猫篮只住 1 只小猫。%s后，才能再次繁育。" % choices)
			if GameState.unlocked("adoption"):
				_ui.add_feature_button("查看领养委托", _ui.open_action.bind("adoption"), false, "heart_note", "d9efe3")
		_ui.add_feature_button("查看遗传规则", _rules, false, "note")

func _care_panel() -> void:
	var status := Genetics.care_status(GameState.breeding)
	if status.is_empty():
		return
	var done: int = status.done
	var complete := done == int(status.total)
	var height := 63 if complete else 147
	var row := _row(height)
	_hud.plate(row, Rect2(0, 0, 578, height), "e3f1ea", 29)
	_hud.image(row, Flat.icon("check" if complete else "love"), Rect2(15, 9, 43, 43))
	var title := "照护完成   %d / %d" % [done, status.total]
	var saved := int(GameState.breeding.get("care_saved", 0))
	if saved:
		title += "   ·   已缩短 " + Genetics.duration_text(saved)
	_care_label = _text(row, title, Rect2(58, 1, 510, 57), 21, GREEN)
	if complete:
		return
	_nest = _hud.button(row, "TendNest", Rect2(14, 56, 268, 78), _tend.bind(done, "nest"))
	_toy = _hud.button(row, "TendToy", Rect2(296, 56, 268, 78), _tend.bind(done, "toy"))
	Flat.skin(_nest, Flat.PAPER, 21, 24)
	Flat.skin(_toy, Flat.YELLOW, 21, 24)

func _update_care() -> void:
	var status := Genetics.care_status(GameState.breeding)
	if status.is_empty():
		_nest.disabled = true
		_toy.disabled = true
		return
	var wait := int(status.wait)
	var hint := "二选一，也可跳过" if wait == 0 else "%02d:%02d:%02d 后可选" % [wait / 3600, wait / 60 % 60, wait % 60]
	_care_label.text = "可选照护  %d / %d   ·   %s" % [status.done, status.total, hint]
	_nest.disabled = wait != 0
	_toy.disabled = wait != 0
	_nest.text = "整理猫窝  ·  免费\n缩短 " + Genetics.duration_text(status.seconds)
	var effect := "异瞳 +%d 个百分点" % Genetics.CARE_EYE_POINTS if status.eyes else "限定色 +%d 个百分点" % Genetics.CARE_COAT_POINTS
	_toy.text = ("普通玩具 ×1  ·  余 %d" % GameState.toy_uses if GameState.toy_uses > 0 else "去商店补充玩具") + "\n" + effect

func _tend(step: int, choice: String) -> void:
	# Several steps may be ready on return. Ignore a double tap on a
	# freshly rebuilt card instead of spending another toy.
	if Time.get_ticks_msec() < _care_locked_until:
		return
	if choice == "toy" and GameState.toy_uses <= 0:
		_ui.common_actions.open_shop(_ui, "toy")
		return
	var status := Genetics.care_status(GameState.breeding)
	if Genetics.tend(GameState, step, choice):
		_care_locked_until = Time.get_ticks_msec() + 350
		open(_ui, _capacity)
		_ui.refresh_ui()
		if choice == "nest":
			_ui.show_notice("猫窝整理好啦，提前 " + Genetics.duration_text(status.seconds) + " 出生")
		else:
			_ui.show_notice("异瞳概率提高了 %d 个百分点" % Genetics.CARE_EYE_POINTS if status.eyes else "限定色概率提高了 %d 个百分点" % Genetics.CARE_COAT_POINTS)
	else:
		tick()

func _forecast(odds: Dictionary) -> void:
	var bonus := int(odds.get("quality_bonus", 0))
	var boosts := PackedStringArray()
	if odds.get("faster", 0):
		boosts.append("用时 −%d%%" % odds.faster)
	if bonus:
		boosts.append("高品质 +%d%%" % bonus)
	if odds.get("coat_bonus", 0) and odds.outcomes.any(func(item): return int(item.rate) < 100):
		boosts.append("限定色 +%d%%" % odds.coat_bonus)
	var outcomes: Array = odds.outcomes
	var height := 115 + 62 * outcomes.size() + (34 if not boosts.is_empty() else 0)
	var row := _row(height)
	_hud.plate(row, Rect2(0, 0, 578, height), "f4eddf", 30)
	_hud.image(row, Flat.icon("shine"), Rect2(21, 9, 39, 39))
	var headline := "先确定品种，再抽限定色"
	if odds.has("parent_potential"):
		headline = "初始吸引力落在上半区的概率约 %d%%" % roundi(25 + 50 * float(odds.parent_potential))
	_text(row, headline, Rect2(64, 7, 490, 39), 23).name = "PotentialForecast"
	var y := 46
	for index in outcomes.size():
		var result: Dictionary = outcomes[index]
		var shade := Genetics.rare_name(result.breed)
		_hud.plate(row, Rect2(22, y + 6, 22, 22), Genetics.rare_color(result.breed).to_html(), 11)
		_text(row, "%s  %s" % [result.breed, "50%" if outcomes.size() == 2 else "100%"],
			Rect2(56, y, 228, 34), 22).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_text(row, "限定「%s」 %d%%" % [shade, result.rate], Rect2(284, y, 278, 34), 21, PEACH)
		var misses := int(GameState.coat_misses.get(result.breed, 0))
		for marker in Genetics.GUARANTEE:
			_hud.plate(row, Rect2(24 + marker * 37, y + 44, 31, 12), "eda542" if marker < misses else "dfd5bf", 6)
		var label := "本次生出此品种必得限定色" if int(result.rate) == 100 else "同品种最多再生 %d 只必得" % (Genetics.GUARANTEE - misses)
		_text(row, label, Rect2(250, y + 32, 312, 32), 19, PEACH if int(result.rate) == 100 else Flat.MUTED)
		y += 62
	var low := int(odds.qualities[0])
	var high := int(odds.qualities[1])
	var quality := GameState.quality_name(low)
	if odds.improve:
		quality += " %d%% · %s %d%%" % [90 - bonus, GameState.quality_name(low + 1), 10 + bonus]
	elif low != high:
		quality += " %d%% · %s %d%%" % [50 - bonus, GameState.quality_name(high), 50 + bonus]
	_text(row, "品质  " + quality, Rect2(8, y + 1, 562, 34), 21, GREEN)
	_text(row, "另有 %d%% 概率出现异瞳，可与限定色同时出现" % odds.eyes, Rect2(10, y + 33, 558, 33), 20, Flat.MUTED)
	if not boosts.is_empty():
		_text(row, "照护加成  ·  " + "  ".join(boosts), Rect2(12, y + 65, 554, 32), 20, GREEN)

func _rules() -> void:
	_ui.panel_start("breed", "遗传规则", "每只小猫保留父母的特点，也有自己的个性。")
	_ui.add_feature_button("返回配对", _compare.bind(false), false, "back", Flat.MINT)
	_ui.panel_line("在岗猫确认繁育时自动离岗。出生或取消后，健康且原岗位空闲的猫自动回岗，替班猫继续工作。")
	_ui.panel_line("初始吸引力看双亲在各自品阶和品质范围中的位置。小猫在自己的范围里随机抽两次数值，按双亲位置的平均百分比取较高值，否则取较低值。小猫仍有机会超过双亲，金币升级不遗传。")
	_ui.panel_line("限定色使最终吸引力提高 8%，异瞳提高 12%，两者兼有时共提高 25%。")
	_ui.panel_line("繁育时间由较高的品阶决定。双方饱腹都达到 90 用时减少 10%，亲密都达到 40 再减少 5%。确认后这些加成保持不变，父母在小猫出生前不能上岗。")
	_ui.panel_line("每窝最多使用 %d 份繁育加速，每份缩短确认时长的 %d%%。免费整理猫窝不占次数。" % [Genetics.BOOST_LIMIT, Genetics.BOOST_PERCENT])
	_ui.panel_line("等待期间有 1 至 3 次可选照护，出生前都能补做。整理猫窝可免费缩短本次用时的 5%，每次最多 5 分钟。也可用普通玩具 1 次，限定色概率增加 2 个百分点。所有品种都保底时，改为异瞳概率增加 1 个百分点。跳过照护不影响原有概率和出生时间。")
	_ui.panel_line("品种只从已解锁的父母品种中抽取。品质受当前猫舍的市场上限限制。双方同品质时有 10% 机会提高一级，达到上限时不再提高。品质不同时各占一半。")
	_ui.panel_line("双方亲密都达到 60 或 100，提高一级或继承较高品质的概率分别增加 3 或 8 个百分点。双方亲密都达到 100、心情都达到 90，限定色概率各增加 3 个百分点。")
	_ui.panel_line("父母各传一个不同的标签，可指定其中一个。随机继承时，共有标签权重翻倍。亲密达到 60 的一方，可选标签中最高星的权重再翻倍。继承星级最多比幼猫品质高一星，其余标签随机生成。")
	_ui.panel_line("拥有「擅长繁育」且亲密达到 40 的猫，限定色概率额外增加 1 个百分点。选择繁育专精再加 3 个百分点。确认配对后，新的升星和专精只影响下一窝。")
	_ui.panel_line("先确定品种，再抽该品种的限定色。基础 8%，同品种加 8%，双方「擅长繁育」每星加 1%，每位持有对应限定色的父母再加 12%。")
	_ui.panel_line("同一品种连续 5 只未出限定色，第 6 只必出。其他品种单独累计，取消不计次数。")
	_ui.panel_line("异瞳独立抽取，基础 3%，父母每有一只异瞳加 7%。限定色和异瞳都能在图鉴中留念，也特别受摄影客喜爱。")

func _confirm(displayed: Dictionary) -> void:
	var a := GameState.get_cat(_selected[0])
	var b := GameState.get_cat(_selected[1])
	if not a.is_empty() and not b.is_empty() and displayed != Genetics.forecast(GameState, a, b):
		_compare(false)
		_ui.show_notice("猫咪状态有变化，请确认新的繁育预览")
		return
	if GameState.start_breeding(_selected[0], _selected[1], _focus):
		open(_ui, _capacity)
		# A double tap on Confirm must not spend an item in the same spot.
		if is_instance_valid(_boost):
			_boost.disabled = true
			_boost.get_tree().create_timer(.35).timeout.connect(_boost.set_disabled.bind(false))
		_ui.refresh_ui()
	else:
		open(_ui, _capacity)
		_ui.show_notice("请检查猫篮和猫咪状态")

func _speed_up() -> void:
	var seconds := Genetics.boost_seconds(GameState.breeding)
	if seconds <= 0:
		return
	if not GameState.breed_boosts:
		_ui.common_actions.open_shop(_ui, "boost")
		return
	if GameState.accelerate_breeding():
		if GameState.birth_unread:
			open(_ui, _capacity)
		else:
			tick()
			_ui.show_notice("已缩短 " + Genetics.duration_text(seconds))
		_ui.refresh_ui()

func _cancel() -> void:
	var pair := _selected.duplicate()
	if GameState.cancel_breeding():
		open(_ui, _capacity)
		_ui.refresh_ui()
		var count := pair.filter(func(id): return GameState.cafe_slots.has(id)).size()
		_ui.show_notice("已取消繁育，%d 只猫已回岗" % count if count else "已取消繁育，猫咪留在猫舍")

func _basket() -> void:
	var kitten := GameState.pending_kitten if not GameState.pending_kitten.is_empty() else GameState.get_cat(GameState.last_kitten_id)
	var names := PackedStringArray()
	for parent in kitten.get("parents", []):
		names.append(parent.name)
	var title := "有一只小猫在等你" if names.size() < 2 else "%s 的小猫在等你" % "和".join(names)
	_ui.panel_start("breed", "小猫来啦", title)
	var row := _row(343)
	var reveal: Button = _hud.button(row, "RevealArt", Rect2(0, 0, 578, 343), _birth)
	_hud.plate(reveal, Rect2(126, 6, 326, 326), "ffedcd", 163)
	var basket: TextureRect = _hud.image(reveal, Flat.icon("market"), Rect2(145, 23, 288, 288))
	basket.pivot_offset = Vector2(144, 237)
	_hud.image(reveal, Flat.icon("heart_note"), Rect2(395, 2, 111, 111))
	_hud.image(reveal, Flat.icon("shine"), Rect2(86, 87, 70, 70))
	_hud.image(reveal, Flat.icon("shine"), Rect2(428, 241, 48, 48))
	var sway := basket.create_tween().set_loops()
	sway.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sway.tween_property(basket, "rotation", -.065, .24)
	sway.tween_property(basket, "rotation", .065, .4)
	sway.tween_property(basket, "rotation", 0.0, .24)
	sway.tween_interval(.9)
	_ui.add_feature_button("点开猫篮    ·    看看小猫像谁", _birth, false, "paw", Flat.YELLOW).name = "RevealKitten"

static func new_discoveries(store) -> PackedStringArray:
	# Capture this before opening the basket advances the permanent album.
	var result := PackedStringArray()
	var kitten: Dictionary = store.pending_kitten
	if not store.birth_unread or kitten.is_empty():
		return result
	var kind := str(kitten.breed)
	if not store.collected_breeds.has(kind):
		result.append("新品种")
	if kitten.get("coat_variant", "") == Genetics.rare_name(kind) and not store.collected_coats.has(kind):
		result.append("限定色")
	if kitten.get("odd_eyes", false) and not store.collected_eyes.has(kind):
		result.append("异瞳")
	return result

func _birth() -> void:
	_selected = [-1, -1]
	_focus = {}
	var discoveries := new_discoveries(GameState)
	var first_look := GameState.reveal_birth()
	var kitten := GameState.departure_cat(GameState.last_kitten_id)
	if kitten.is_empty():
		_pick()
		return
	if first_look:
		_ui.refresh_ui()
	var look := Genetics.appearance(kitten)
	var nameplate := "%s  ·  %d 阶  ·  %s  ·  吸引力 %s" % [kitten.breed, kitten.tier, kitten.quality, Economy.attraction_text(kitten)]
	if GameState.basket_ready():
		nameplate += "\n暂住猫篮时不能上岗或派遣，安置后可再次繁育。"
	_ui.panel_start("breed", "猫篮里的小猫" if GameState.basket_ready() and not first_look else "小猫出生啦", nameplate)
	var row := _row(232)
	_hud.plate(row, Rect2(184, 4, 210, 210), "f4e6f6" if look else "f9e9c8", 105)
	_portrait(row, kitten, Rect2(177, 0, 224, 224))
	_hud.image(row, Flat.icon("shine"), Rect2(100, 52, 67, 67))
	if discoveries.is_empty():
		_hud.image(row, Flat.icon("heart_note"), Rect2(410, 20, 88, 88))
	else:
		_hud.plate(row, Rect2(401, 34, 175, 104), "f4e6f6", 29)
		_text(row, "图鉴新点亮", Rect2(404, 43, 169, 39), 22, "68486d")
		_text(row, " · ".join(discoveries), Rect2(401, 81, 175, 42), 20, "68486d").name = "Discovery"
	if first_look:
		var portrait: TextureRect = row.get_node("Portrait")
		portrait.pivot_offset = Vector2(112, 195)
		portrait.scale = Vector2(.66, .66)
		portrait.create_tween().tween_property(portrait, "scale", Vector2.ONE, .52).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if look:
			_celebrate(row)
	var appearance := "%s  ·  吸引力 +%d%%" % [look, Economy.appearance_bonus(kitten)] if look else "小奶猫"
	_text(row, appearance, Rect2(156, 186, 266, 46), 24, "68486d" if look else GREEN).add_theme_stylebox_override("normal", Flat.box("f4e6f6" if look else "dbeee6", 23))
	if GameState.cats.any(func(cat): return cat.id != kitten.id):
		var compare: Button = _hud.button(row, "KittenCompareButton", Rect2(428, 149, 147, 77), _comparison_list.bind(int(kitten.id)))
		compare.mouse_filter = Control.MOUSE_FILTER_PASS
		compare.text = "对比换猫" if _basket_full() else "对比猫咪"
		Flat.skin(compare, Flat.MINT, 23, 31)
	var family := _row(156)
	_hud.plate(family, Rect2(0, 0, 578, 156), "f4eddf", 32)
	for i in kitten.parents.size():
		var origin: Dictionary = kitten.parents[i]
		var y: int = 10 + 47 * i
		_text(family, "%s  ·  %s" % [origin.name, origin.breed], Rect2(14, y, 267, 41), 22)
		_text(family, "传下", Rect2(280, y, 70, 41), 20, Flat.MUTED)
		_hud.plate(family, Rect2(358, y, 192, 41), "dcefe5", 20)
		_text(family, "%s  %d★" % [origin.tag, kitten.trait_ranks[origin.tag]], Rect2(358, y, 192, 41), 22, GREEN)
	var extra := "、".join(kitten.traits.slice(2))
	_text(family, "自己的个性  ·  " + extra, Rect2(12, 102, 554, 44), 21, PEACH)
	var adoption := GameState.unlocked("adoption")
	var height := 112 if adoption else 61
	_choice = _row(height)
	_choice.name = "KittenChoice"
	_hud.plate(_choice, Rect2(0, 0, 578, height), "e1f0e8", 28)
	_hud.image(_choice, Flat.icon("cafe"), Rect2(15, 8, 45, 45))
	for i in (2 if adoption else 1):
		var label: Label = _hud.text(_choice, "", Rect2(68, 6 + i * 50, 494, 49), 22, GREEN if i == 0 else Flat.INK)
		label.name = "Attraction" if i == 0 else "AdoptionValue"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if adoption:
		_hud.image(_choice, Flat.icon("heart_note"), Rect2(15, 58, 45, 45))
		_hud.text(_choice, "›", Rect2(530, 56, 42, 47), 29, GREEN)
		var offer_link: Button = _hud.button(_choice, "ViewOffer", Rect2(0, 53, 578, 59), _view_offer.bind(int(kitten.id)))
		offer_link.mouse_filter = Control.MOUSE_FILTER_PASS
	_refresh_choice(kitten)
	if GameState.basket_ready():
		_basket_choices(kitten)
		return
	if first_look:
		_ui.add_guide_link(["shift", "care", "house", "clinic", "decor", "dispatch"])
	_ui.add_feature_button("查看小猫档案", _ui.open_cat_profile.bind(int(kitten.id)), false, "note", Flat.YELLOW)
	if adoption:
		_ui.add_feature_button("查看领养委托", _ui.open_action.bind("adoption"), false, "heart_note", "d9efe3")
	_ui.add_feature_button("返回繁育室", _pick, false, "back")

func _refresh_choice(kitten: Dictionary) -> void:
	var forecast: Dictionary = _ui.cafe_service.staffing_preview(kitten)
	var shift := "已在猫咖上岗" if kitten.at_cafe else GameState.cat_unavailable_reason(kitten) + "，暂时无法上岗"
	if not forecast.is_empty():
		var action := "补上空位" if forecast.replaced.is_empty() else "替换 " + str(forecast.replaced.name).left(7)
		var prefix := "留养后" if GameState.basket_ready() else ""
		shift = "%s%s   ·   总吸引力 %+.2f" % [prefix, action, forecast.delta]
	var lines := [[_choice.get_node("Attraction"), shift]]
	if _choice.has_node("AdoptionValue") and GameState.unlocked("adoption"):
		var offer := GameState.Adoption.best_offer(GameState, GameState.adoption_board(), kitten)
		var adoption := "暂无可送养的委托"
		if not offer.is_empty():
			adoption = "%d 份委托  ·  最高 %d 金币（含奖励 %d）" % [offer.count, offer.total, offer.bonus]
		lines.append([_choice.get_node("AdoptionValue"), adoption])
	for line in lines:
		var label: Label = line[0]
		if label.text == line[1]:
			continue
		label.text = line[1]
		var size := 22
		while size > 17 and Flat.font().get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 460:
			size -= 1
		label.add_theme_font_size_override("font_size", size)

func _view_offer(id: int) -> void:
	var kitten := GameState.departure_cat(id)
	var offer := GameState.Adoption.best_offer(GameState, GameState.adoption_board(), kitten)
	_ui.open_action("adoption", offer)

func _basket_full() -> bool:
	return GameState.basket_ready() and GameState.cats.size() >= GameState.house_capacity()

func _comparison_list(id: int) -> void:
	var kitten := GameState.departure_cat(id)
	if kitten.is_empty() or id != GameState.last_kitten_id:
		open(_ui, _capacity)
		return
	var full := _basket_full()
	_ui.panel_start("breed", "选择对比猫咪", "点一只猫和%s对比，%s" % [
		kitten.name, "确认出售后才能替换。" if full else "不会改变猫舍成员。"])
	_ui.add_feature_button("返回猫篮" if GameState.basket_ready() else "返回出生记录", _birth, false, "back")
	var candidates := GameState.cats.filter(func(cat): return int(cat.id) != id)
	var list := _row(106 * candidates.size())
	list.name = "KittenCompareList"
	var y := 0
	for cat in candidates:
		var old_id := int(cat.id)
		var button: Button = _hud.button(list, "CompareCat%d" % old_id, Rect2(0, y, 578, 96), _compare_kitten.bind(id, old_id))
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		_hud.plate(button, Rect2(0, 0, 578, 96), Flat.SOFT, 28)
		_portrait(button, cat, Rect2(6, 2, 92, 92))
		_text(button, "%s  ·  %s" % [cat.name, cat.breed], Rect2(101, 7, 254, 40), 23).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		Flat.cat_badges(button, cat, Rect2(101, 51, 152, 34), 20)
		_text(button, "吸引力  " + Economy.attraction_text(cat), Rect2(361, 7, 173, 40), 21, GREEN)
		var reason := GameState.kitten_swap_reason(id, old_id) if full else GameState.cat_unavailable_reason(cat)
		if not full and cat.get("dispatching", false):
			reason = "派遣中"
		var status := reason if reason else ("猫咖上岗中" if cat.at_cafe else "在猫舍")
		_text(button, status, Rect2(262, 48, 268, 38), 20, PEACH if reason else Flat.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_text(button, "›", Rect2(535, 0, 38, 96), 33, GREEN)
		y += 106

func _compare_kitten(id: int, old_id: int) -> void:
	var kitten := GameState.departure_cat(id)
	var old := GameState.get_cat(old_id)
	if kitten.is_empty() or id != GameState.last_kitten_id or old.is_empty() or id == old_id:
		_comparison_list(id)
		return
	_ui.panel_start("breed", "猫咪对比", "满级预估按双方 Lv.%d、健康和亲密均为 100 计算，保留各自的标签与专精。" % Economy.MAX_LEVEL)
	var table := _row(490)
	table.name = "KittenComparison"
	_hud.plate(table, Rect2(0, 0, 578, 490), Flat.SOFT, 30)
	_hud.image(table, Flat.icon("paw"), Rect2(251, 55, 76, 76))
	var labels := ["初始吸引力", "当前吸引力", "满级预估", "五星标签", "特殊外观"]
	for i in labels.size():
		var y := 243 + i * 48
		if i % 2 == 0:
			_hud.plate(table, Rect2(9, y, 560, 46), "fffaf0cd", 22)
		_text(table, labels[i], Rect2(213, y, 152, 46), 21, Flat.MUTED)
	_comparison_column(table, kitten, 9, "小猫")
	_comparison_column(table, old, 367, "在养")
	if _basket_full():
		var reason := GameState.kitten_swap_reason(id, old_id)
		var action := "替换  %s  ·  查看出售详情" % old.name if reason.is_empty() else "不可替换  ·  " + reason
		_ui.add_feature_button(action, _ask_swap.bind(id, old_id), not reason.is_empty(), "paw", Flat.YELLOW).name = "KittenSwapButton"
	_ui.add_feature_button("换一只对比", _comparison_list.bind(id), false, "cats", Flat.MINT)
	_ui.add_feature_button("返回猫篮" if GameState.basket_ready() else "返回出生记录", _birth, false, "back")

func _comparison_header(table: Control, cat: Dictionary, x: int, role: String) -> void:
	var selling := role == "出售"
	var fill := "ffe0d3" if selling else ("d9efe3" if role in ["小猫", "留养"] else "ffebd8")
	var col: Panel = _hud.plate(table, Rect2(x, 7, 202, 229), fill, 24)
	_portrait(col, cat, Rect2(37, 0, 128, 128))
	_text(col, role, Rect2(3, 2, 55, 35), 18, PEACH if selling else GREEN)
	_text(col, cat.name, Rect2(7, 115, 188, 36), 23)
	_text(col, "%s  Lv.%d" % [cat.breed, Economy.level(cat)], Rect2(5, 148, 192, 34), 19, Flat.MUTED)
	Flat.cat_badges(col, cat, Rect2(22, 185, 158, 35), 20)

func _comparison_column(table: Control, cat: Dictionary, x: int, role: String) -> void:
	_comparison_header(table, cat, x, role)
	var projected := cat.duplicate()
	projected.health = 100
	projected.bond = 100
	var stars := 0
	for tag in cat.traits:
		if int(cat.trait_ranks.get(tag, 1)) == 5:
			stars += 1
	var look := Genetics.appearance(cat)
	var values := ["%.2f" % Economy.initial_attraction(cat), Economy.attraction_text(cat),
		Economy.attraction_text(projected, Economy.MAX_LEVEL - Economy.level(cat)), "%d / %d" % [stars, cat.traits.size()],
		"%s +%d%%" % [look, Economy.appearance_bonus(cat)] if look else "无"]
	for i in values.size():
		_text(table, values[i], Rect2(x, 243 + i * 48, 202, 46), 25 if i == 2 else 22, GREEN if i == 2 else Flat.INK)

func _ask_swap(id: int, old_id: int) -> void:
	var reason := GameState.kitten_swap_reason(id, old_id)
	if reason:
		_compare_kitten(id, old_id)
		_ui.show_notice(reason)
		return
	var old := GameState.get_cat(old_id)
	var price := Economy.sell_price(old)
	var refund := Economy.upgrade_refund(old)
	_ui.panel_start("breed", "确认替换", "将永久出售「%s」，无法撤销。" % old.name)
	var row := _row(236)
	# Keep both portraits on the same side as in the comparison.
	_comparison_header(row, GameState.pending_kitten, 9, "留养")
	_comparison_header(row, old, 367, "出售")
	_hud.image(row, Flat.icon("paw"), Rect2(251, 73, 76, 76))
	var slot := GameState.cafe_slots.find(old_id)
	_ui.panel_line("小猫将接替猫咖的第 %d 个岗位。" % (slot + 1) if slot >= 0 else "小猫将入住猫舍，猫咖阵容不变。")
	_ui.panel_line("出售 %d 金币  +  升级返还 %d 金币" % [price - refund, refund])
	_ui.add_feature_button("取消  ·  返回对比", _compare_kitten.bind(id, old_id), false, "back").name = "KittenSwapCancel"
	var confirm: Button = _ui.add_feature_button("确认出售并留养  ·  到账 %d 金币" % price, _swap.bind(id, old_id, price, slot), true, "coin", "ffe0d3")
	confirm.name = "KittenSwapConfirm"
	confirm.get_tree().create_timer(.35).timeout.connect(confirm.set_disabled.bind(false))

func _swap(id: int, old_id: int, price: int, slot: int) -> void:
	if slot != GameState.cafe_slots.find(old_id) or not GameState.swap_kitten(id, old_id, price):
		_compare_kitten(id, old_id)
		_ui.show_notice("猫咪状态或价格有变化，请重新确认")
		return
	_ui.refresh_ui()
	_birth()
	_ui.show_notice("小猫已%s，收到 %d 金币" % ["接替上岗" if slot >= 0 else "入住猫舍", price])

func _basket_choices(kitten: Dictionary) -> void:
	var full := GameState.cats.size() >= GameState.house_capacity()
	var id := int(kitten.id)
	var keep := "猫舍已满  ·  可点上方「对比换猫」" if full else "留养   ·   接回猫舍"
	_ui.add_feature_button(keep, _keep.bind(id), full, "paw", Flat.YELLOW).name = "KeepKitten"
	if GameState.unlocked("adoption"):
		_ui.add_feature_button("送养   ·   查看领养委托", _ui.open_action.bind("adoption"), false, "heart_note", "d9efe3").name = "AdoptKitten"
	_ui.add_feature_button("出售   ·   %d 金币" % Economy.sell_price(kitten), _ask_sale.bind(id), false, "coin").name = "SellKitten"
	if full:
		_ui.panel_line("猫舍 %d / %d 只   ·   %s" % [GameState.cats.size(), GameState.house_capacity(), _capacity])

func _keep(id: int) -> void:
	if GameState.keep_kitten(id):
		_ui.refresh_ui()
		_ui.show_notice("小猫已入住猫舍")
	_birth()

func _ask_sale(id: int) -> void:
	if not GameState.basket_ready() or id != GameState.last_kitten_id:
		open(_ui, _capacity)
		return
	var kitten := GameState.pending_kitten
	var price := Economy.sell_price(kitten)
	var caption := "%s   ·   %s" % [kitten.breed, kitten.quality]
	var look := Genetics.appearance(kitten)
	if look:
		caption += "   ·   " + look
	_ui.panel_start("breed", "出售小猫", caption)
	_portrait(_row(242), kitten, Rect2(168, 0, 242, 242))
	_ui.panel_line("出售后小猫将永久离开，无法撤销。")
	_ui.add_feature_button("返回猫篮", _birth, false, "back").name = "CancelSellKitten"
	var confirm: Button = _ui.add_feature_button("确认出售   ·   %d 金币" % price, _sell.bind(id, price), true, "coin", "ffe0d3")
	confirm.name = "ConfirmSellKitten"
	confirm.get_tree().create_timer(.35).timeout.connect(confirm.set_disabled.bind(false))

func _sell(id: int, price: int) -> void:
	if GameState.basket_ready() and id == GameState.last_kitten_id and price == Economy.sell_price(GameState.pending_kitten):
		var paid := GameState.sell_cat(id)
		if paid > 0:
			_ui.refresh_ui()
			_ui.show_notice("已出售小猫，收到 %d 金币" % paid)
	open(_ui, _capacity)

func _celebrate(row: Control) -> void:
	for i in 10:
		var angle := TAU * i / 10.0
		var direction := Vector2(cos(angle), sin(angle))
		var pos := Vector2(268, 88) + direction * Vector2(88, 55)
		var star: TextureRect = _hud.image(row, Flat.icon("star" if i % 2 else "love"), Rect2(pos, Vector2(42, 42)))
		star.pivot_offset = Vector2(21, 21)
		star.scale = Vector2.ZERO
		var burst := star.create_tween().set_parallel()
		var delay := .15 + .08 * (i % 3)
		burst.tween_property(star, "position", pos + direction * Vector2(135, 74), .85).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		burst.tween_property(star, "scale", Vector2.ONE, .26).set_delay(delay)
		burst.tween_property(star, "modulate:a", 0.0, .35).set_delay(delay + .53)
		burst.chain().tween_callback(star.queue_free)
