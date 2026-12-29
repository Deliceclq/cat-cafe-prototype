extends RefCounted
## Cat furniture is a visual activity. Reservations belong to the actors in
## the current room, never to the save, the service clock or the floor grid.
const Cat := preload("res://scripts/cat_sprite.gd")
# Mat centres in the 256-unit viewBox of scripts/art/room-furniture.cjs,
# in the same order as the editor: front, right, back, left.
const MATS := {
	"cat_tree": [Vector2(141, 38), Vector2(137, 34), Vector2(115, 38), Vector2(119, 42)],
	"coffee_table": [Vector2(125, 108), Vector2(139, 99), Vector2(139, 101), Vector2(117, 99)],
	"bed": [Vector2(128, 147), Vector2(137, 141), Vector2(128, 136), Vector2(119, 141)],
	"window": [Vector2(104, 111), Vector2(141, 102), Vector2(151, 101), Vector2(115, 77)]
}
const TREE_STEPS := [Vector2(64, 119), Vector2(88, 130), Vector2(192, 117), Vector2(168, 101)]
const CROUCH := .17
const IMPACT := .09
const STAYS := {
	"cat_tree": Vector2(21, 29), "coffee_table": Vector2(20, 35),
	"window": Vector2(26, 43), "bed": Vector2(42, 66)
}

static func _taken(key: String, cat: Dictionary, cats: Array) -> bool:
	for other in cats:
		if other.id != cat.id and other.perch.get("key", "") == key:
			return true
	return false

static func _free(point: Vector2, cat: Dictionary, cats: Array, guests: Dictionary) -> bool:
	for other in cats:
		if other.id != cat.id:
			var spot: Vector2 = other.perch.get("launch", other.goal)
			if spot.distance_squared_to(point) < 88 * 88:
				return false
	for guest in guests.values():
		if guest.goal.distance_squared_to(point) < 84 * 84:
			return false
	return true

static func under_pointer(point: Vector2, items: Array) -> Dictionary:
	# Respect draw order even when a non-interactive object covers a perch.
	var front := {}
	for item in items:
		var rect: Rect2 = item.rect
		if not rect.has_point(point) or (not front.is_empty() and item.footprint.end.y < front.footprint.end.y):
			continue
		var mask: BitMap = item.surface.mask
		var pixel := Vector2i((point - rect.position) / rect.size * Vector2(mask.get_size()))
		if mask.get_bitv(pixel):
			front = item
	return front

static func choose(cat: Dictionary, items: Array, nav, cats: Array, guests: Dictionary) -> Dictionary:
	var result := {}
	var best := INF
	for item in items:
		var kind: String = item.get("kind", "")
		if not MATS.has(kind) or _taken(item.key, cat, cats):
			continue
		var box: Rect2 = item.rect
		var feet: Rect2 = item.footprint
		var view := int(item.get("angle", 0)) / 90
		var top: Vector2 = box.position + box.size * MATS[kind][view] / 256.0
		var step_side := signf(TREE_STEPS[view].x - 128) if kind == "cat_tree" else 0.0
		# Take off from clear floor in front of the furniture. If a second
		# object blocks both sides, the cat simply goes for a walk instead.
		for side in [-1, 1]:
			# Even the front row has 42 units of floor before the boundary.
			var launch := Vector2(feet.get_center().x + side * (feet.size.x * .42 + 14), feet.end.y + 38)
			if not nav.clear_at(launch) or not _free(launch, cat, cats, guests):
				continue
			var score: float = cat.pos.distance_to(launch)
			if kind in ["bed", "window"]:
				score += 210.0
			if item.key == cat.last_perch:
				score += 800.0
			if kind == "cat_tree" and side != step_side:
				score += 235.0
			if score >= best:
				continue
			best = score
			result = {"key": item.key, "kind": kind, "launch": launch, "top": top,
				"depth": feet.end.y + 2, "stage": "approach", "lift": 0.0, "leave": false}
			if side == step_side:
				result.step = box.position + box.size * TREE_STEPS[view] / 256.0
	return result

