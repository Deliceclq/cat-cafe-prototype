extends RefCounted

signal payment_received(amount: int, tip: int, position: Vector2)
signal customer_completed(customer: Dictionary)
signal regular_letter(cat_name: String)

const Room = preload("res://scripts/cafe_room.gd")
const Care = preload("res://scripts/care.gd")
const Customer = preload("res://scripts/cafe_customer.gd")
const Economy = preload("res://scripts/cafe_economy.gd")
const Preferences = preload("res://scripts/cafe_preferences.gd")
const Regulars = preload("res://scripts/cafe_regulars.gd")
const Tasks = preload("res://scripts/tasks.gd")
const AWAY_LETTER_LIMIT := 3
const MAX_OFFLINE_SECONDS := 43200
const FULL_TRAFFIC_SECONDS := 1800
const MIN_AWAY_TRAFFIC := 0.25
const STEP := .25
const FIRST_ARRIVAL := 1.5
const Progression := preload("res://scripts/progression.gd")
const MAX_LEVEL := Progression.RELEASE_LEVEL
const MENUS := {
	"standard": {"label": "标准菜单", "price": 12, "demand": 1.0, "description": "12 金币 / 单 · 稳定客流"},
	"dessert": {"label": "甜点菜单", "price": 18, "demand": .78, "description": "18 金币 / 单 · 较低客流"},
	"cat_theme": {"label": "猫咪主题", "price": 15, "demand": 1.12, "description": "15 金币 / 单 · 互动评价加成"}
}
const PROMOTIONS := {
	"photo_day": {"label": "拍照日", "cost": 60, "duration": 600, "demand": 1.35, "satisfaction": 2.0},
	"regular_guest": {"label": "常客回馈", "cost": 45, "duration": 600, "demand": 1.2, "satisfaction": 4.0}
}
const STAT_KEYS := ["visitors", "served", "lost", "sales", "tips", "income", "interactions", "fees", "preference_bonus"]
const FATIGUE_PER_VISIT := 12.0
const FEE_PRIORITY_WEIGHT := .015

var store: Node
var customers: Array[Dictionary] = []
var cat_actors: Dictionary = {}
var room
var rng := RandomNumberGenerator.new()
var completed: Array[Dictionary] = []
var clock: float = 0.0
var accumulator: float = 0.0
var arrival_timer: float = FIRST_ARRIVAL
var next_id: int = 1
var started := false
var settling_offline := false
var _away_hosts := {}
var _away_letters := 0
var _away_tips := 0
var _local_offset := 0
var _settlement := {}
var _day_number := -1
var stories_enabled := true
var preferences_enabled := true
var save_timer: float = 0.0
var daily: Dictionary
var totals: Dictionary
var effects: Dictionary

func _init(state: Node = null) -> void:
	store = state if state != null else Engine.get_main_loop().root.get_node("GameState")
	rng.seed = 71031

static func default_operation() -> Dictionary:
	return {
		"is_open": true, "menu": "standard", "promotion": "", "promotion_until": 0.0,
		"satisfaction": 80.0, "last_settled_at": 0.0, "report_unread": false,
		"day": "", "daily": {}, "totals": {}, "last_report": {}, "open_seconds": 0.0,
		"legacy_seats": 0
	}

func _hydrate(now: float) -> void:
	store.reconcile_cafe_slots()
	var operation: Dictionary = store.cafe_operation
	operation.merge(default_operation())
	if not operation["last_report"] is Dictionary:
		operation["last_report"] = {}
	if not MENUS.has(String(operation["menu"])):
		operation["menu"] = "standard"
	if not PROMOTIONS.has(String(operation["promotion"])):
		operation["promotion"] = ""
	for field in ["daily", "totals"]:
		if not operation[field] is Dictionary:
			operation[field] = {}
		for key in STAT_KEYS:
			operation[field][key] = maxi(0, int(operation[field].get(key, 0)))
	daily = operation["daily"]
	if not daily.get("cats") is Dictionary:
		daily["cats"] = {}
	totals = operation["totals"]
	operation["satisfaction"] = clampf(float(operation["satisfaction"]), 0.0, 100.0)
	if float(operation["last_settled_at"]) <= 0.0:
		operation["last_settled_at"] = float(store.last_saved_at) if store.last_saved_at > 0 else now
	_refresh_room()

func start(now: float = -1.0, gradual := false) -> Dictionary:
	if started:
		return {}
	started = true
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	_local_offset = int(Time.get_time_zone_from_system().bias) * 60
	_hydrate(now)
	return _settle(now, gradual)

