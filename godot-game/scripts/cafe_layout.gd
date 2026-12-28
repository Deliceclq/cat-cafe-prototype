extends RefCounted
## Fixed features in panorama coordinates. scripts/art/cafe-front.cjs also
## reads the register and threshold anchors when baking the room artwork.
## The small simulation grid in cafe_room.gd owns visit times, not the camera.

const REGISTER := Vector2(1108, 304)
const DISPLAY := REGISTER + Vector2(22, -69)
const COUNTER := Rect2(868, 318, 544, 112)
const PAY_AT := REGISTER + Vector2(-58, 166)
const PAY_RIGHT := REGISTER + Vector2(58, 166)
const TILL_PLACES := [PAY_AT, PAY_RIGHT]
const DOOR := Vector2(850, 928)
const OUTSIDE := DOOR + Vector2(-13, -46)
const MAT := DOOR + Vector2(111, 22)
const PORCH := Rect2(510, 740, 398, 162)
const RETURN_WALL := Rect2(494, 902, 299, 221)
const FIXTURES := [COUNTER, PORCH, RETURN_WALL]
const QUEUE := [Vector2(957, 641), Vector2(827, 603), Vector2(697, 585), Vector2(567, 586)]
const SEATS := [Vector2(1260, 946), Vector2(1200, 635), Vector2(1445, 896),
	Vector2(1510, 640), Vector2(436, 854), Vector2(1705, 850), Vector2(410, 670)]
const REST := [Vector2(1120, 966), Vector2(1065, 626), Vector2(1340, 790),
	Vector2(1490, 896), Vector2(1534, 828), Vector2(470, 935)]

# Preserve a spine between the original table and window, with a waiting bay
# on its left. Test the actual walking surface before accepting the layout.
const TILL_SPACE := Rect2(955, 430, 270, 173)
const ENTRY_SPACE := Rect2(490, 690, 412, 404)
const MAT_SPACE := Rect2(792, 887, 300, 112)
const WAIT_SPACE := Rect2(510, 545, 510, 145)
const AISLE := Rect2(1095, 525, 86, 377)
const RESERVED := [TILL_SPACE, ENTRY_SPACE, MAT_SPACE, WAIT_SPACE, AISLE]
const WALKWAY := [DOOR, MAT, Vector2(1070, 895), Vector2(1138, 895), Vector2(1138, 550), PAY_AT]
const LEAF := preload("res://assets/ui/cafe_door.png")

static func reserved(area: Rect2) -> bool:
	for zone: Rect2 in RESERVED:
		if zone.intersects(area):
			return true
	return false

static func checkout_wait(index: int) -> Vector2:
	# Continue the line along the front of the counter, out of the main aisle.
	var side := -1 if index % 2 == 0 else 1
	return REGISTER + Vector2(side * (164 + 106 * (index / 2)), 184)

static func draw_door(canvas: CanvasItem, opened: float) -> void:
	# The glazed panel slides into the left jamb. Keep the sill on the
	# diagonal drawn by cafe-front.cjs, even while the panorama is zoomed.
	if opened >= 1.0:
		return
	var width := 112.0 * (1.0 - opened)
	canvas.draw_set_transform_matrix(Transform2D(Vector2(1, -.37), Vector2.DOWN, DOOR))
	canvas.draw_texture_rect_region(LEAF, Rect2(-56, -216, width, 216),
		Rect2(224 * opened, 0, width * 2, 432))
	canvas.draw_set_transform(Vector2.ZERO)
