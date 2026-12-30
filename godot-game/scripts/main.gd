extends Node2D

const Flat = preload("res://scripts/flat_ui.gd")
const CafeServiceScript = preload("res://scripts/cafe_service.gd")
const CatRosterScript = preload("res://scripts/cat_roster.gd")
const NameDialog = preload("res://scripts/name_dialog.gd")
const SceneHUD = preload("res://scripts/scene_hud.gd")
const HouseActions = preload("res://scripts/house_actions.gd")
const CafeActions = preload("res://scripts/cafe_actions.gd")
const CommonActions = preload("res://scripts/common_actions.gd")
const RoomEditor = preload("res://scripts/room_editor.gd")
const WebArt := preload("res://scripts/web_art.gd")
const PORTRAIT_VIEWPORT := Vector2(720, 1280)
const PANORAMA_VIEW_SIZE := Vector2(2275.556, 1280)
const art_assets := {"main": "res://assets/ui/main_menu.png", "cafe": "res://assets/ui/cafe.png", "cattery": "res://assets/ui/cattery.png"}

var scene_mode := "cafe"
var hud := CanvasLayer.new()
var top_hud := SceneHUD.new()
var bottom_nav: Control
var login_panel: PanelContainer
var logged_in := false
var cafe_service := CafeServiceScript.new()
var cat_roster: CatRosterScript
var _name_dialog: NameDialog
var house_actions := HouseActions.new()
var cafe_actions := CafeActions.new()
var common_actions := CommonActions.new()
var feature_panel := Control.new()
var feature_title: Label
var feature_body: Label
var feature_tabs := Control.new()
var feature_actions := VBoxContainer.new()
var _sheet := Control.new()
var _frame := Panel.new()
var _header: TextureRect
var _scroll := ScrollContainer.new()
var _feature_icon := Control.new()
var _back_management: Button
var _page := ""
var _cat_profile_return_page := ""
var _notices := {"breed": false, "dispatch": false}
var notice_label: Label
var _notice_timer := Timer.new()
var _last_rank := 0
var _seconds := 0.0
var _welcome := preload("res://scripts/return_view.gd").new()
var _return_report := {}
var _settling: ColorRect
var _progress: Label
var _web_document

var art_root: Control
var art_background: TextureRect
var art_scene: TextureRect
var _room_urls := {}
var _panoramas := {}
var _room_request: HTTPRequest
var _pending_room := ""
var _pending_action := ""
var _enter: Button
var art_zoom := 1.0
var _pointers := {}
var _panning := false
var _cat_pointer := -1
var _fortune_pointer := -1
var _cat_mouse := false
var editor := RoomEditor.new()
var room_cats := preload("res://scripts/room_cats.gd").new()
var _tools := Control.new()
var _editing := false

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#faf4e9"))
	if OS.has_feature("web"):
		Flat.prepare_name_glyphs(GameState.manager.name)
		for cat in GameState.cats:
			Flat.prepare_name_glyphs(cat.name)
	GameState.Tasks.roll(GameState)
	# An older save can return with hours of business but no visitor timer yet.
	GameState.Visits.initialize(GameState.cafe_operation)
	_prepare_return(cafe_service.start(-1.0, true))
	cafe_service.payment_received.connect(_on_payment)
	cafe_service.regular_letter.connect(_on_letter)
	add_child(hud)
	hud.add_child(top_hud)
	bottom_nav = top_hud.bottom_nav
	top_hud.chosen.connect(open_action)
	top_hud.guide_chosen.connect(_follow_guide)
	build_art_scene()
	art_scene.add_child(editor)
	room_cats.service = cafe_service
	art_scene.add_child(room_cats)
	room_cats.fortune_tapped.connect(_on_fortune_tapped)
	editor.hint.connect(show_notice)
	editor.focus_requested.connect(_center_item)
	editor.placement_changed.connect(_update_tray_count)
	editor.selection_changed.connect(_update_decor_selection)
	editor.setup(scene_mode, GameState.room_layouts[scene_mode])
	_build_panel()
	_build_toolbar()
	notice_label = top_hud.text(hud, "", Rect2(58, 143, 604, 62), 23, Flat.PAPER)
	notice_label.add_theme_stylebox_override("normal", Flat.box("272524f2", 30))
	notice_label.z_index = 120
	notice_label.hide()
	_notice_timer.one_shot = true
	_notice_timer.timeout.connect(notice_label.hide)
	add_child(_notice_timer)
	refresh_ui()
	if OS.has_feature("web"):
		_web_document = JavaScriptBridge.get_interface("document")
		var files = JavaScriptBridge.get_interface("catRooms")
		if files != null:
			_room_urls = {"cafe": str(files.cafe), "house": str(files.house)}
			_fetch_panorama("cafe")
			CatRosterScript.prepare_roster()
	if cafe_service.settling_offline:
		_settlement_overlay()

func _settlement_overlay() -> void:
	_reset_input()
	if is_instance_valid(_name_dialog):
		_name_dialog.cancel()
	room_cats.set_process(false)
	if is_instance_valid(cat_roster):
		cat_roster.set_process_input(false)
	_settling = ColorRect.new()
	_settling.color = Color("30271fa8")
	_settling.z_index = 150
	top_hud.place(hud, _settling, Rect2(Vector2.ZERO, PORTRAIT_VIEWPORT))
	_settling.mouse_filter = Control.MOUSE_FILTER_STOP
	top_hud.plate(_settling, Rect2(92, 535, 536, 210), Flat.PAPER, 40)
	top_hud.image(_settling, Flat.icon("income"), Rect2(313, 551, 94, 94))
	_progress = top_hud.text(_settling, "正在整理离线收获…", Rect2(105, 650, 510, 64), 28)

func _advance_return() -> void:
	var report := cafe_service.advance_settlement(24000)
	if cafe_service.settling_offline:
		_progress.text = "正在整理离线收获    %d%%" % cafe_service.settlement_percent()
		return
	_settling.hide()
	_settling.queue_free()
	room_cats.set_process(true)
	if is_instance_valid(cat_roster):
		cat_roster.set_process_input(true)
	_prepare_return(report)
	refresh_ui()
	_show_return()

