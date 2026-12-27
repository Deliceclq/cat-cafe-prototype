extends RefCounted
## 50 regular poses per coat, plus five reversible transition frames.
## Motion state belongs to each view, never to the business simulation.
const STAND := preload("res://assets/ui/cat_roster/stand.png")
const CatVariant := preload("res://scripts/cat_variant.gd")
const COATS := ["brit", "rag", "orange", "calico", "siam", "tux", "coon", "gold",
	"silver", "bengal", "tortie", "lion", "van"]
const CELL := Vector2(200, 184)
const ANCHOR := Vector2(92, 162)
const SWISH := [0, 1, 0, 2, 3, 2]
const WALK_FRAMES := 8
const STAND_FRAMES := 5
const FRAMES_PER_COAT := 50
const SHEET_CAPACITY := 100
const COLUMNS := 10
const STRETCH := [0, 23, 24, 25, 26, 27, 27, 27, 27, 26, 25, 24, 23, 0]
const LOOK := [0, 28, 29, 29, 29, 28, 0, 30, 31, 31, 30, 0]
const STAND_TIME := .35
const TURN_TIME := STAND_TIME / STAND_FRAMES
const DRAW_SCALE := .91
# Project a 1.15-unit stride through the 53° / 17° walking camera at 52 px/unit.
const STRIDE := 48.9 * DRAW_SCALE

# Only the optimized Web export has external movement sheets. Leave the
# ordinary editor and standalone exports independent of the network.
static var SHEETS: Array[Texture2D] = []
static var motion_files

static func _static_init() -> void:
	SHEETS.resize(ceili(float(COATS.size() * FRAMES_PER_COAT) / SHEET_CAPACITY))
	if OS.has_feature("web"):
		motion_files = JavaScriptBridge.get_interface("catMotion")
	if motion_files == null:
		for page in SHEETS.size():
			SHEETS[page] = load("res://assets/ui/cat_roster/movement-%d.png" % page)

static func pages_for(coat: String) -> Array:
	var start := maxi(0, COATS.find(coat)) * FRAMES_PER_COAT
	return range(floori(float(start) / SHEET_CAPACITY),
		ceili(float(start + FRAMES_PER_COAT) / SHEET_CAPACITY))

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
		"jump": return 44 + clampi(floori(phase * 6), 0, 5)
		"pet": return 11 + posmod(floori(phase * 3.75), 4)
		"groom": return 7 + posmod(floori(phase * 4.0), 4)
		"doze": return 5 + posmod(floori(phase * 1.35), 2)
		"stretch": return STRETCH[mini(floori(phase * 8), STRETCH.size()-1)]
		"look": return LOOK[mini(floori(phase * 7), LOOK.size()-1)]
		"chase": return 32 + floori(phase * 10) if phase < 1.2 else 0
		_:
			return 4 if fposmod(phase, 3.25) > 3.09 else SWISH[posmod(floori(phase * 3.6), SWISH.size())]

static func cell_for(index: int, action: String, phase: float) -> Vector2i:
	var frame := frame_for(action, phase)
	if action == "stand":
		return Vector2i(frame + index % 2 * STAND_FRAMES, floori(index / 2.0))
	var slot := (index * FRAMES_PER_COAT + frame) % SHEET_CAPACITY
	return Vector2i(slot % COLUMNS, floori(float(slot) / COLUMNS))

static func sheet_for(index: int, action: String, phase: float) -> Texture2D:
	if action == "stand":
		return STAND
	var slot := index * FRAMES_PER_COAT + frame_for(action, phase)
	return SHEETS[floori(float(slot) / SHEET_CAPACITY)]

static func paint(canvas: Control, pos: Vector2, coat: String, action: String, facing: float,
		phase: float, scale_factor := 1.0, tint := Color.WHITE,
		rare := Color.TRANSPARENT, eyes := -1) -> void:
	var index := maxi(0, COATS.find(coat))
	var sheet := sheet_for(index, action, phase)
	var cell := Vector2(cell_for(index, action, phase))
	var breath := 1.0 if action in ["walk", "stand", "jump"] else 1.0 + .009 * sin(phase * 3.5)
	canvas.draw_set_transform(pos, 0.0, Vector2(facing, breath) * scale_factor * DRAW_SCALE)
	canvas.draw_texture_rect_region(sheet, Rect2(-ANCHOR, CELL), Rect2(cell * CELL, CELL), tint)
	if rare.a > 0 or eyes >= 0:
		var frame := frame_for(action, phase) + (FRAMES_PER_COAT if action == "stand" else 0)
		CatVariant.draw_pose(canvas.get_canvas_item(), -ANCHOR, frame, rare, eyes, facing)
	canvas.draw_set_transform(Vector2.ZERO)
