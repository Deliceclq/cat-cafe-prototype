extends RefCounted
## Selection is local to one invitation. Only confirmation changes the save.
const Flat = preload("res://scripts/flat_ui.gd")
const Roster = preload("res://scripts/cat_roster.gd")
const Visits = preload("res://scripts/visitor_events.gd")
const Economy = preload("res://scripts/cafe_economy.gd")
const SUMMARY := {
	"photo": "选 1 只拍封面    ·    %d 金币起",
	"birthday": "选 2 只陪伴    ·    %d 金币起",
	"dessert": "换上甜点菜单    ·    %d 金币",
	"play": "陪玩 1 次    ·    亲密度 +8",
	"table": "修好咖啡桌    ·    声望 +1 或 +2",
	"show": "派遣 5 分钟    ·    额外 %d 金币",
	"market": "限购一份    ·    半价补给",
	"fan": "选 1 只在岗猫    ·    %d 金币起"
}

var _ui
var _item: Dictionary
var _key: String
var _ids := []
var _show_quote := 0

func card(main, item: Dictionary) -> void:
	_ui = main
	var key: String = item.offer
	# Fixed-choice invitations fit directly on the event page. Only invitations
	# that require selecting one or more cats open a second sheet.
	if key in ["market", "table", "dessert"]:
		_item = item
		_key = key
		_ids.clear()
		_inline_fixed(item)
		return
	var summary: String = SUMMARY[key]
	if int(item.reward) > 0:
		summary = summary % int(item.reward)
	var title := "%s    ›\n%s" % [item.title, summary]
	var button: Button = main.add_feature_button(title, _open.bind(item), false, Visits.OFFERS[key][1], "ffedc8")
	button.name = "Visit%d" % item.id
	button.custom_minimum_size.y = 108

func _inline_fixed(item: Dictionary) -> void:
	_ui.panel_line("%s\n%s" % [item.title, item.description])
	match _key:
		"market":
			_ui.panel_line("现有 %d 金币    ·    普通粮 %d 份    ·    玩具 %d 次" % [GameState.coins, GameState.food_stock, GameState.toy_uses])
			_choice("普通粮 3 份    ·    45 金币", "food", GameState.coins < 45)
			_choice("普通玩具 3 次    ·    90 金币", "yarn", GameState.coins < 90, 1)
		"table":
			_choice("请师傅    ·    30 金币    ·    声望 +2", "decor", GameState.coins < 30)
			_choice("自己修    ·    免费    ·    声望 +1", "paw", false, 1)
		"dessert":
			var ready: bool = GameState.cafe_operation.is_open and not _ui.cafe_service.active_cats().is_empty()
			if not ready:
				_ui.panel_line("先让猫咪上岗并开始营业")
			_choice("使用甜点菜单    ·    获得 %d 金币" % _item.reward, "cake", not ready)
	_ui.add_feature_button("婉拒邀请", _finish.bind(true, 0), false, "close", "f6dfd4").name = "DeclineVisit%d" % item.id

func _open(item: Dictionary) -> void:
	_item = item
	_key = item.offer
	_ids.clear()
	_draw()

func _draw() -> void:
	_ui.panel_start("event", _item.title, _item.description)
	_ui.add_feature_button("返回事件列表", _ui.open_action.bind("event"), false, "back").name = "VisitBack"
	match _key:
		"market":
			_ui.panel_line("现有 %d 金币    ·    普通粮 %d 份    ·    玩具 %d 次" % [GameState.coins, GameState.food_stock, GameState.toy_uses])
			_choice("普通粮 3 份    ·    45 金币", "food", GameState.coins < 45)
			_choice("普通玩具 3 次    ·    90 金币", "yarn", GameState.coins < 90, 1)
		"table":
			_choice("请师傅    ·    30 金币    ·    声望 +2", "decor", GameState.coins < 30)
			_choice("自己修    ·    免费    ·    声望 +1", "paw", false, 1)
		"dessert":
			var ready: bool = GameState.cafe_operation.is_open and not _ui.cafe_service.active_cats().is_empty()
			if not ready:
				_ui.panel_line("先让猫咪上岗并开始营业")
			_choice("使用甜点菜单    ·    获得 %d 金币" % _item.reward, "cake", not ready)
		_:
			_pick_cats()
	_ui.add_feature_button("婉拒邀请", _finish.bind(true, 0), false, "close", "f6dfd4").name = "DeclineVisit"

func _choice(title: String, glyph: String, disabled: bool, option := 0) -> void:
	var choice: Button = _ui.add_feature_button(title, _finish.bind(false, option), disabled, glyph, Flat.MINT)
	# Event choices that spend coins use the same green/ red price language as
	# the shop. Rewards and free choices intentionally keep the regular ink.
	var cost := 0
	match _key:
		"market": cost = 45 if option == 0 else 90
		"table": cost = 30 if option == 0 else 0
	if cost > 0:
		Flat.price_button(choice, cost, GameState.coins)
	choice.name = "AcceptVisit%d" % option