# A resting cat can stay on its own mat when the layout is saved. Recheck
# the exit against the new floor and other reservations before committing.
static func reanchor(cat: Dictionary, items: Array, nav, cats: Array) -> bool:
	var previous: Dictionary = cat.perch
	if previous.get("stage") != "rest":
		return false
	for item in items:
		if item.key != previous.key:
			continue
		var choice := choose(cat, [item], nav, cats, {})
		if choice.is_empty():
			return false
		choice.stage = "rest"
		choice.elapsed = previous.elapsed
		choice.stay = previous.stay
		choice.leave = previous.leave
		cat.perch = choice
		cat.pos = choice.top
		cat.goal = choice.top
		return true
	return false

static func cancel(cat: Dictionary) -> void:
	if cat.perch.stage != "approach":
		cat.pos = cat.perch.launch
	cat.perch = {}
	cat.action = "sit"
	cat.phase = 0.0
	cat.pause = .7

static func _jump(cat: Dictionary, target: Vector2, stage: String) -> void:
	var p: Dictionary = cat.perch
	p.stage = stage
	p.start = cat.pos
	p.end = target
	p.elapsed = 0.0
	p.lift = 0.0
	# Select a consistent gravity and an apex above the higher contact.
	var clearance := clampf(26.0 + absf(target.x - cat.pos.x) * .12, 28.0, 55.0)
	var peak := minf(cat.pos.y, target.y) - clearance
	var rising := sqrt((cat.pos.y - peak) / 1080.0)
	var falling := sqrt((target.y - peak) / 1080.0)
	p.flight = rising + falling
	p.rising = rising
	p.peak = peak
	cat.action = "jump"
	cat.phase = 0.0
	cat.facing = 1.0 if target.x >= cat.pos.x else -1.0

static func ascend(cat: Dictionary) -> void:
	_jump(cat, cat.perch.get("step", cat.perch.top), "up")

static func land(cat: Dictionary) -> void:
	cat.perch.stage = "rest"
	cat.perch.elapsed = 0.0
	cat.action = "stand"
	cat.phase = Cat.STAND_TIME

static func _rest(cat: Dictionary, dt: float) -> void:
	var p: Dictionary = cat.perch
	p.elapsed += dt
	var pose := "doze"
	match p.kind:
		"bed": pose = "doze" if p.elapsed > .5 else "sit"
		"window", "cat_tree":
			if p.elapsed < 2.4:
				pose = "look"
			elif p.elapsed < 4.0:
				pose = "sit"
		"coffee_table":
			if p.elapsed < 1.3:
				pose = "sit"
			elif p.elapsed < 3.4:
				pose = "groom"
	Cat.rest(cat, pose, dt)
	if p.leave or p.elapsed >= p.stay:
		# Turn on the mat before leaving, using the same get-up cycle as walking.
		p.stage = "turn"
		cat.action = "stand"
		cat.phase = 0.0

static func advance(cat: Dictionary, dt: float, interrupt: bool) -> bool:
	var p: Dictionary = cat.perch
	p.leave = p.leave or interrupt
	if p.stage == "rest":
		_rest(cat, dt)
		return true
	if p.stage == "turn":
		Cat.prepare_walk(cat, dt * (2.0 if p.leave else 1.0), p.launch.x - cat.pos.x)
		if cat.action == "walk":
			_jump(cat, p.launch, "down")
		return true
	p.elapsed += dt
	var t: float = p.elapsed - CROUCH
	if t < 0:
		cat.phase = p.elapsed / CROUCH / 3.0
		return true
	if t < p.flight:
		var ratio: float = t / p.flight
		var remaining: float = t - p.rising
		cat.pos = Vector2(lerpf(p.start.x, p.end.x, ratio), p.peak + 1080.0 * remaining * remaining)
		p.lift = minf(1.0, minf(ratio, 1.0 - ratio) * 7.0)
		# Front paws extend on the way down, not halfway through a high ascent.
		cat.phase = .40 if t < p.rising * .57 else (.54 if t < p.rising + (p.flight - p.rising) * .32 else .73)
		return true
	cat.pos = p.end
	cat.phase = .94
	p.lift = 0.0
	if t < p.flight + IMPACT:
		return true
	if p.stage == "down":
		cat.action = "walk"
		cat.phase = 0.0
		return false
	if p.leave:
		_jump(cat, p.launch, "down")
	elif p.end != p.top:
		_jump(cat, p.top, "up")
	else:
		land(cat)
	return true