func resume(now: float, gradual := false) -> Dictionary:
	# Keep the current service and its signal connections on a WebView resume.
	# Only replay time the foreground simulation hasn't already covered.
	if not started or settling_offline or now - clock < 1.0:
		return {}
	return _settle(now, gradual)

func _settle(now: float, gradual: bool) -> Dictionary:
	var previous := minf(now, float(store.cafe_operation["last_settled_at"]))
	var raw_seconds := maxf(0.0, now - previous)
	var credited := minf(raw_seconds, MAX_OFFLINE_SECONDS)
	clock = previous
	_roll_day()
	_settlement = {"before": totals.duplicate(), "satisfaction": float(store.cafe_operation.satisfaction),
		"now": now, "start": previous, "elapsed": raw_seconds, "credited": credited, "remaining": credited}
	for slot in store.breeding.get("return_slots", []):
		if int(slot) >= 0 and float(store.breeding.finish) <= previous + credited:
			_settlement.return_at = maxf(previous, float(store.breeding.finish))
			break
	_away_hosts = {}
	_away_letters = 0
	_away_tips = 0
	_sync_cats()
	settling_offline = true
	if gradual and credited > 300.0 and (not cat_actors.is_empty() or _settlement.has("return_at")):
		return {}
	return advance_settlement()

func settlement_percent() -> int:
	return int(100.0 * (1.0 - _settlement.remaining / _settlement.credited)) if settling_offline else 100

func advance_settlement(budget_usec := 0) -> Dictionary:
	if not settling_offline:
		return {}
	var until := Time.get_ticks_usec() + budget_usec
	while _settlement.remaining > 0.0:
		# Per-cat meal and furniture clocks need identical update points
		# regardless of whether this settlement spans multiple frames.
		var elapsed := float(_settlement.credited) - float(_settlement.remaining)
		var start := float(_settlement.start) + elapsed
		var chunk := minf(_settlement.remaining, 60.0)
		# A parent may be the only host. Split at birth even when the cafe
		# clock was idle, and save the birth together with the final receipt.
		if _settlement.has("return_at"):
			var until_birth := float(_settlement.return_at) - start
			if until_birth <= 0.00001:
				store.process_breeding(float(_settlement.return_at), false)
				_settlement.erase("return_at")
				_sync_cats()
			else:
				chunk = minf(chunk, until_birth)
		if not cat_actors.is_empty() and (store.cafe_operation.is_open or not customers.is_empty()):
			tick(chunk)
		else:
			clock = start + chunk
			accumulator = 0.0
		store.offline_care(floori(elapsed + chunk) - floori(elapsed))
		_settlement.remaining -= chunk
		if budget_usec and _settlement.remaining > 0.0 and Time.get_ticks_usec() >= until:
			return {}
	var now := float(_settlement.now)
	var raw_seconds := float(_settlement.elapsed)
	var credited := float(_settlement.credited)
	var before: Dictionary = _settlement.before
	var satisfaction_before := float(_settlement.satisfaction)
	_settlement.clear()
	settling_offline = false
	clock = now
	accumulator = 0.0
	if float(store.cafe_operation["promotion_until"]) <= clock:
		store.cafe_operation["promotion"] = ""
	_roll_day()
	store.cafe_operation["last_settled_at"] = now
	var report: Dictionary = {}
	if raw_seconds >= 60.0:
		report = {"seconds": int(credited), "away_seconds": int(raw_seconds),
			"reduced_traffic": credited > FULL_TRAFFIC_SECONDS and not cat_actors.is_empty() and store.cafe_operation.is_open,
			"capped": raw_seconds > MAX_OFFLINE_SECONDS, "satisfaction_before": satisfaction_before,
			"satisfaction_after": float(store.cafe_operation["satisfaction"]), "created_at": now}
		for key in STAT_KEYS:
			report[key] = int(totals[key]) - int(before[key])
		report.letters = _away_letters
		report.regular_tips = _away_tips
		var best := {}
		for host in _away_hosts.values():
			if int(host.fees) > int(best.get("fees", -1)):
				best = host
		report.star = best
		store.cafe_operation["last_report"] = report
		# A zero-visitor report must not cover the action needed to reopen the shop.
		store.cafe_operation["report_unread"] = int(report["visitors"]) > 0
	customers.clear()
	cat_actors.clear()
	arrival_timer = FIRST_ARRIVAL
	_sync_cats()
	store.save_game()
	return report

func active_cats() -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	for slot in store.cafe_slots.size():
		var cat: Dictionary = store.cafe_cat_at(slot)
		if not cat.is_empty():
			output.append(cat)
	return output

