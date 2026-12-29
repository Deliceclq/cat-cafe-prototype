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

# The old wooden door ends at (468, 532) in the 2816 x 1584 illustration.
# Its sill follows the sloping skirting board, outside the indoor walking grid.
const DOOR := Vector2(378, 430)
const OUTSIDE := DOOR + Vector2(-48, -28)
const MAT := Vector2(474, 474)
const SILL := Vector2(56, -54)
const TOP_LEFT := Vector2(-148, -238)
const TOP_RIGHT := Vector2(-24, -293)
const QUEUE := [Vector2(957, 641), Vector2(827, 603), Vector2(697, 585), Vector2(567, 586)]
const SEATS := [Vector2(1260, 946), Vector2(1200, 635), Vector2(1445, 896),
	Vector2(1510, 640), Vector2(436, 854), Vector2(1705, 850), Vector2(410, 670)]
const REST := [Vector2(1120, 966), Vector2(1065, 626), Vector2(1340, 790),
	Vector2(1490, 896), Vector2(1534, 828), Vector2(470, 935)]

# Keep the return path from both tills to the mat clear above the waiting line.
const TILL_SPACE := Rect2(955, 430, 270, 173)
const ENTRY_SPACE := Rect2(322, 376, 264, 201)
const PASSAGE := Rect2(586, 430, 369, 105)
const WAIT_SPACE := Rect2(510, 545, 510, 145)
const AISLE := Rect2(1095, 525, 86, 377)
const RESERVED := [TILL_SPACE, ENTRY_SPACE, PASSAGE, WAIT_SPACE, AISLE]
const WALKWAY := [DOOR, MAT, PAY_AT, Vector2(1138, 550), Vector2(1138, 895)]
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
	# The lintel and sill converge at different angles in the painting.
	# Narrow strips keep the rails and paw sign straight across the diagonal
	# where the renderer triangulates each quad. Crop behind the near jamb.
	if opened >= .999:
		return
	const STRIPS := 6
	var top := DOOR + TOP_LEFT
	var bottom := DOOR - SILL
	var u := opened
	for i in range(1, STRIPS + 1):
		var t := (1.0 - opened) * i / STRIPS
		var next_top := DOOR + TOP_LEFT.lerp(TOP_RIGHT, t)
		var next_bottom := DOOR + (-SILL).lerp(SILL, t)
		var next_u := opened + t
		canvas.draw_colored_polygon(PackedVector2Array([top, next_top, next_bottom, bottom]), Color.WHITE,
			PackedVector2Array([Vector2(u, 0), Vector2(next_u, 0), Vector2(next_u, 1), Vector2(u, 1)]), LEAF)
		top = next_top
		bottom = next_bottom
		u = next_u
