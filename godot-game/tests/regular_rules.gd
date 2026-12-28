extends RefCounted
## Called only from the isolated cafe acceptance runner.

const State = preload("res://scripts/game_state.gd")
const Service = preload("res://scripts/cafe_service.gd")
const Regulars = preload("res://scripts/cafe_regulars.gd")

static func _letter(state: Node, service: RefCounted) -> Dictionary:
	for _tick in 150:
		service.tick(5)
		if not state.events.is_empty() and state.events.front().status == "待处理":
			return state.events.front()
	return {}

static func run(check: Callable) -> void:
	var state := State.new()
	var cat := state.make_cat(2, "团子", "布偶", "良好", 2, "擅长猫咖")
	cat.odd_eyes = true
	state.cats.append(cat)
	state.put_at_cafe(2, 0)
	state.last_saved_at = 100000
	var service := Service.new(state)
	var report := service.start(101000)
	var before: Array = state.events.duplicate(true)
	service.stories_enabled = false
	service.tick(300)
	check.call(state.cafe_pending > 0 and report.letters == 1 and before.size() == 1 and before == state.events,
		"offline guests can send one invitation and the title screen preserves it")
	service.stories_enabled = true
	var item := _letter(state, service)
	check.call(not item.is_empty() and item.cat_id == 2 and item.description.contains("眼睛") and cat.regular.met >= 3,
		"an on-shift host's actual paid visits introduce a regular who notices its eyes")
	if item.is_empty():
		state.free()
		return
	service.tick(300)
	check.call(state.events.size() == 1, "the same invitation is never queued twice")
	var id := int(item.id)
	state.add_event("街角花店", "邀请", 50)
	check.call(state.events.front().id != id and state.resolve_event(state.events.front().id, false), "two notes cannot collide")
	state.save_game()
	state.load_game()
	cat = state.get_cat(2)
	var manager_xp := state.manager_xp()
	check.call(state.resolve_event(id) and not state.resolve_event(id) and cat.bond == 4 and Regulars.profile(cat).contains(item.guest),
		"accepting after reload preserves the visitor and grants bond exactly once")
	check.call(state.manager_xp() == manager_xp + 5, "A regular letter credits the manager once")
	service = Service.new(state)
	service.start(state.cafe_operation.last_settled_at)
	var old_tips := int(service.totals.tips)
	for step in range(1, Regulars.FINISHED):
		item = _letter(state, service)
		check.call(not item.is_empty() and item.step == step and item.guest == cat.regular.name and cat.regular.visits == step,
			"the same guest pays after a successful requested interaction at chapter %d" % step)
		if item.is_empty():
			state.free()
			return
		if step == 3:
			var satiety := int(cat.satiety)
			cat.satiety = 1
			check.call(not state.resolve_event(item.id) and cat.at_cafe and cat.regular.pending,
				"an unavailable outing never removes a working cat")
			cat.satiety = satiety
		check.call(state.resolve_event(item.id) and not state.resolve_event(item.id), "resolve chapter %d only once" % step)
		if step == 3:
			check.call(cat.dispatching and cat.at_cafe and state.dispatches.size() == 1,
				"the street photo choice starts one real outing without removing the host")
			state.dispatches.front().finish = 0
			state.process_dispatches()
	check.call(cat.regular.tips == 50 and int(service.totals.tips) >= old_tips + 50 and
		int(service.totals.income) == state.cafe_pending and state.toy_uses == 7 and Regulars.profile(cat).contains("花街明信片"),
		"regular tips reconcile to the bill and the outing leaves the right souvenir")
	state.load_game()
	cat = state.get_cat(2)
	var settled := float(state.cafe_operation.last_settled_at)
	var resume := Service.new(state)
	resume.start(settled + 1800)
	check.call(cat.regular.tips > 50 and cat.regular.stage == Regulars.FINISHED and state.events.size() == 7,
		"return visits can tip offline after the story without replaying the letters")
	cat.erase("regular")
	item = _letter(state, resume)
	check.call(not item.is_empty() and state.sell_cat(2) > 0 and item.status == "已离店" and not state.resolve_event(item.id),
		"selling a cat closes its pending invitation")
	state.free()
	_photo_rewards(check)

static func _photo_rewards(check: Callable) -> void:
	var state := State.new()
	state.cafe_level = 5
	state.manager.xp = State.Manager.threshold(60)
	var cat := state.make_cat(1, "奶糖", "英短", "普通", 1, "亲人")
	state.cats.append(cat)
	cat.regular = {"stage": 1, "pending": false, "name": "小夏", "visits": 0, "tips": 0}
	state.cafe_operation.open_seconds = 200
	Regulars.paid(state, cat, {"regular_name": "小夏", "requested_cat": 1}, 200, true)
	var item: Dictionary = state.events.front()
	var cash := state.coins
	check.call(Regulars.photo_reward(item) == 206, "Window photos share the cafe and manager bonus")
	state.cafe_level = 10
	state.manager.xp = State.Manager.threshold(160)
	state.save_game()
	check.call(state.load_game() and state.resolve_event(item.id) and not state.resolve_event(item.id)
		and state.coins == cash + 206, "The window photo pays its original preview once after reloading")
	cat = state.get_cat(1)
	cat.regular.stage = 1
	cat.regular.pending = true
	state.queue_event("窗边合影", "旧邀请", 0, {"kind": "regular", "cat_id": 1, "guest": "小夏", "step": 1})
	item = state.events.front()
	check.call(Regulars.photo_reward(item) == 35 and state.resolve_event(item.id)
		and state.coins == cash + 206 + 35, "An older zero-reward letter keeps its original 35-coin promise")
	state.manager.xp = State.Manager.threshold(5000)
	cash = state.coins
	cat.regular.stage = 1
	Regulars._send(state, cat, 300)
	item = state.events.front()
	check.call(Regulars.photo_reward(item) == 5640 and state.resolve_event(item.id, false)
		and state.coins == cash, "Choosing bond instead of a late photo does not pay the fee")
	cat.regular.stage = 3
	Regulars._send(state, cat, 400)
	item = state.events.front()
	var amount := int(state.dispatch_quote(cat, Regulars.STREET).reward) + 9669
	check.call(item.reward == 9669 and Regulars.outing_quote(state, cat, item).begins_with("%d 金币" % amount)
		and state.resolve_event(item.id) and state.coins == cash and state.dispatches.front().reward == amount,
		"A regular's street photo adds the locked fee to the displayed walk and defers payment")
	check.call(state.load_game() and not state.resolve_event(item.id) and state.dispatches.size() == 1,
		"Reload preserves the outing and cannot issue a duplicate job")
	state.dispatches.front().finish = 0
	check.call(state.process_dispatches() == amount and state.coins == cash + amount and state.process_dispatches() == 0,
		"The actual payout includes the street photo fee once")
	state.free()