func _on_letter(cat_name: String) -> void:
	if not logged_in or not GameState.unlocked("event"):
		return
	if _page == "event" and not feature_actions.has_node("VisitBack"):
		common_actions.open("event", self)
	show_notice("%s 收到常客来信，去「事件」看看吧" % cat_name)

func _on_payment(_amount: int, _tip: int, _position: Vector2) -> void:
	if not logged_in:
		return
	if scene_mode == "cafe":
		top_hud.update_income()

func _on_fortune_tapped(result: Dictionary) -> void:
	if not logged_in or scene_mode != "cafe":
		return
	refresh_ui()
	if bool(result.get("ok", false)):
		var count := int(result.get("count", 0))
		show_fortune_notice("招财猫送来 +%d 金币" % int(result.get("amount", 2)))
		if count == 3:
			show_fortune_notice("招财猫已记住你，之后可以继续点击赚取金币")
	else:
		match str(result.get("reason", "")):
			"limit": show_fortune_notice("今天的招财猫奖励已经领完了，明天再来吧")
			"cooldown": show_fortune_notice("招财猫正在摇手，稍等一下")
			_: show_fortune_notice("招财猫现在还没有准备好")

func _prepare_return(report: Dictionary) -> void:
	if report.is_empty():
		return
	# A returning host may have given birth during the offline simulation.
	var born := GameState.process_breeding() or GameState.birth_unread
	var cured := GameState.process_treatments()
	var reward := GameState.process_dispatches()
	var mail := GameState.deliver_adoption_mail()
	report.visits = GameState.Visits.advance(GameState) if GameState.unlocked("event") else 0
	var new_board: bool = GameState.adoptions.get("day", "") != Time.get_date_string_from_system()
	report.refills = _refresh_orders()
	report.trips = GameState.last_dispatch_results.duplicate(true) if reward > 0 else []
	report.photos = mail
	report.cured = cured
	report.birth = GameState.birth_unread or GameState.basket_ready()
	if reward > 0:
		_notices.dispatch = _page != "dispatch"
	# Preserve a player's current activity on resume. If its timer ran out,
	# refresh the open page first and show the receipt after it closes.
	if logged_in and feature_panel.visible:
		if (born and _page == "breed") or (cured and _page in ["clinic", "care"]) or (reward and _page == "dispatch"):
			house_actions.open(_page, self)
		elif _page == "return":
			_close_page()
		elif _page == "task" or (_page == "event" and not feature_actions.has_node("VisitBack")):
			common_actions.open(_page, self)
		elif _page == "market":
			house_actions.open(_page, self)
		elif _page == "adoption":
			house_actions.refresh_adoption(new_board)
	if (report.income or reward or report.birth or mail or report.letters or cured or report.visits
			or report.refills or GameState.Breeding.care_ready(GameState.breeding)):
		_return_report = report
	GameState.save_game()

func _refresh_orders() -> int:
	var board := GameState.adoptions
	if board.is_empty() or not GameState.unlocked("adoption"):
		return 0
	var before: Array = board.get("orders", []).map(func(o): return o.id)
	var orders := GameState.adoption_board()
	var count := orders.filter(func(o): return o.id not in before).size()
	if count > 0 and _page != "adoption":
		GameState.adoptions.unread = true
		GameState.save_game()
	return count

func _show_return() -> void:
	if _return_report.is_empty() or not logged_in or _editing or feature_panel.visible:
		return
	if is_instance_valid(cat_roster) and cat_roster.visible:
		return
	_reset_input()
	_welcome.open(self, _return_report)
	_return_report = {}

func _process(delta: float) -> void:
	if _web_document != null and _web_document.hidden:
		return
	if cafe_service.settling_offline:
		_advance_return()
		return
	cafe_service.stories_enabled = logged_in
	# Mobile WebViews can suspend frames without a matching resume notification.
	# Settle only the gap after the last simulated tick, never the same delta twice.
	var now := Time.get_unix_time_from_system()
	if now - cafe_service.clock >= 60.0:
		GameState.Tasks.roll(GameState)
		_prepare_return(cafe_service.resume(now, true))
		if cafe_service.settling_offline:
			_settlement_overlay()
			return
		refresh_ui()
		delta = 0.0
	elif now - cafe_service.clock > 1.0:
		# Short background trips keep the existing visitors and do not open a
		# receipt. Catch up now instead of accumulating lag across short trips.
		delta = maxf(delta, now - cafe_service.clock - cafe_service.accumulator)
	_show_return()
	cafe_service.tick(delta)
	if GameState.tick_cat_needs(delta):
		cafe_service.refresh_configuration()
	_seconds += delta
	if _seconds < 1.0:
		return
	_seconds -= 1.0
	var day := GameState.last_daily_reset
	common_actions.tick_day()
	var born := GameState.process_breeding()
	var cured := GameState.process_treatments()
	var reward := GameState.process_dispatches()
	var letters := GameState.deliver_adoption_mail()
	var visits := GameState.Visits.advance(GameState) if logged_in and GameState.unlocked("event") else 0
	var refills := _refresh_orders() if logged_in else 0
	if visits > 0 and not feature_panel.visible and not _editing:
		show_notice("有新邀请，去「事件」看看吧")
	elif refills > 0 and not feature_panel.visible and not _editing:
		show_notice("有新的家庭发来领养委托")
	if letters:
		show_notice("收到新家的照片，去「事件」看看吧")
	if born and _page != "breed":
		show_notice("小猫出生了，点「繁育」查看它的模样")
	if cured > 0:
		show_notice("%d 只猫咪已恢复健康" % cured)
	if reward > 0:
		_notices.dispatch = _page != "dispatch"
		show_notice(GameState.last_dispatch_reward)
	if feature_panel.visible:
		if (_page == "breed" and born) or (_page == "dispatch" and reward > 0) or (cured > 0 and _page in ["clinic", "care"]):
			house_actions.open(_page, self)
		elif (reward > 0 or letters > 0 or visits > 0) and _page == "event" and not feature_actions.has_node("VisitBack"):
			common_actions.open("event", self)
		elif _page == "adoption" and (day != GameState.last_daily_reset or born or cured > 0 or reward > 0):
			house_actions.refresh_adoption(day != GameState.last_daily_reset)
		elif day != GameState.last_daily_reset and _page in ["market", "task"]:
			open_action(_page)
		house_actions.tick()
		cafe_actions.tick(self)
		if _page == "return":
			_welcome.tick()
	refresh_ui()

