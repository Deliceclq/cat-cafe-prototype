extends Texture2D
## Layer breeding-only markings and eyes over the matching portrait in
## Button icons and TextureRects without copying atlas pixels.

const EYE_ORIGINS := preload("res://assets/ui/cat_roster/placement.gd").PORTRAIT_EYES
const IDLE_EYES := preload("res://assets/ui/cat_roster/idle/eyes.gd").OFFSETS
const PORTRAIT_SIZE := Vector2(384, 384)
const RARE_OFFSET := Vector2(0, 1152)
const EYE_OFFSET := Vector2(0, 2304)
const EYE_SIZE := Vector2(192, 128)

var base: AtlasTexture
var rare: Color
var eye_area: Rect2
var eye_region: Rect2
var rare_offset := RARE_OFFSET

func _init(texture: AtlasTexture, id: int, coat_color: Color, eye_layer: int, frame := -1) -> void:
	base = texture
	rare = coat_color
	# Both rows of the idle sheet pack base, coat and eyes together.
	var packed := frame >= 0 or base.atlas.get_height() == 896
	if packed:
		rare_offset = Vector2(0, 384)
	if eye_layer < 0:
		return
	var origin: Vector2 = EYE_ORIGINS[id] if frame < 0 else IDLE_EYES[id][frame]
	if origin.x < 0:
		return # Blink. Neither iris should be painted over closed eyelids.
	eye_area = Rect2(origin, EYE_SIZE)
	if packed:
		eye_region = Rect2(base.region.position + Vector2(0, 768), EYE_SIZE)
	else:
		var cell := base.region.position / PORTRAIT_SIZE
		eye_region = Rect2(EYE_OFFSET + cell * EYE_SIZE, EYE_SIZE)

func _get_width() -> int:
	return int(PORTRAIT_SIZE.x)

func _get_height() -> int:
	return int(PORTRAIT_SIZE.y)

func _draw_rect(target: RID, rect: Rect2, _tile: bool, color: Color, _transpose: bool) -> void:
	base.draw_rect(target, rect, false, color)
	if rare.a > 0:
		var region := Rect2(base.region.position + rare_offset, PORTRAIT_SIZE)
		base.atlas.draw_rect_region(target, rect, region, rare * color)
	if eye_region.has_area():
		var ratio := rect.size / PORTRAIT_SIZE
		var area := Rect2(rect.position + eye_area.position * ratio, eye_area.size * ratio)
		base.atlas.draw_rect_region(target, area, eye_region, color)