func suggested_cat() -> Dictionary:
	# Prefer a ready cat, then one who can finish treatment. Never interrupt a job.
	var best := {}
	var best_score := -1.0
	var best_ready := false
	for cat in store.cats:
		if bool(cat.get("at_cafe", false)):
			continue
		var ready: bool = store.cat_unavailable_reason(cat).is_empty()
		if not ready and not store.can_treat_for_cafe(cat):
			continue
		var score := Economy.attraction(cat)
		if (ready and not best_ready) or (ready == best_ready and score > best_score):
			best_ready = ready
			best_score = score
			best = cat
	return best

func furniture_effects() -> Dictionary:
	return Care.furniture_effects(store.furniture)

func seats_at(level: int) -> int:
	return maxi(Progression.cafe_seats(level), int(store.cafe_operation.get("legacy_seats", 0)))

func _refresh_room() -> void:
	var capacity := seats_at(store.cafe_level)
	if room == null or room.capacity != capacity:
		room = Room.new(capacity)
		if capacity > 2:
			# Expanded shifts need room away from tables and customer seats.
			room.rest_spots.append_array([Vector2(360, 231), Vector2(614, 350),
				Vector2(614, 449), Vector2(614, 551), Vector2(67, 517),
				Vector2(420, 309), Vector2(420, 414), Vector2(420, 514),
				Vector2(225, 407), Vector2(188, 312)])
		# Additional rows leave space along the left aisle for resting hosts.
		while room.rest_spots.size() < store.cafe_slots.size() + 1:
			var index: int = room.rest_spots.size()
			room.rest_spots.append(Vector2(60 + 60 * (index % 3), 260 + 40 * floori(index / 3.0)))
		# Keep all in-flight reservations, rerouting around newly added tables.
		for actor in cat_actors.values():
			if int(actor.rest_spot) >= 0:
				actor.path = room.path(actor.position, room.rest_spots[actor.rest_spot])
				actor.state = "walking"
			elif not actor.path.is_empty():
				actor.path = room.path(actor.position, actor.path.back())
		for guest in customers:
			if not guest.path.is_empty():
				guest.path = room.path(guest.position, guest.path.back())
	effects = furniture_effects()

func expansion_cost() -> int:
	if store.cafe_level < 1 or store.cafe_level >= MAX_LEVEL:
		return 0
	return Progression.expansion_price(Progression.CAFE_BASE_COST, store.cafe_level)

func expansion_adds_slot() -> bool:
	# Older saves may already own more slots than the new progression allows.
	var next_level: int = store.cafe_level + 1
	return next_level <= MAX_LEVEL and store.cafe_slots.size() < Progression.cafe_shifts(next_level)

func expand() -> bool:
	var cost := expansion_cost()
	if cost <= 0 or store.coins < cost:
		return false
	store.coins -= cost
	store.cafe_level += 1
	refresh_configuration()
	store.save_game()
	return true

func _sync_cats() -> void:
	var was_empty := cat_actors.is_empty()
	var active := {}
	for cat in active_cats():
		var id := int(cat["id"])
		active[id] = true
		if not cat_actors.has(id):
			var spot := _free_rest_spot()
			cat_actors[id] = {"id": id, "position": room.rest_spots[spot], "rest_spot": spot,
				"path": [], "state": "resting", "timer": 2.0 + active.size(), "customer_id": -1, "facing": 1}
	for id in cat_actors.keys():
		if not active.has(id):
			cat_actors.erase(id)
	if was_empty and not cat_actors.is_empty():
		arrival_timer = FIRST_ARRIVAL

func _free_rest_spot(current: int = -1) -> int:
	var free: Array = range(room.rest_spots.size())
	for actor in cat_actors.values():
		free.erase(int(actor["rest_spot"]))
	if free.is_empty():
		return maxi(0, current)
	# Initial placement must not advance the customer simulation's random sequence.
	return int(free.front()) if current < 0 else int(free[rng.randi_range(0, free.size() - 1)])

func refresh_configuration() -> void:
	store.reconcile_cafe_slots()
	_refresh_room()
	_sync_cats()

func tick(delta: float) -> void:
	if not started or delta <= 0.0:
		return
	accumulator += delta
	while accumulator + .00001 >= STEP:
		accumulator -= STEP
		clock += STEP
		_step(STEP)
	store.cafe_operation["last_settled_at"] = clock
	if not settling_offline:
		save_timer += delta
		if save_timer >= 5.0:
			save_timer = 0.0
			store.save_game()