func _pick_cats() -> void:
	var total := Visits.needed(_key)
	var amount := Visits.quote(GameState, _item, _ids)
	var label := "确认参加    ·    获得 %d 金币" % amount
	if _key == "play":
		label = "陪玩一次    ·    普通玩具 −1"
		if GameState.toy_uses < 1:
			var restock: Button = _ui.add_feature_button("补充玩具 1 次    ·    %d 金币" % GameState.TOY_PRICE,
				_restock, GameState.coins < GameState.TOY_PRICE, "yarn", Flat.YELLOW)
			Flat.price_button(restock, GameState.TOY_PRICE, GameState.coins)
	elif _key == "show":
		label = "派去展会    ·    回程额外 %d 金币" % amount
		if not _ids.is_empty():
			_show_quote = int(GameState.dispatch_quote(GameState.get_cat(_ids[0]), 2).reward)
			amount += _show_quote
			label = "派去展会    ·    回程共 %d 金币" % amount
	_ui.panel_line("已选 %d / %d    ·    点头像选择，再点取消" % [_ids.size(), total])
	_choice(label, "check", _ids.size() != total)
	var wish := GameState.care_wish() if _key == "play" else {}
	var ranked: Array = []
	for cat in GameState.cats:
		var blocked_reason := Visits.reason(GameState, _key, cat)
		var extra := int(Visits.extra(_item, cat))
		var route_pay := int(GameState.dispatch_quote(cat, 2).reward) if _key == "show" else 0
		var wish_target := 1 if wish.get("action", "") == "play" and int(wish.get("id", -1)) == int(cat.id) else 0
		# Put usable, high-value cats first. The event-specific bonus is the
		# primary key, followed by the short exhibition quote, attraction and
		# level. Blocked cats stay visible at the bottom so their reason remains
		# discoverable without competing with usable choices.
		var score := extra * 100000 + route_pay * 100 + wish_target * 10000 \
			+ roundi(Economy.attraction(cat) * 10.0) * 10 + Economy.level(cat)
		ranked.append({"cat": cat, "blocked": blocked_reason, "extra": extra, "score": score,
			"allowed": blocked_reason.is_empty(), "selected": int(cat.id) in _ids})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a.selected) != bool(b.selected):
			return bool(a.selected)
		if bool(a.allowed) != bool(b.allowed):
			return bool(a.allowed)
		if int(a.score) != int(b.score):
			return int(a.score) > int(b.score)
		return int(a.cat.id) < int(b.cat.id))
	for entry in ranked:
		var cat: Dictionary = entry.cat
		var blocked: String = entry.blocked
		var id := int(cat.id)
		var extra: int = entry.extra
		var info := blocked
		if info.is_empty():
			if _key == "show":
				info = "饱腹 %d  ·  派遣 %d 金币" % [cat.satiety, GameState.dispatch_quote(cat, 2).reward]
			elif _key == "play":
				info = "心情 %d    ·    亲密度 %d" % [cat.mood, cat.bond]
				if wish.get("action") == "play" and wish.id == id:
					info = "心愿  ·  亲密度 %d → %d" % [cat.bond, mini(100, int(cat.bond) + 8 + int(wish.bonus))]
			else:
				info = "额外 +%d 金币" % extra if extra else cat.breed
		var title := "%s%s  ·  %s" % ["已选  " if id in _ids else "", cat.name, info]
		var button: Button = _ui.add_feature_button(title, _toggle.bind(id), not blocked.is_empty(), "",
			"ffe19a" if id in _ids else "e5f1e8", Roster.coat_for(cat))
		button.name = "VisitCat%d" % id
		if _key in ["show", "play"]:
			button.add_theme_font_size_override("font_size", 22)
		Roster.tint_button_icon(button, cat)

func _toggle(id: int) -> void:
	if id in _ids:
		_ids.erase(id)
	elif _ids.size() < Visits.needed(_key):
		_ids.append(id)
	elif Visits.needed(_key) == 1:
		_ids[0] = id
	else:
		_ui.show_notice("先取消一只已选猫咪")
		return
	_draw()

func _restock() -> void:
	if GameState.buy_toys(1):
		_ui.refresh_ui()
		_draw()

func _finish(decline: bool, option: int) -> void:
	# The invitation is fixed, but the route is priced at departure.
	if not decline and _key == "show" and _ids.size() == 1:
		var cat := GameState.get_cat(_ids[0])
		if Visits.reason(GameState, _key, cat).is_empty() and _show_quote != int(GameState.dispatch_quote(cat, 2).reward):
			_draw()
			_ui.show_notice("已更新预计奖励，请重新确认")
			return
	var before := GameState.coins
	if not Visits.finish(GameState, int(_item.id), _ids, decline, option):
		_ui.open_action("event")
		_ui.show_notice("邀请或条件已变化，请重新选择")
		return
	var note := "已婉拒邀请"
	if not decline:
		match _key:
			"show": note = "已出发，5 分钟后自动结算"
			"play": note = "陪玩完成，心情和亲密度已更新"
			"table": note = "咖啡桌修好啦，声望 +%d" % (2 if option == 0 else 1)
			"market": note = "已收到普通粮 3 份" if option == 0 else "已收到普通玩具 3 次"
			_: note = "完成邀请，获得 %d 金币" % (GameState.coins - before)
	_ui.cafe_service.refresh_configuration()
	_ui.common_actions.refresh_events()
	_ui.show_notice(note)