func show_notice(value: String) -> void:
	if not logged_in:
		return
	notice_label.position.y = 24 if feature_panel.visible or _editing else (238 if GameState.guide_active() else 140)
	notice_label.position.x = 124 if not feature_panel.visible and not _editing else 58
	notice_label.size.x = PORTRAIT_VIEWPORT.x - 2 * notice_label.position.x
	notice_label.text = value
	notice_label.show()
	_notice_timer.start(2.0)

func show_fortune_notice(value: String) -> void:
	# Fortune-cat feedback sits in the middle of the play area so it does not
	# compete with the top HUD and scene-switch controls.
	if not logged_in:
		return
	notice_label.position = Vector2(92, 560)
	notice_label.size = Vector2(536, 62)
	notice_label.text = value
	notice_label.show()
	_notice_timer.start(2.0)

func _fetch_panorama(mode: String) -> void:
	if _room_request or _panoramas.has(mode):
		return
	_room_request = HTTPRequest.new()
	_room_request.timeout = 40.0
	_room_request.body_size_limit = 8 * 1024 * 1024
	add_child(_room_request)
	_room_request.request_completed.connect(_on_panorama.bind(mode))
	if _room_request.request(_room_urls[mode]) != OK:
		_on_panorama(-1, 0, [], PackedByteArray(), mode)

func _on_panorama(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray, mode: String) -> void:
	_room_request.queue_free()
	_room_request = null
	var image := WebArt.decode(result, code, bytes, [Vector2i(2816, 1584), Vector2i(2304, 1296)], true)
	if image:
		_panoramas[mode] = ImageTexture.create_from_image(image)
	if _pending_room != mode:
		return
	var action := _pending_action
	_pending_action = ""
	_enter.text = "进入猫咖"
	_enter.disabled = false
	if _panoramas.has(mode):
		_go_to_room(mode, action)
	else:
		_cancel_room_switch()
		if logged_in:
			show_notice("猫舍未加载，请再次点击")
		else:
			_enter.text = "重新进入"

func open_house_action(key: String) -> void:
	if not _can_open(key):
		return
	if scene_mode == "house":
		open_action(key)
	else:
		_go_to_room("house", key)

func _go_to_room(mode: String, action := "") -> void:
	if not _room_urls.is_empty() and not _panoramas.has(mode):
		_pending_room = mode
		_pending_action = action
		if logged_in:
			show_notice("正在准备猫舍…")
		else:
			_enter.text = "加载中…"
			_enter.disabled = true
		_fetch_panorama(mode)
		if mode == "house":
			house_actions.prepare_market_art()
		return
	if mode == "house" and _pending_room != mode and not _room_urls.is_empty():
		house_actions.prepare_market_art()
	logged_in = true
	switch_scene(mode)
	if action.is_empty():
		_show_return()
	else:
		open_action(action)

func switch_scene(mode: String) -> void:
	if mode not in SceneHUD.RIGHT:
		return
	_cancel_room_switch()
	if is_instance_valid(cat_roster):
		cat_roster.hide()
	if _editing:
		_end_decor(false)
	scene_mode = mode
	_reset_input()
	_page = ""
	feature_panel.hide()
	notice_label.hide()
	art_scene.texture = _panoramas[mode] if _panoramas.has(mode) else load(art_assets.cafe if mode == "cafe" else art_assets.cattery)
	art_scene.position = (PORTRAIT_VIEWPORT - PANORAMA_VIEW_SIZE) * .5
	art_scene.scale = Vector2.ONE
	art_zoom = 1.0
	editor.setup(mode, GameState.room_layouts[mode])
	refresh_ui()

func refresh_ui() -> void:
	if not is_instance_valid(login_panel):
		return
	login_panel.visible = not logged_in
	art_background.visible = not logged_in
	art_scene.visible = logged_in
	top_hud.visible = logged_in and not _editing
	if not logged_in:
		return
	room_cats.visible = not _editing
	if not _editing:
		room_cats.refresh(scene_mode, editor.furnishings())
	var total_attraction := cafe_service.total_attraction() if scene_mode == "cafe" else 0.0
	var expansion_cost := cafe_service.expansion_cost() if scene_mode == "cafe" else GameState.house_upgrade_cost()
	_notices.breed = GameState.birth_unread or GameState.basket_ready()
	top_hud.set_preference(cafe_service.preference(), cafe_service.clock, scene_mode)
	top_hud.refresh(scene_mode, house_actions.care_count(), house_actions.market_free(), common_actions.task_ready(),
		_notices, total_attraction, expansion_cost)
	if is_instance_valid(cat_roster) and cat_roster.visible:
		cat_roster.refresh()
	var rank := GameState.manager_level()
	if _last_rank == 0:
		_last_rank = rank
	if rank > _last_rank and not _editing and not feature_panel.visible and not (is_instance_valid(cat_roster) and cat_roster.visible):
		var unlocks := PackedStringArray()
		for i in range(_last_rank + 1, mini(rank + 1, SceneHUD.Guide.FEATURES.size())):
			unlocks.append(SceneHUD.Guide.FEATURES[i])
		var note := "店长升到 %d 级" % rank
		if not unlocks.is_empty():
			note += "  ·  " + ("解锁 " + "、".join(unlocks) if unlocks.size() <= 2 else "已解锁 %d 组功能" % unlocks.size())
		_last_rank = rank
		show_notice(note)

func _can_open(key: String) -> bool:
	if GameState.unlocked(key):
		return true
	show_notice("店长 %d 级解锁%s" % [GameState.Manager.required(key), SceneHUD.LABELS.get(key, "")])
	return false