func _step(dt: float) -> void:
	_roll_day()
	if not settling_offline:
		_refresh_room()
		_sync_cats()
	if float(store.cafe_operation["promotion_until"]) <= clock:
		store.cafe_operation["promotion"] = ""
	var can_receive := bool(store.cafe_operation["is_open"]) and not cat_actors.is_empty()
	if can_receive:
		if stories_enabled or settling_offline:
			store.cafe_operation.open_seconds += dt
		# Slow only the arrival clock. Orders, interactions, tips and pending
		# coins still come from actual visits. Returning restores normal flow.
		arrival_timer -= dt * away_traffic(clock - _settlement.start) if settling_offline else dt
		if arrival_timer <= 0.0:
			_spawn()
			arrival_timer += arrival_interval()
	_tick_cats(dt)
	for customer in customers.duplicate():
		_tick_customer(customer, dt, not cat_actors.is_empty())

static func away_traffic(elapsed: float) -> float:
	var extra := maxf(0.0, elapsed - FULL_TRAFFIC_SECONDS)
	return MIN_AWAY_TRAFFIC + (1.0 - MIN_AWAY_TRAFFIC) * exp(-extra / 4500.0)

func total_attraction() -> float:
	return _team_attraction(active_cats())

func _team_attraction(team: Array) -> float:
	var total := 0.0
	for cat in team:
		total += Economy.attraction(cat)
	return snappedf(total * (1.0 + Progression.house_bonus(store.house_level) / 100.0), 0.01)

# Preview a vacancy or the weakest occupied slot. Rounding each team total
# first keeps the quoted difference in sync with the cafe HUD.
func staffing_preview(cat: Dictionary) -> Dictionary:
	if cat.is_empty() or cat.at_cafe or not store.cat_unavailable_reason(cat).is_empty():
		return {}
	var team := active_cats()
	var before := _team_attraction(team)
	var replaced := {}
	if team.size() >= store.cafe_slots.size() and not team.is_empty():
		var weakest := 0
		for i in range(1, team.size()):
			if Economy.attraction(team[i]) < Economy.attraction(team[weakest]):
				weakest = i
		replaced = team[weakest]
		team[weakest] = cat
	else:
		team.append(cat)
	var after := _team_attraction(team)
	return {"replaced": replaced, "delta": snappedf(after - before, 0.01)}

func arrival_interval() -> float:
	var menu: Dictionary = MENUS[String(store.cafe_operation["menu"])]
	var demand := float(menu["demand"]) * float(effects["demand"])
	var attraction := maxf(0.0, total_attraction() - 10.0)
	# Keep the existing early-game rate. Strong teams still draw more guests
	# past the old 210-point cutoff, with diminishing returns.
	demand *= 1.0 + minf(attraction, 150.0) / 100.0 + 0.5 * log(1.0 + maxf(0.0, attraction - 150.0) / 50.0)
	demand *= 1.0 + minf(.5, float(store.reputation) * .004)
	demand *= 1.0 + Progression.cafe_bonus(store.cafe_level) / 100.0
	var promotion: Dictionary = promotion_definition()
	demand *= float(promotion.get("demand", 1.0))
	# Ease into a busy room's sustainable service rate (about 20s per seat).
	# Keep the curve continuous in both value and slope at a four-second gap.
	var interval := minf(12.0 / demand, 22.0)
	if interval >= 4.0:
		return interval
	var margin := 4.0 - minf(3.5, 20.0 / room.capacity)
	return 4.0 - (4.0 - interval) / (1.0 + (4.0 - interval) / margin)

func _guest_weights() -> Dictionary:
	var weights := {"regular": 4.0, "cat_lover": 3.0, "photo": float(effects["photo_weight"]), "vip": .7}
	if String(store.cafe_operation["promotion"]) == "photo_day":
		weights["photo"] = float(weights["photo"]) * 3.0
	return weights

func preference() -> Dictionary:
	return Preferences.at(clock) if preferences_enabled else {}

func preference_page() -> String:
	return "menu" if preference().has("menu") else "shift"

func preference_summary() -> String:
	var group := preference()
	if group.is_empty():
		return ""
	return "%s · %s %s · 剩%d分" % [group.name, group.target, Preferences.bonus_label(group), Preferences.minutes_left(clock)]

func _priority(score: float, fee: int, group: Dictionary, preferred: bool) -> float:
	# Weight the extra payout in the same units as the existing interaction fee.
	# A matching VIP tip is typically worth about two extra coins.
	if preferred:
		fee += 2 if group.id == "vip" else Preferences.extra(fee, group)
	return score + fee * FEE_PRIORITY_WEIGHT

