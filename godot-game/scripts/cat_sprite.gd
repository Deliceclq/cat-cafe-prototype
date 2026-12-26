extends RefCounted
## Each coat has 15 stationary and 8 walking poses plus 5 reversible transition frames.
## Motion state belongs to each view, never to the business simulation.
const SHEETS := [
	preload("res://assets/ui/cat_roster/movement-0.png"),
	preload("res://assets/ui/cat_roster/movement-1.png")
]
const STAND := preload("res://assets/ui/cat_roster/stand.png")
const COATS := ["brit", "rag", "orange", "calico", "siam", "tux", "coon", "gold"]
const CELL := Vector2(200, 184)
const ANCHOR := Vector2(92, 162)
const SWISH := [0, 1, 0, 2, 3, 2]
const WALK_FRAMES := 8
const STAND_FRAMES := 5
const FRAMES_PER_COAT := 15 + WALK_FRAMES
const COATS_PER_SHEET := 4
const COLUMNS := 10
const STAND_TIME := .35
const TURN_TIME := STAND_TIME / STAND_FRAMES
const DRAW_SCALE := .91
# The diagonal ground contact moves by (35.75, 14.875) artwork units per frame.
const STRIDE := 38.721159 * WALK_FRAMES * .18 * DRAW_SCALE

# Return the part of this frame available for movement after standing up.
static func prepare_walk(actor: Dictionary, dt: float, dx: float) -> float:
	if actor.action != "walk":
		if actor.action != "stand":
			actor.action = "stand"
			actor.phase = 0.0
		actor.phase += dt
		# Flip while the tail passes behind the body.
		if actor.phase < TURN_TIME:
			return 0.0
		dt = maxf(0.0, actor.phase - STAND_TIME)
		if actor.phase >= STAND_TIME:
			actor.action = "walk"
			actor.phase = 0.0
	if absf(dx) > 1.0:
		actor.facing = signf(dx)
	return dt

# A walk phase is measured in strides, all other phases in seconds.
static func step(actor: Dictionary, distance: float, scale_factor: float) -> void:
	actor.phase = fposmod(actor.phase + distance / (STRIDE * scale_factor), 1.0)

static func rest(actor: Dictionary, action: String, dt: float, facing := 0.0) -> void:
	if actor.action == "walk":
		actor.action = "stand"
		actor.phase = STAND_TIME
	if actor.action == "stand":
		actor.phase -= dt
		if actor.phase >= TURN_TIME:
			return
	if facing != 0:
		actor.facing = facing
	if actor.action == "stand":
		if actor.phase > 0.0:
			return
		dt = -actor.phase
	if actor.action != action:
		actor.action = action
		actor.phase = 0.0
	actor.phase += dt

static func frame_for(action: String, phase: float) -> int:
	match action:
		"stand": return clampi(floori(phase * STAND_FRAMES / STAND_TIME), 0, STAND_FRAMES - 1)
		"walk": return 15 + posmod(floori(phase * WALK_FRAMES), WALK_FRAMES)
		"pet": return 11 + posmod(floori(phase * 3.75), 4)
		"groom": return 7 + posmod(floori(phase * 4.0), 4)
		"doze": return 5 + posmod(floori(phase * 1.35), 2)
		_:
			return 4 if fposmod(phase, 3.25) > 3.09 else SWISH[posmod(floori(phase * 3.6), SWISH.size())]

static func cell_for(index: int, action: String, phase: float) -> Vector2i:
	var frame := frame_for(action, phase)
	if action == "stand":
		return Vector2i(frame, index)
	var slot := (index % COATS_PER_SHEET) * FRAMES_PER_COAT + frame
	return Vector2i(slot % COLUMNS, floori(float(slot) / COLUMNS))

static func paint(canvas: Control, pos: Vector2, coat: String, action: String, facing: float,
		phase: float, scale_factor := 1.0) -> void:
	var index := maxi(0, COATS.find(coat))
	var sheet: Texture2D = STAND if action == "stand" else SHEETS[floori(float(index) / COATS_PER_SHEET)]
	var cell := Vector2(cell_for(index, action, phase))
	var breath := 1.0 if action in ["walk", "stand"] else 1.0 + .009 * sin(phase * 3.5)
	canvas.draw_set_transform(pos, 0.0, Vector2(facing, breath) * scale_factor * DRAW_SCALE)
	canvas.draw_texture_rect_region(sheet, Rect2(-ANCHOR, CELL), Rect2(cell * CELL, CELL))
	canvas.draw_set_transform(Vector2.ZERO)
