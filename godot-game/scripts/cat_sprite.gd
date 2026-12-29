extends RefCounted
## One page per breed and quality. The five rise frames are distinct
## from the eight planted-paw frames and their closed-eye variant.
## Motion state belongs to each view, never to the business simulation.
const Standing := preload("res://scripts/standing_cycle.gd")
const EYE_ORIGINS := preload("res://assets/ui/cat_roster/placement.gd").POSE_EYES
const PAGE_SIZE := Vector2i(1760, 1936)
const CELL := Vector2(160, 144)
const ANCHOR := Vector2(80, 125)
const RARE_OFFSET := Vector2(0, 864)
const EYE_OFFSET := Vector2(0, 1728)
const EYE_SIZE := Vector2(56, 40)
const EYE_COLUMNS := 31
const SWISH := [0, 1, 0, 2, 3, 2]
const WALK_FRAMES := 8
const STAND_FRAMES := 5
const RISE_START := 50
const STANDING_START := RISE_START + STAND_FRAMES
const POSE_COUNT := STANDING_START + Standing.FRAMES + 1
const COLUMNS := 11
const STRETCH := [0, 23, 24, 25, 26, 27, 27, 27, 27, 26, 25, 24, 23, 0]
const LOOK := [0, 28, 29, 29, 29, 28, 0, 30, 31, 31, 30, 0]
const STAND_TIME := .35
const TURN_TIME := STAND_TIME / STAND_FRAMES
## The grab pose uses eight beats so the lifted cat keeps kicking its paws
## while the player's hand follows it.  The source sheet has six distinct
## lifted poses, so the last two beats ease back through the middle poses
## instead of sampling outside the atlas.
const GRAB_FRAMES := [44, 45, 46, 47, 48, 49, 48, 46]
const DRAW_SCALE := .91
# The world stays at 52 px/unit. Only the baked texture sampling changed.
const TEXEL_SCALE := 52.0 / 36.0
const STRIDE := 48.9 * DRAW_SCALE

# Only the optimized Web export has external movement sheets. Leave the
# ordinary editor and standalone exports independent of the network.
static var motion_files

static func _static_init() -> void:
	if OS.has_feature("web"):
		motion_files = JavaScriptBridge.get_interface("catMotion")

static func local_sheet(id: int) -> Texture2D:
	return load("res://assets/ui/cat_roster/poses/pose-%d.png" % id)

# Only a seated cat needs to rise. Changing between a stride and a
# planted stance resets the phase because the two clocks use different units.
static func _upright(actor: Dictionary, action: String, dt: float, facing: float) -> float:
	if actor.action not in ["walk", "standing"]:
		if actor.action != "stand":
			actor.action = "stand"
			actor.phase = 0.0
		actor.phase += dt
		# Flip while the tail passes behind the body.
		if actor.phase < TURN_TIME:
			return 0.0
	if facing != 0:
		actor.facing = facing
	if actor.action == "stand":
		if actor.phase < STAND_TIME:
			return 0.0
		dt = actor.phase - STAND_TIME
	if actor.action != action:
		actor.action = action
		actor.phase = 0.0
	return dt

# Return the part of this frame available for movement after standing up.
static func prepare_walk(actor: Dictionary, dt: float, dx: float) -> float:
	return _upright(actor, "walk", dt, signf(dx) if absf(dx) > 1.0 else 0.0)

# A walk phase is measured in strides, all other phases in seconds.
static func step(actor: Dictionary, distance: float, scale_factor: float) -> void:
	actor.phase = fposmod(actor.phase + distance / (STRIDE * scale_factor), 1.0)

static func rest(actor: Dictionary, action: String, dt: float, facing := 0.0) -> void:
	if action == "standing":
		dt = _upright(actor, action, dt, facing)
		actor.phase += dt
		return
	if actor.action in ["walk", "standing"]:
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
		"standing": return Standing.frame_at(phase)
		"walk": return 15 + posmod(floori(phase * WALK_FRAMES), WALK_FRAMES)
		"jump": return 44 + clampi(floori(phase * 6), 0, 5)
		# Eight timed beats make the cat kick its paws while being held.
		"grab": return GRAB_FRAMES[posmod(floori(phase * GRAB_FRAMES.size()), GRAB_FRAMES.size())]
		"pet": return 11 + posmod(floori(phase * 3.75), 4)
		"groom": return 7 + posmod(floori(phase * 4.0), 4)
		"doze": return 5 + posmod(floori(phase * 1.35), 2)
		"stretch": return STRETCH[mini(floori(phase * 8), STRETCH.size()-1)]
		"look": return LOOK[mini(floori(phase * 7), LOOK.size()-1)]
		"chase": return 32 + floori(phase * 10) if phase < 1.2 else 0
		_:
			return 4 if fposmod(phase, 3.25) > 3.09 else SWISH[posmod(floori(phase * 3.6), SWISH.size())]

static func slot_for(action: String, phase: float) -> int:
	var frame := frame_for(action, phase)
	match action:
		"stand": return RISE_START + frame
		"standing": return STANDING_START + frame
		_: return frame

static func pose_region(frame: int) -> Rect2:
	var cell := Vector2(frame % COLUMNS, floori(float(frame) / COLUMNS))
	return Rect2(cell * CELL, CELL)

static func eye_region(frame: int, facing: float) -> Rect2:
	# Correct the eye colours after mirroring the whole animal.
	var slot := frame + (POSE_COUNT if facing < 0 else 0)
	var cell := Vector2(slot % EYE_COLUMNS, floori(float(slot) / EYE_COLUMNS))
	return Rect2(EYE_OFFSET + cell * EYE_SIZE, EYE_SIZE)

static func paint_preview(canvas: Control, pos: Vector2, preview: Texture2D, facing: float, scale_factor: float) -> void:
	canvas.draw_set_transform(pos, 0.0, Vector2(facing, 1) * scale_factor * DRAW_SCALE)
	canvas.draw_texture_rect(preview, Rect2(-96, -172, 192, 192), false)
	canvas.draw_set_transform(Vector2.ZERO)

static func paint(canvas: Control, pos: Vector2, sheet: Texture2D, id: int, action: String,
		facing: float, phase: float, scale_factor := 1.0,
		rare := Color.TRANSPARENT, eyes := -1) -> void:
	var frame := slot_for(action, phase)
	var region := pose_region(frame)
	var area := Rect2(-ANCHOR, CELL)
	var breath := 1.0 if action in ["walk", "stand", "standing", "jump"] else 1.0 + .009 * sin(phase * 3.5)
	canvas.draw_set_transform(pos, 0.0, Vector2(facing, breath) * scale_factor * DRAW_SCALE * TEXEL_SCALE)
	canvas.draw_texture_rect_region(sheet, area, region)
	if rare.a > 0:
		canvas.draw_texture_rect_region(sheet, area, Rect2(region.position + RARE_OFFSET, CELL), rare)
	if eyes >= 0:
		var offset: Vector2 = EYE_ORIGINS[id][frame]
		if offset.x >= 0:
			canvas.draw_texture_rect_region(sheet, Rect2(offset - ANCHOR, EYE_SIZE), eye_region(frame, facing))
	canvas.draw_set_transform(Vector2.ZERO)