func estimated_income() -> int:
	# Estimate a steady minute under today's menu and current promotion. Do not
	# run a second simulation or consume visitor RNG while displaying a preview.
	var cats := active_cats()
	if cats.is_empty() or not store.cafe_operation.is_open:
		return 0
	var weights := _guest_weights()
	var weight_sum := 0.0
	var stay := 0.0
	for type in weights:
		weight_sum += float(weights[type])
		stay += float(weights[type]) * float(Customer.TYPES[type].stay)
	# Seating, walking up and meeting take about nine seconds on top of dining.
	var orders := minf(60.0 / arrival_interval(), room.capacity * 60.0 / (9.0 + stay / weight_sum))
	var menu := String(store.cafe_operation.menu)
	var group := preference()
	var expected := 0.0
	for type in weights:
		var available := orders
		var ranked: Array[Dictionary] = []
		for cat in cats:
			var score := interaction_score(type, cat)
			var fee := Economy.interaction_fee(cat)
			var preferred := Preferences.matches(group, cat)
			ranked.append({"priority": _priority(score, fee, group, preferred), "score": score, "fee": fee,
				"bonus": Economy.tip_bonus(cat), "preferred": preferred})
		ranked.sort_custom(func(a, b): return a.priority > b.priority)
		# Each meeting occupies a cat for ~6s, then the fatigue must recover.
		var visits_per_cat := 60.0 / (6.0 + FATIGUE_PER_VISIT / float(effects.rest))
		var revenue := 0.0
		for entry in ranked:
			var visits := minf(available, visits_per_cat)
			revenue += visits * float(quote(type, menu, entry.score, 0, entry.fee, entry.bonus, group, entry.preferred).income)
			available -= visits
			if available <= 0:
				break
		revenue += available * float(quote(type, menu, 0.0, 0, 0, 0, group).income)
		expected += revenue * float(weights[type]) / weight_sum
	return roundi(expected)

func _can_write() -> bool:
	if not store.unlocked("event"):
		return false
	return _away_letters < AWAY_LETTER_LIMIT if settling_offline else stories_enabled

func _spawn() -> void:
	_count("visitors", 1)
	if customers.size() >= room.capacity + 4:
		_count("lost", 1)
		return
	var weights := _guest_weights()
	var total: float = 0.0
	for weight in weights.values():
		total += float(weight)
	var choice := rng.randf() * total
	var type := "regular"
	for key in weights:
		choice -= float(weights[key])
		if choice <= 0.0:
			type = key
			break
	var favorite := {}
	if not customers.any(func(guest): return guest.has("requested_cat") and not guest.paid and not guest.lost):
		favorite = Regulars.request(active_cats(), store.cafe_operation.open_seconds, clock, _can_write())
		if not favorite.is_empty():
			type = favorite.regular.type
	var customer := Customer.create(next_id, type, Room.ENTRANCE, String(store.cafe_operation["menu"]))
	customer.preference = preference()
	if not favorite.is_empty():
		customer.requested_cat = int(favorite.id)
		customer.regular_name = favorite.regular.name
		customer.name = "常客 " + customer.regular_name
	next_id += 1
	customer["path"] = room.path(Room.ENTRANCE, Room.FOYER)
	customers.append(customer)

func _free_seat() -> int:
	var occupied := {}
	for customer in customers:
		if int(customer["seat"]) >= 0:
			occupied[int(customer["seat"])] = true
	for index in room.capacity:
		if not occupied.has(index):
			return index
	return -1