func _follow_guide(step: Dictionary) -> void:
	if not logged_in or _editing or feature_panel.visible:
		return
	# Remember page recommendations per save. This keeps the guide focused on
	# one new system at a time while allowing the player to revisit any page.
	# Some recommendations share a button action but represent a separate
	# chapter (for example the post-birth cat review). Persist the explicit
	# guide key when present so each chapter is shown once.
	var guide_action := str(step.get("guide_key", step.get("action", "")))
	var guide_key := str(step.get("guide_key", guide_action))
	if guide_key not in ["", "skip", "done", "feed", "play", "income", "shift", "care", "house", "clean", "clinic", "decor", "dispatch"]:
		GameState.mark_guide(guide_key)
	match step.action:
		"skip":
			show_notice("已跳过引导，可点左上角店长头像重新开启")
		"done":
			GameState.set_guide(false)
			if GameState.rescue_story_step() == 0 and GameState.start_rescue_story():
				_open_rescue_story()
			else:
				open_action("manager")
		"feed", "play":
			_open_cat_menu()
			cat_roster.follow_guide(int(step.id))
		"cats":
			_open_cat_menu()
		"care", "house", "clean", "clinic", "decor", "market", "competition":
			open_house_action(step.action)
		"health":
			common_actions.open_shop(self, "health")
		"dispatch":
			if guide_key == "dispatch_history":
				if scene_mode == "house":
					house_actions.show_history(self)
				else:
					_go_to_room("house", "dispatch_history")
			else:
				open_house_action(step.action)
		"income", "shift", "cafe", "menu", "promo", "report":
			if scene_mode != "cafe":
				_go_to_room("cafe", step.action)
			else:
				open_action(step.action)
		_:
			open_action(step.action, step)

