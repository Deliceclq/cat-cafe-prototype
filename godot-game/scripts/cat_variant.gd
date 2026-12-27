extends Texture2D
## Shared overlays follow the Blender surface, including closed eyes and turns.
## Use the same art in Button icons and TextureRects without copying the atlas.

const ATLAS := preload("res://assets/ui/cat_roster/variants.png")
const EYE_ORIGINS := preload("res://assets/ui/cat_roster/eye_origins.gd").ORIGINS
const PORTRAIT_SIZE := Vector2(651, 660)

var base: AtlasTexture
var tint: Color
var rare: Color
var eyes: int

func _init(texture: AtlasTexture, breed_tint: Color, coat_color: Color, eye_layer: int) -> void:
	base = texture
	tint = breed_tint
	rare = coat_color
	eyes = eye_layer

func _get_width() -> int:
	return int(PORTRAIT_SIZE.x)

func _get_height() -> int:
	return int(PORTRAIT_SIZE.y)

func _draw_rect(target: RID, rect: Rect2, _tile: bool, color: Color, _transpose: bool) -> void:
	base.draw_rect(target, rect, false, tint * color)
	var ratio := rect.size / PORTRAIT_SIZE
	if rare.a > 0:
		var area := Rect2(rect.position + Vector2(120, 0) * ratio, Vector2(416, 640) * ratio)
		ATLAS.draw_rect_region(target, area, Rect2(1616, 0, 416, 640), rare * color)
	if eyes >= 0:
		var area := Rect2(rect.position + Vector2(304, 224) * ratio, Vector2(192, 112) * ratio)
		var origin := Vector2(1616 + eyes % 2 * 208, 648 + floori(eyes / 2.0) * 120)
		ATLAS.draw_rect_region(target, area, Rect2(origin, Vector2(192, 112)), color)

static func draw_pose(target: RID, origin: Vector2, frame: int, rare_color: Color,
		eye_layer: int, facing: float) -> void:
	if rare_color.a > 0:
		var area := Rect2(origin + Vector2(16, 8), Vector2(160, 176))
		var cell := Vector2(frame % 10, floori(frame / 10.0))
		ATLAS.draw_rect_region(target, area, Rect2(cell * area.size, area.size), rare_color)
	var offset: Vector2 = EYE_ORIGINS[frame]
	if eye_layer >= 0 and offset.x >= 0:
		# Swap the colours on mirrored sprites to keep the same anatomical eye blue.
		var layer := 1 if eye_layer == 0 and facing < 0 else eye_layer
		var slot := layer * EYE_ORIGINS.size() + frame
		var eye_area := Rect2(origin + offset, Vector2(56, 40))
		var source := Vector2(slot % 36 * 56, 1056 + floori(slot / 36.0) * 40)
		ATLAS.draw_rect_region(target, eye_area, Rect2(source, eye_area.size))