func _tick_customer(customer: Dictionary, dt: float, has_cats: bool) -> void:
	customer["age"] = float(customer["age"]) + dt
	customer["timer"] = float(customer["timer"]) - dt
	var state := String(customer["state"])
	if not has_cats and not bool(customer["paid"]) and state != "leaving":
		_depart(customer, true)
		state = "leaving"
	match state:
		"entering":
			if Customer.move(customer, dt):
				Customer.change(customer, "waiting")
		"waiting":
			var free := _free_seat()
			if free >= 0:
				customer["seat"] = free
				customer["path"] = room.path(customer["position"], Room.seat_position(free))
				Customer.change(customer, "seating")
			else:
				customer["waited"] = float(customer["waited"]) + dt
				var queue_index := 0
				for other in customers:
					if other == customer:
						break
					if String(other["state"]) == "waiting":
						queue_index += 1
				customer["position"] = (customer["position"] as Vector2).move_toward(Room.queue_position(queue_index), dt * 70.0)
				if float(customer["waited"]) > float(customer["patience"]):
					_depart(customer, true)
		"seating":
			if Customer.move(customer, dt):
				Customer.change(customer, "watching", 6.0)
		"watching":
			var actor := _available_cat(customer)
			if not actor.is_empty():
				customer["cat_id"] = int(actor["id"])
				actor["customer_id"] = int(customer["id"])
				actor["rest_spot"] = -1
				actor["path"] = room.path(actor["position"], customer["position"] + Room.CAT_OFFSET)
				actor["state"] = "approaching"
			if int(customer["cat_id"]) >= 0:
				var reserved: Dictionary = cat_actors.get(int(customer["cat_id"]), {})
				if not reserved.is_empty() and String(reserved["state"]) == "interacting":
					customer["interaction_score"] = interaction_score(customer["type"], store.get_cat(int(reserved["id"])))
					Customer.change(customer, "interacting", 4.0)
			if float(customer["timer"]) <= 0.0:
				_release_cat(customer)
				Customer.change(customer, "consuming", float(Customer.TYPES[customer["type"]]["stay"]))
		"interacting":
			var id := int(customer["cat_id"])
			if not cat_actors.has(id) or int(cat_actors[id]["customer_id"]) != int(customer["id"]):
				customer["interaction_score"] = 0.0
			elif float(customer["timer"]) > 0:
				return
			else:
				# Snapshot a completed interaction before the cat is released. The guest
				# can take a while to pay, during which the shift or level may change.
				customer["host_id"] = id
				var host: Dictionary = store.get_cat(id)
				customer["fee"] = Economy.interaction_fee(host)
				customer["tip_bonus"] = Economy.tip_bonus(host)
				customer.preferred = Preferences.matches(customer.get("preference", {}), host)
			_release_cat(customer)
			Customer.change(customer, "consuming", float(Customer.TYPES[customer["type"]]["stay"]))
		"consuming":
			if float(customer["timer"]) <= 0.0:
				customer["seat"] = -1
				customer["path"] = room.path(customer["position"], Room.CHECKOUT)
				Customer.change(customer, "checkout")
		"checkout":
			if Customer.move(customer, dt):
				Customer.change(customer, "paying", 1.5)
		"paying":
			if float(customer["timer"]) <= 0.0:
				_pay(customer)
				_depart(customer, false)
		"leaving":
			if Customer.move(customer, dt):
				if not settling_offline:
					var result: Dictionary = customer.duplicate(true)
					completed.append(result)
					if completed.size() > 30:
						completed.pop_front()
					customer_completed.emit(result)
				customers.erase(customer)

func _available_cat(customer: Dictionary) -> Dictionary:
	if int(customer["cat_id"]) >= 0:
		return {}
	var selected: Dictionary = {}
	var score := -1.0
	# Give the requested cat a chance to rest while the regular waits for a
	# seat. Keep all other cats available to guests already in the cafe.
	var reserved := -1
	if not customer.has("requested_cat"):
		for guest in customers:
			if guest.has("requested_cat") and guest.state in ["waiting", "seating", "watching"]:
				reserved = int(guest.requested_cat)
				break
	var group: Dictionary = customer.get("preference", {})
	for id in cat_actors:
		var actor: Dictionary = cat_actors[id]
		if id == reserved or (customer.has("requested_cat") and id != customer.requested_cat):
			continue
		if int(actor["customer_id"]) >= 0:
			continue
		var cat: Dictionary = store.get_cat(int(id))
		if float(cat.get("cafe_fatigue", 0)) >= 75:
			continue
		var candidate := _priority(interaction_score(String(customer["type"]), cat),
			Economy.interaction_fee(cat), group, Preferences.matches(group, cat))
		if candidate > score:
			score = candidate
			selected = actor
	return selected

func interaction_score(type: String, cat: Dictionary) -> float:
	if cat.is_empty():
		return 0.0
	var health := float(cat.get("health", 70)) / 100.0
	var mood := float(cat.get("mood", 70)) / 100.0
	var bond := float(cat.get("bond", 0)) / 100.0
	var quality := float(store.quality_income(String(cat.get("quality", "普通"))))
	var score := .22 + health * .14 + mood * .24 + bond * .12 + minf(.2, quality * .035)
	score += float(effects["interaction"])
	if not type.is_empty() and type == Economy.preferred_guest(String(cat.get("trait", ""))):
		score += Economy.MATCH_SCORE
	if type == "vip":
		score -= .08
	return clampf(score, .2, 1.0)