func _rescue_story_card(cat: Dictionary, stage: int) -> void:
	var card := Control.new()
	card.name = "RescueCatCard"
	card.custom_minimum_size = Vector2(0, 260)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feature_actions.add_child(card)
	top_hud.plate(card, Rect2(0, 0, 578, 260), "f7ead2", 32)
	var portrait := CatRosterScript.portrait_for(cat)
	var art := top_hud.image(card, portrait, Rect2(26, 20, 212, 212))
	if stage < 3:
		art.self_modulate = Color("867a7a")
	else:
		art.self_modulate = Color.WHITE
	if stage >= 4:
		top_hud.image(card, Flat.icon("shine"), Rect2(173, 20, 48, 48))
	var name := "小灰团" if stage < 5 else "小灰团 · 已加入"
	top_hud.text(card, name, Rect2(255, 28, 292, 42), 29, "385b50").horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var appearance := "脏兮兮的流浪猫" if stage < 2 else ("洗干净后，眼睛亮了起来" if stage < 4 else "被照顾得漂漂亮亮")
	top_hud.text(card, appearance, Rect2(255, 81, 292, 70), 22, Flat.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top_hud.text(card, "健康 %d    饱腹 %d    心情 %d" % [cat.health, cat.satiety, cat.mood],
		Rect2(255, 173, 292, 38), 19, "765238").horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

func _open_rescue_story() -> void:
	var stage := GameState.rescue_story_step()
	var cat := GameState.rescue_story_cat()
	if cat.is_empty() or stage >= 5:
		return
	var title := "雨棚下的小猫"
	var dialogue := ""
	var action := ""
	match stage:
		1:
			dialogue = "打烊回家的路上，你在后门的纸箱里听见了细小的叫声。\n一只脏兮兮的小猫缩在角落，看到你就把自己藏得更深。"
			action = "把它抱回猫舍"
		2:
			dialogue = "它身上沾满了灰，耳朵尖还有一点泥。\n你耐心地擦掉脏污，它没有再躲开，终于抬头看了你一眼。"
			action = "继续照顾它"
		3:
			dialogue = "小猫闻到了猫粮的香味，小心翼翼地吃下第一口。\n吃饱以后，它把尾巴轻轻地绕到了你的手腕上。"
			action = "陪它玩一会儿"
		4:
			dialogue = "逗猫棒在地板上划过一道弧线，小猫终于追了上来。\n它的毛发变得柔顺，眼睛也亮得像两颗小灯。"
			action = "让它成为我的猫"
		_:
			return
	panel_start("rescue_story", title, dialogue)
	_rescue_story_card(cat, stage)
	var button := add_feature_button(action, _advance_rescue_story, false, "heart_note", Flat.MINT)
	button.name = "RescueStoryNext"
	if stage == 4:
		button.text = "带它认识猫舍的大家"
		button.icon = Flat.icon("cats")

func _advance_rescue_story() -> void:
	if not GameState.advance_rescue_story():
		show_notice("猫舍暂时没有空位，先整理一间小窝吧")
		return
	var stage := GameState.rescue_story_step()
	if stage >= 5:
		_close_page()
		show_notice("小灰团加入了你的猫咪池  ·  吸引力提升")
		return
	_open_rescue_story()

# Only offer navigation here. Collecting income, spending stock, saving
# furniture and sending cats still require their own explicit taps.
func add_guide_link(actions: Array) -> void:
	var step := SceneHUD.Guide.next(scene_mode)
	if step.get("action", "") not in actions:
		return
	var link := add_feature_button(step.title + "    ›", _guide_from_page.bind(step), false, step.icon, Flat.MINT)
	link.name = "GuideNext"

func _guide_from_page(step: Dictionary) -> void:
	if not GameState.guide_active():
		return
	_close_page()
	# A birth can happen while a panel is open. Keep the displayed link
	# stable and pick up the basket before resuming the unfinished step.
	_follow_guide(SceneHUD.Guide.next(scene_mode) if GameState.birth_unread else step)

func _cancel_room_switch() -> void:
	_pending_room = ""
	_pending_action = ""

func logout() -> void:
	GameState.save_game()
	logged_in = false
	for field in login_panel.find_children("*", "LineEdit", true, false):
		field.clear()
	switch_scene("cafe")

func open_action(key: String, context: Dictionary = {}) -> void:
	if not logged_in or _editing or is_instance_valid(_name_dialog) or (is_instance_valid(cat_roster) and cat_roster.visible):
		return
	if not _can_open(key):
		return
	# Visiting a page manually counts as experiencing that chapter too. The
	# guide then advances instead of asking the player to open the same page a
	# second time. Explicit sub-chapters such as dispatch reports are still
	# tracked separately by _follow_guide.
	if GameState.guide_active() and key in ["shop", "task", "album", "event", "market", "menu", "promo", "adoption", "report", "cats"]:
		GameState.mark_guide(key)
	# Opening another action cancels a pending switch, never the download.
	_cancel_room_switch()
	_reset_input()
	notice_label.hide()
	# Furniture layout is shared, even though the shortcuts differ by room.
	if key != "decor" and key in SceneHUD.RIGHT.house + SceneHUD.MANAGEMENT.house and scene_mode != "house":
		return
	if key != "decor" and key in SceneHUD.RIGHT.cafe + SceneHUD.MANAGEMENT.cafe and scene_mode != "cafe":
		return
	if key in _notices:
		_notices[key] = false
	if key == "report" and GameState.cafe_operation.get("report_unread", false):
		GameState.cafe_operation.report_unread = false
		GameState.save_game()
	if key == "adoption" and GameState.adoptions.get("unread", false):
		GameState.adoptions.unread = false
		GameState.save_game()
	match key:
		"switch":
			_go_to_room("house" if scene_mode == "cafe" else "cafe")
		"cats":
			_open_cat_menu()
		"income":
			if scene_mode == "cafe":
				var amount := GameState.collect_income()
				show_notice("已收取 %d 金币" % amount if amount else "等客人结账后再来收取吧")
		"tap":
			if scene_mode == "cafe":
				var tap := GameState.tap_cafe_for_coins()
				if bool(tap.get("ok", false)):
					show_notice("招呼客人  +%d 金币    今日 %d/%d" % [int(tap.amount), int(tap.count), int(tap.limit)])
				else:
					match str(tap.get("reason", "")):
						"limit": show_notice("今天已经招呼满了，明天再来吧")
						"cooldown": show_notice("客人正在进店，稍等一下")
						_: show_notice("现在还不能招呼客人")
		"care", "breed", "clinic", "market", "clean", "dispatch", "dispatch_history", "house", "adoption", "competition":
			if key == "dispatch_history":
				house_actions.show_history(self)
			elif scene_mode == "house" or key in ["breed", "adoption"]:
				house_actions.open(key, self, context)
		"shift", "menu", "promo", "report", "cafe":
			cafe_actions.open(key, self)
		"task", "shop", "manager", "event", "album", "bag", "decor":
			common_actions.open(key, self)
	refresh_ui()

func _open_cat_menu() -> void:
	_cancel_room_switch()
	if not is_instance_valid(cat_roster):
		cat_roster = CatRosterScript.new()
		hud.add_child(cat_roster)
		cat_roster.hidden.connect(refresh_ui.call_deferred)
		cat_roster.profile_closed.connect(_cat_profile_closed)
		cat_roster.guide_chosen.connect(_follow_guide)
		cat_roster.rename_requested.connect(open_rename)
		cat_roster.care_changed.connect(refresh_ui)
		cat_roster.care_changed.connect(func():
			if _page == "care":
				house_actions.open("care", self)
			elif _page == "event":
				common_actions.open("event", self)
			elif _page == "breed" and GameState.last_kitten_id < 0:
				house_actions.open("breed", self))
	_reset_input()
	cat_roster.show_list()

func open_rename(cat_id := -1) -> void:
	if not logged_in or is_instance_valid(_name_dialog) or cafe_service.settling_offline:
		return
	var is_manager := cat_id == -1
	var record := GameState.manager if is_manager else GameState.get_cat(cat_id)
	if record.is_empty():
		return
	notice_label.hide()
	if not is_manager:
		cat_roster.set_process_input(false)
	_name_dialog = NameDialog.new()
	hud.add_child(_name_dialog)
	_name_dialog.closed.connect(_rename_closed.bind(is_manager))
	var portrait := Flat.icon("manager") if is_manager else CatRosterScript.portrait_for(record)
	var save := GameState.rename_manager
	if not is_manager:
		save = func(value: String) -> bool: return GameState.rename_cat(cat_id, value)
	_name_dialog.open(top_hud, "店长" if is_manager else "猫咪", record.name, portrait, save)

func _rename_closed(value: String, is_manager: bool) -> void:
	_name_dialog = null
	if not is_manager:
		cat_roster.set_process_input(true)
	if value.is_empty():
		return
	Flat.prepare_name_glyphs(value)
	if is_manager:
		common_actions.open("manager", self)
		refresh_ui()
	else:
		cat_roster.care_changed.emit()
	show_notice("已改名为「%s」" % value)

func open_cat_profile(id: int, show_bond := false) -> void:
	# The roster is also used from the standalone "我的猫咪" entry.  Only
	# records opened from the cafe shift sheet should return to that sheet.
	_cat_profile_return_page = "shift" if _page == "shift" else ""
	_open_cat_menu()
	cat_roster.show_profile(id, show_bond)

func _cat_profile_closed() -> void:
	if _cat_profile_return_page != "shift":
		return
	_cat_profile_return_page = ""
	# open_action deliberately ignores requests while the roster is visible.
	# Hide it first, then rebuild the exact shift page that opened the record.
	cat_roster.hide()
	cafe_actions.open("shift", self)
	refresh_ui()

func _return_to_management() -> void:
	open_action(scene_mode)

func _build_panel() -> void:
	feature_panel.name = "FeaturePanel"
	feature_panel.size = PORTRAIT_VIEWPORT
	feature_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.add_child(feature_panel)
	var shade := ColorRect.new()
	shade.color = Color("28252591")
	top_hud.place(feature_panel, shade, Rect2(Vector2.ZERO, PORTRAIT_VIEWPORT))
	top_hud.place(feature_panel, _sheet, Rect2(30, 0, 660, 1100))
	_frame.add_theme_stylebox_override("panel", Flat.box(Flat.PAPER, 42))
	top_hud.place(_sheet, _frame, Rect2(0, 0, 660, 1100))
	_header = top_hud.image(_sheet, null, Rect2(0, 0, 660, 160))
	feature_title = top_hud.text(_sheet, "", Rect2(152, 39, 356, 73), 41)
	feature_title.add_theme_font_override("font", Flat.display_font())
	top_hud.place(_sheet, _feature_icon, Rect2(36, 30, 106, 106))
	_back_management = top_hud.button(_sheet, "BackToManagement", Rect2(8, 20, 145, 101), _return_to_management)
	top_hud.plate(_back_management, Rect2(10, 21, 119, 60), Flat.PAPER, 30)
	top_hud.image(_back_management, Flat.icon("back"), Rect2(17, 29, 45, 45))
	top_hud.text(_back_management, "管理", Rect2(60, 22, 58, 58), 22)
	var close := top_hud.button(_sheet, "CloseFeature", Rect2(574, 1, 85, 88), _close_page)
	top_hud.plate(close, Rect2(15, 16, 56, 56), Flat.PAPER, 28)
	top_hud.image(close, Flat.icon("close"), Rect2(20, 21, 46, 46))
	feature_body = top_hud.text(_sheet, "", Rect2(35, 153, 590, 70), 23, Flat.MUTED)
	feature_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feature_body.clip_text = false
	feature_body.add_theme_constant_override("line_spacing", 4)
	top_hud.place(_sheet, feature_tabs, Rect2(41, 225, 578, 155))
	_scroll.name = "Options"
	_scroll.position = Vector2(33, 237)
	_scroll.size = Vector2(594, 200)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 10
	var bar := _scroll.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll", Flat.box("00000000", 5))
	for style in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var grip := Flat.box("d9ceba", 4)
		grip.content_margin_left = 7
		bar.add_theme_stylebox_override(style, grip)
	_sheet.add_child(_scroll)
	feature_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feature_actions.add_theme_constant_override("separation", 14)
	_scroll.add_child(feature_actions)
	feature_actions.minimum_size_changed.connect(_fit_sheet)
	feature_body.minimum_size_changed.connect(_fit_sheet)
	feature_panel.hide()

func panel_start(key: String, title: String, description: String) -> void:
	_cancel_room_switch()
	for group in [feature_tabs, feature_actions]:
		for child in group.get_children():
			group.remove_child(child)
			child.queue_free()
	_page = key
	var kind := 0
	if key in ["shift", "cafe", "return"] or key in SceneHUD.MANAGEMENT.cafe:
		kind = 1
	elif key in ["breed", "care", "clinic", "adoption"]:
		kind = 2
	elif key in ["shop", "market", "bag", "decor"]:
		kind = 3
	_header.texture = Flat.banner(kind)
	feature_title.text = title
	feature_title.add_theme_font_size_override("font_size", 42 if title.length() <= 5 else 35)
	feature_body.text = description
	for child in _feature_icon.get_children():
		_feature_icon.remove_child(child)
		child.queue_free()
	_back_management.visible = key in SceneHUD.MANAGEMENT[scene_mode]
	_feature_icon.visible = not _back_management.visible
	if key in ["return", "rescue_story"]:
		top_hud.image(_feature_icon, Flat.icon("report" if key == "return" else "heart_note"), Rect2(0, 0, 106, 106))
	elif _feature_icon.visible:
		top_hud.panel_icon(_feature_icon, key, Rect2(0, 0, 106, 106))
	_scroll.scroll_vertical = 0
	feature_panel.show()
	_fit_sheet.call_deferred()

func _fit_sheet() -> void:
	if not feature_panel.visible:
		return
	# Catalog, filters and quantity previews share one stationary sheet.
	var shop := _page in ["shop", "market", "bag"]
	var intro := 48.0 if shop else maxf(48, feature_body.get_combined_minimum_size().y)
	feature_body.size.y = intro
	var gap := 0 if feature_actions.get_child_count() == 0 else 24
	var y := 153 + intro + gap
	if shop:
		y = feature_tabs.position.y
		if feature_tabs.get_child_count() > 0:
			y += feature_tabs.size.y + 14
	var height := 1100 - y if shop else clampf(feature_actions.get_combined_minimum_size().y + 3, 0, 1100 - y)
	_scroll.position.y = y
	_scroll.size.y = height
	_frame.size.y = y + height + 37
	_sheet.position.y = floorf((PORTRAIT_VIEWPORT.y - _frame.size.y) * .5)

func panel_line(value: String) -> Label:
	var line := top_hud.text(feature_actions, value, Rect2(), 23, Flat.MUTED)
	line.custom_minimum_size = Vector2(0, 55)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.clip_text = false
	line.add_theme_constant_override("line_spacing", 5)
	return line

func empty_note(value: String, glyph: String) -> void:
	var art := TextureRect.new()
	art.texture = Flat.icon(glyph)
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.custom_minimum_size = Vector2(0, 94)
	feature_actions.add_child(art)
	panel_line(value)

func meter(value: String, current: int, target: int, glyph: String) -> Control:
	var row := Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(0, 97)
	feature_actions.add_child(row)
	top_hud.image(row, Flat.icon(glyph), Rect2(5, 18, 68, 68))
	if not value.is_empty():
		var label := top_hud.text(row, value, Rect2(92, 6, 486, 51), 23, Flat.INK)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var progress := ProgressBar.new()
	progress.show_percentage = false
	progress.max_value = target
	progress.value = current
	progress.add_theme_stylebox_override("background", Flat.box("e9dfcb", 9))
	progress.add_theme_stylebox_override("fill", Flat.box("69b59e" if current >= target else "f4b736", 9))
	top_hud.place(row, progress, Rect2(92, 64, 466, 17))
	return row

func add_feature_button(value: String, callback: Callable, disabled := false,
		glyph := "", fill := Flat.SOFT, portrait := "") -> Button:
	var item := Button.new()
	item.text = value
	item.disabled = disabled
	# A swipe starting on a list action must reach its ScrollContainer.
	item.mouse_filter = Control.MOUSE_FILTER_PASS
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.custom_minimum_size = Vector2(0, 82)
	item.pressed.connect(callback)
	Flat.skin(item, fill, 24, 32)
	var texture: Texture2D
	if not portrait.is_empty():
		texture = CatRosterScript.portrait_id(int(portrait))
	elif not glyph.is_empty():
		texture = Flat.icon(glyph)
	if texture:
		item.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		item.icon = texture
		item.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.expand_icon = true
		item.add_theme_constant_override("icon_max_width", 74 if portrait else 58)
		item.add_theme_constant_override("h_separation", 14)
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if portrait:
			item.custom_minimum_size.y = 99
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var style: StyleBox = item.get_theme_stylebox(state)
		style.content_margin_left = 20
		style.content_margin_right = 20
		style.content_margin_top = 10
		style.content_margin_bottom = 10
	feature_actions.add_child(item)
	return item

func _close_page() -> void:
	_cancel_room_switch()
	_page = ""
	feature_panel.hide()
	notice_label.hide()
	refresh_ui()

func _build_toolbar() -> void:
	_tools.name = "DecorationTools"
	top_hud.place(hud, _tools, Rect2(0, 0, 720, 1280))
	_tools.hide()
	var selection := top_hud.text(_tools, "", Rect2(171, 24, 378, 62), 24, Flat.PAPER)
	selection.name = "Direction"
	selection.add_theme_stylebox_override("normal", Flat.box("39584ff5", 31))
	var names := ["取消", "旋转", "收起家具", "保存布局"]
	var callbacks := [_end_decor.bind(false), editor.rotate_selected, editor.remove_selected, _end_decor.bind(true)]
	for i in names.size():
		var action := top_hud.button(_tools, ["Cancel", "Rotate", "Remove", "Save"][i], Rect2(18+i*174, 107, 162, 84), callbacks[i])
		Flat.skin(action, [Flat.PAPER, Flat.YELLOW, "ffcfbb", Flat.MINT][i], 25, 42)
		action.text = names[i]
		if action.name == "Rotate":
			action.draw.connect(func():
				var color := action.get_theme_color("font_disabled_color" if action.disabled else "font_color")
				action.draw_arc(Vector2(42, 42), 13, -.25 * PI, 1.46 * PI, 30, color, 3.5, true)
				action.draw_polyline(PackedVector2Array([Vector2(46, 39), Vector2(53, 32), Vector2(54, 43)]), color, 3.5, true))
			action.alignment = HORIZONTAL_ALIGNMENT_RIGHT
			for state in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
				action.get_theme_stylebox(state).content_margin_right = 36
	var tray := Panel.new()
	tray.name = "Tray"
	tray.add_theme_stylebox_override("panel", Flat.box("fffaf0fa", 40))
	top_hud.place(_tools, tray, Rect2(10, 1078, 700, 197))
	tray.mouse_filter = Control.MOUSE_FILTER_STOP

func _update_decor_selection(kind: String, angle: int) -> void:
	var selected := not kind.is_empty()
	_tools.get_node("Rotate").disabled = not selected
	_tools.get_node("Remove").disabled = not selected
	var label := _tools.get_node("Direction") as Label
	label.visible = selected
	if selected:
		notice_label.hide()
		var facing: String = ["正面", "朝右", "背面", "朝左"][angle / 90]
		label.text = "%s  ·  %s  %d°" % [CommonActions.NAMES[kind], facing, angle]

func begin_decor() -> void:
	if not _can_open("decor"):
		return
	_close_page()
	_reset_input()
	_editing = true
	room_cats.hide()
	_tools.show()
	top_hud.hide()
	var tray := _tools.get_node("Tray")
	for child in tray.get_children():
		tray.remove_child(child)
		child.queue_free()
	editor.begin_edit()
	var index := 0
	for key in RoomEditor.ROOMS[scene_mode]:
		var owned := int(GameState.furniture_counts.get(key, 0)) > 0
		var action := top_hud.button(tray, key, Rect2(13 + index*226, 5, 218, 184), editor.select_item.bind(key))
		action.disabled = not owned
		var sprite := top_hud.image(action, load("res://assets/ui/room_furniture/%s.png" % key), Rect2(39, 0, 140, 140))
		sprite.self_modulate = Color.WHITE if owned else Color("77716b80")
		top_hud.text(action, "", Rect2(0, 136, 218, 38), 22).name = "Count"
		_update_tray_count(key)
		index += 1
	if editor.adjusted:
		show_notice("已为通道调整家具，确认后可保存布局")
	else:
		show_notice("虚线是客人通道，请留空" if scene_mode == "cafe" else "点选家具后可拖动或旋转，绿色格子可以摆放")

func _update_tray_count(key: String) -> void:
	var label := _tools.get_node("Tray/%s/Count" % key) as Label
	var left := editor.remaining(key)
	var state := "未拥有"
	if int(GameState.furniture_counts.get(key, 0)) > 0:
		state = "可放 %d" % left if left else "已摆完"
	label.text = "%s · %s" % [CommonActions.NAMES[key], state]

func _end_decor(save: bool) -> void:
	if editor.active_drag():
		return
	if save and not editor.service_accessible():
		show_notice("请为入口、收银台和客座留出通道")
		return
	var layout := editor.finish_edit(save)
	var before := GameState.manager_xp()
	if save:
		GameState.room_layouts[scene_mode] = layout
		if scene_mode == "house":
			GameState.manager_record("decor")
			if GameState.manager_xp() > before:
				SceneHUD.Guide.first_invitation()
		GameState.save_game()
	_editing = false
	_tools.hide()
	_reset_input()
	refresh_ui()
	var earned := GameState.manager_xp() - before
	if earned > 0:
		show_notice("猫舍布局已保存  ·  +%d 经验  ·  店长 Lv.%d" % [earned, GameState.manager_level()])
	else:
		show_notice("已保存布局" if save else "已取消本次调整")

func _center_item(center: Vector2) -> void:
	art_scene.position = PORTRAIT_VIEWPORT * .5 - center * art_zoom
	_clamp_scene()

func _reset_input() -> void:
	_pointers.clear()
	_panning = false
	_cat_pointer = -1
	_fortune_pointer = -1
	_cat_mouse = false
	room_cats.cancel_cat_press()

func _art_scene_input(event: InputEvent) -> void:
	if not logged_in or feature_panel.visible or editor.active_drag() or (is_instance_valid(cat_roster) and cat_roster.visible):
		_reset_input()
		return
	# The panorama moves beneath the pointer. Convert its local coordinates back
	# to viewport space before comparing two successive touch events.
	if event is InputEventScreenTouch:
		if event.pressed:
			if _pointers.is_empty() and _cat_pointer < 0 and _fortune_pointer < 0 and room_cats.press_fortune(event.position):
				_fortune_pointer = event.index
			elif _pointers.is_empty() and _cat_pointer < 0 and room_cats.press_cat(event.position):
				_cat_pointer = event.index
			elif _cat_pointer < 0:
				_pointers[event.index] = art_scene.get_global_transform() * event.position
		else:
			if _fortune_pointer == event.index:
				_fortune_pointer = -1
				return
			if _cat_pointer == event.index:
				room_cats.release_cat(event.position)
				_cat_pointer = -1
				return
			_pointers.erase(event.index)
	elif event is InputEventScreenDrag and _pointers.has(event.index):
		var point: Vector2 = art_scene.get_global_transform() * event.position
		var previous: Vector2 = _pointers[event.index]
		_pointers[event.index] = point
		if _pointers.size() == 2:
			var fixed: Vector2 = _pointers.values()[0 if _pointers.keys()[1] == event.index else 1]
			var ratio := point.distance_to(fixed) / maxf(1.0, previous.distance_to(fixed))
			_zoom_at(art_zoom * ratio, fixed)
		elif _pointers.size() == 1:
			_pan(point - previous)
	elif event is InputEventScreenDrag and _cat_pointer == event.index:
		room_cats.drag_cat(event.position)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION and _pointers.is_empty():
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					if room_cats.press_fortune(event.position):
						_fortune_pointer = 0
						_cat_mouse = false
						_panning = false
					else:
						_cat_mouse = room_cats.press_cat(event.position)
						_panning = not _cat_mouse
				else:
					if _fortune_pointer == 0:
						_fortune_pointer = -1
						_panning = false
						return
					if _cat_mouse:
						room_cats.release_cat(event.position)
					_cat_mouse = false
					_panning = false
			elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				_zoom_at(art_zoom + (.08 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -.08), event.global_position)
		elif event is InputEventMouseMotion:
			if _cat_mouse:
				room_cats.drag_cat(event.position)
			elif _panning:
				_pan(event.relative * art_zoom)

func _pan(amount: Vector2) -> void:
	art_scene.position += amount
	_clamp_scene()

func _zoom_at(target: float, anchor: Vector2) -> void:
	var next := clampf(target, 1.0, 1.35)
	art_scene.position = anchor - (anchor - art_scene.position) * (next / art_zoom)
	art_zoom = next
	art_scene.scale = Vector2.ONE * next
	_clamp_scene()

func _clamp_scene() -> void:
	art_scene.position = art_scene.position.clamp(PORTRAIT_VIEWPORT - art_scene.size * art_zoom, Vector2.ZERO)

func _unhandled_key_input(event: InputEvent) -> void:
	if not logged_in or cafe_service.settling_offline or not event.is_action_pressed("ui_cancel"):
		return
	if _editing:
		_end_decor(false)
	elif feature_panel.visible and _page in SceneHUD.MANAGEMENT[scene_mode]:
		_return_to_management()
	elif feature_panel.visible and _page == "event" and feature_actions.has_node("VisitBack"):
		open_action("event")
	elif feature_panel.visible and _page == "shop" and feature_actions.has_node("BackToShop"):
		feature_actions.get_node("BackToShop").pressed.emit()
	elif feature_panel.visible and _page == "market" and feature_actions.has_node("BackToMarket"):
		feature_actions.get_node("BackToMarket").pressed.emit()
	elif feature_panel.visible:
		_close_page()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_reset_input()
		if is_node_ready() and logged_in and not cafe_service.settling_offline:
			GameState.save_game()
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and not cafe_service.settling_offline:
		GameState.save_game()

func build_art_scene() -> void:
	art_root = Control.new()
	art_root.name = "ArtScene"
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
	art_background.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
	art_scene.mouse_filter = Control.MOUSE_FILTER_PASS
	art_root.add_child(art_scene)
	art_scene.gui_input.connect(_art_scene_input)
	login_panel = PanelContainer.new()
	login_panel.name = "Welcome"
	login_panel.size = PORTRAIT_VIEWPORT
	login_panel.z_index = 60
	login_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	hud.add_child(login_panel)
	var cover := Control.new()
	login_panel.add_child(cover)
	top_hud.image(cover, preload("res://assets/ui/flat_hud/logo.png"), Rect2(65, 68, 590, 248))
	var title := top_hud.text(cover, "猫咪小屋", Rect2(166, 170, 388, 84), 64)
	title.add_theme_font_override("font", Flat.display_font())
	var web := OS.has_feature("web")
	var y := 888 if web else 720
	top_hud.plate(cover, Rect2(83, y, 554, 1144 - y), "fffaf0f5", 56)
	if not web:
		for i in 2:
			var entry := LineEdit.new()
			entry.placeholder_text = "账号 / 手机号" if i == 0 else "密码"
			entry.secret = i == 1
			entry.add_theme_font_override("font", Flat.font())
			entry.add_theme_font_size_override("font_size", 24)
			entry.add_theme_color_override("font_color", Color(Flat.INK))
			entry.add_theme_color_override("font_placeholder_color", Color(Flat.MUTED))
			entry.add_theme_color_override("caret_color", Color(Flat.INK))
			for state in ["normal", "focus"]:
				var style := Flat.box(Flat.SOFT, 32, "75aa98", 3 if state == "focus" else 0)
				style.content_margin_left = 25
				style.content_margin_right = 25
				entry.add_theme_stylebox_override(state, style)
			top_hud.place(cover, entry, Rect2(132, 754 + 88 * i, 456, 73))
			entry.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		top_hud.text(cover, "欢迎回到你的温暖猫咖", Rect2(120, 901, 480, 55), 23, Flat.MUTED)
	var enter := top_hud.button(cover, "EnterCafe", Rect2(132, 957, 456, 98), _go_to_room.bind("cafe"))
	_enter = enter
	Flat.skin(enter, Flat.YELLOW, 35, 49)
	enter.text = "进入猫咖"
	top_hud.image(enter, Flat.icon("to_cafe"), Rect2(61, 16, 70, 70))
	top_hud.image(enter, Flat.icon("next"), Rect2(355, 26, 46, 46))
	top_hud.text(cover, "本机存档    ·    自动保存", Rect2(106, 1065, 508, 54), 22, Flat.MUTED)
	art_scene.visible = false