func _tick_cats(dt: float) -> void:
	for id in cat_actors:
		var actor: Dictionary = cat_actors[id]
		var cat: Dictionary = store.get_cat(int(id))
		if String(actor["state"]) == "approaching":
			if Customer.move(actor, dt, 130.0):
				actor["state"] = "interacting"
				actor["facing"] = 1
		elif int(actor["customer_id"]) < 0:
			cat["cafe_fatigue"] = maxf(0.0, float(cat.get("cafe_fatigue", 0)) - dt * float(effects["rest"]))
			if String(actor["state"]) == "walking":
				if Customer.move(actor, dt, 60.0):
					actor["state"] = "resting"
					actor["timer"] = 4.0
			else:
				actor["timer"] = float(actor["timer"]) - dt
				if float(actor["timer"]) <= 0.0:
					actor["rest_spot"] = _free_rest_spot(int(actor["rest_spot"]))
					actor["path"] = room.path(actor["position"], room.rest_spots[actor["rest_spot"]])
					actor["state"] = "walking"

func _release_cat(customer: Dictionary) -> void:
	var id := int(customer.get("cat_id", -1))
	if cat_actors.has(id):
		var actor: Dictionary = cat_actors[id]
		if int(actor["customer_id"]) == int(customer["id"]):
			var cat: Dictionary = store.get_cat(id)
			cat["cafe_fatigue"] = minf(100.0, float(cat.get("cafe_fatigue", 0)) + FATIGUE_PER_VISIT)
			actor["customer_id"] = -1
			actor["state"] = "resting"
			actor["timer"] = 3.0
			actor["path"] = []
	customer["cat_id"] = -1

func quote(type: String, menu: String, score: float, waited: float = 0.0, fee: int = 0, tip_bonus := 0,
		group: Dictionary = {}, preferred := false) -> Dictionary:
	var menu_data: Dictionary = MENUS.get(menu, MENUS["standard"])
	var guest: Dictionary = Customer.TYPES.get(type, Customer.TYPES["regular"])
	var promotion := promotion_definition()
	var rating := 52.0 + score * 32.0 + float(effects["environment"])
	rating += float(promotion.get("satisfaction", 0.0))
	if menu == "cat_theme":
		rating += score * 7.0
	rating -= minf(22.0, waited * .5)
	rating = clampf(rating, 20.0, 100.0)
	var sales := maxi(1, int(round(float(menu_data["price"]) * float(guest["price"]) *
		float(effects["price"]) * (.85 + score * .25))))
	var tip := maxi(0, roundi(sales * float(guest["tip"]) * rating * (100 + tip_bonus) / 10000.0))
	var base := sales + tip + fee
	if group.has("menu") and group.menu == menu:
		sales += Preferences.extra(sales, group)
	elif preferred and fee > 0:
		if group.id == "vip":
			tip += Preferences.extra(tip, group)
		else:
			fee += Preferences.extra(fee, group)
	# This subtotal is informational. The bonus is already in the source amount.
	var income := sales + tip + fee
	return {"sales": sales, "tips": tip, "fees": fee, "income": income, "rating": rating,
		"preference_bonus": income - base}

func _pay(customer: Dictionary) -> void:
	if bool(customer["paid"]):
		return
	var bill := quote(customer["type"], customer["menu"], float(customer["interaction_score"]),
		float(customer["waited"]), int(customer.get("fee", 0)), int(customer.get("tip_bonus", 0)),
		customer.get("preference", {}), customer.get("preferred", false))
	var new_letter := ""
	if bill.fees > 0:
		var host: Dictionary = store.get_cat(int(customer.host_id))
		# The interaction fee still belongs to a cat sold before checkout,
		# but there is no one left to write a letter to.
		if not host.is_empty():
			var waiting := bool(host.get("regular", {}).get("pending", false))
			var extra := Regulars.paid(store, host, customer, clock, _can_write(), settling_offline)
			if settling_offline:
				_away_tips += extra
				var id := int(host.id)
				if not _away_hosts.has(id):
					_away_hosts[id] = {"id": id, "name": host.name, "breed": host.breed,
						"quality": host.get("quality", "普通"), "coat_variant": host.get("coat_variant", ""),
						"odd_eyes": host.get("odd_eyes", false), "visits": 0, "fees": 0, "rating": 0.0}
				var entry: Dictionary = _away_hosts[id]
				entry.visits += 1
				entry.fees += int(bill.fees)
				entry.rating += float(bill.rating)
			bill.tips += extra
			bill.income += extra
			if not waiting and host.get("regular", {}).get("pending", false):
				new_letter = host.name
				if settling_offline:
					_away_letters += 1
	customer["paid"] = true
	customer["spend"] = bill["income"]
	customer["bill"] = bill
	store.add_cafe_pending(int(bill["income"]))
	for key in ["sales", "tips", "fees", "income", "preference_bonus"]:
		_count(key, int(bill[key]))
	_count("served", 1)
	if not settling_offline or clock + _local_offset >= store.last_daily_reset:
		Tasks.count(store.tasks, "serve")
	elif clock + _local_offset >= store.last_weekly_reset:
		store.tasks.weekly_serve = int(store.tasks.get("weekly_serve", 0)) + 1
	if bill.fees > 0:
		_count("interactions", 1)
		var key := str(int(customer["host_id"]))
		var stats := cat_stats(int(customer["host_id"]))
		daily.cats[key] = {"fees": int(stats.fees) + int(bill.fees), "visits": int(stats.visits) + 1}
	store.cafe_operation["satisfaction"] = lerpf(float(store.cafe_operation["satisfaction"]), float(bill["rating"]), .12)
	if not settling_offline:
		if not new_letter.is_empty():
			store.cafe_operation.last_settled_at = clock
			store.save_game()
			regular_letter.emit(new_letter)
		payment_received.emit(int(bill["income"]), int(bill["tips"]), customer["position"])

func _depart(customer: Dictionary, lost: bool) -> void:
	_release_cat(customer)
	customer["seat"] = -1
	if lost and not bool(customer["lost"]):
		customer["lost"] = true
		_count("lost", 1)
		store.cafe_operation["satisfaction"] = maxf(20, float(store.cafe_operation["satisfaction"]) - 1.0)
	customer["path"] = room.path(customer["position"], Room.ENTRANCE)
	Customer.change(customer, "leaving")

func _roll_day() -> void:
	var day_number := int(clock) / 86400
	if day_number == _day_number:
		return
	_day_number = day_number
	var key := Time.get_date_string_from_unix_time(int(clock))
	if String(store.cafe_operation["day"]) == key:
		return
	store.cafe_operation["day"] = key
	daily["cats"] = {}
	for stat in STAT_KEYS:
		daily[stat] = 0

func _count(key: String, amount: int) -> void:
	daily[key] = int(daily[key]) + amount
	totals[key] = int(totals[key]) + amount

func cat_stats(id: int) -> Dictionary:
	# String IDs survive JSON round trips without changing the lookup key.
	return daily.cats.get(str(id), {"fees": 0, "visits": 0})

func set_menu(menu: String) -> bool:
	if not MENUS.has(menu):
		return false
	store.cafe_operation["menu"] = menu
	store.save_game()
	return true

func toggle_open() -> bool:
	store.cafe_operation["is_open"] = not bool(store.cafe_operation["is_open"])
	if bool(store.cafe_operation["is_open"]) and customers.is_empty():
		arrival_timer = FIRST_ARRIVAL
	store.save_game()
	return bool(store.cafe_operation["is_open"])

func start_promotion(id: String) -> bool:
	if not PROMOTIONS.has(id) or not promotion_definition().is_empty():
		return false
	var definition: Dictionary = PROMOTIONS[id]
	if store.coins < int(definition["cost"]):
		return false
	store.coins -= int(definition["cost"])
	store.cafe_operation["promotion"] = id
	store.cafe_operation["promotion_until"] = clock + float(definition["duration"])
	Tasks.count(store.tasks, "promo")
	store.save_game()
	return true

func promotion_definition() -> Dictionary:
	if float(store.cafe_operation["promotion_until"]) <= clock:
		return {}
	return PROMOTIONS.get(String(store.cafe_operation["promotion"]), {})

func promotion_label() -> String:
	var active := promotion_definition()
	if active.is_empty():
		return "宣传活动"
	return "%s · %d:%02d" % [active["label"], int((float(store.cafe_operation["promotion_until"]) - clock) / 60),
		int(float(store.cafe_operation["promotion_until"]) - clock) % 60]

func summary() -> Dictionary:
	return {"visitors": int(daily.get("visitors", 0)), "served": int(daily.get("served", 0)),
		"lost": int(daily.get("lost", 0)), "income": int(daily.get("income", 0)), "tips": int(daily.get("tips", 0)),
		"satisfaction": float(store.cafe_operation["satisfaction"]), "visible": customers.size(),
		"waiting": customers.filter(func(customer: Dictionary) -> bool: return customer["state"] == "waiting").size()}

func seat_capacity() -> int:
	return room.capacity
