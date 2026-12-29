extends RefCounted
## The hand and shoulders have one fixed pivot. Only the paws, hips and
## tail swing. The cat's position always denotes the ground below it.
const Cat = preload("res://scripts/cat_sprite.gd")
const PARTS := "res://assets/ui/cat_roster/lift.png"
const BODY := Rect2(0, 0, 72, 92)
const TAIL := Rect2(72, 0, 88, 64)
const BIB := Rect2(72, 64, 70, 48)
const PAW := Rect2(0, 92, 26, 52)
const HAND := Rect2(0, 0, 126, 124)
const FAR := Color(.93, .92, .91)
const DRAW_SCALE := .54
const RISE_TIME := .18
const DROP_TIME := .14

var _parts: Texture2D
var _base: Vector2
var _mask: Vector2
var _hand: Vector2
var _rare: Color
var _face := PackedVector2Array()
var _uv := PackedVector2Array()
var _rare_uv := PackedVector2Array()

func _init(motion: Texture2D, coat: int, tint: Color) -> void:
	_rare = tint
	# The chin overlaps the shoulders in the standing pose. Follow that
	# contour instead of carrying a rectangular patch of the back with it.
	var eyes: Vector2 = Cat.EYE_ORIGINS[coat][Cat.STANDING_START] + Cat.EYE_SIZE * .5
	_face = PackedVector2Array([Vector2(-39, 1 - eyes.y), Vector2(34, 1 - eyes.y),
		Vector2(34, 2), Vector2(15, 7), Vector2(10, 10), Vector2(2, 11),
		Vector2(-16, 14), Vector2(-29, 10), Vector2(-34, 4), Vector2(-37, -8)])
	for vertex in _face:
		var pixel := Cat.pose_region(Cat.STANDING_START).position + eyes + vertex
		_uv.append(pixel / Vector2(Cat.PAGE_SIZE))
		_rare_uv.append((pixel + Cat.RARE_OFFSET) / Vector2(Cat.PAGE_SIZE))
	if ResourceLoader.exists(PARTS):
		_parts = load(PARTS)
		_base = Vector2(coat % 10, coat / 10) * Cat.CELL
		_hand = Vector2(0, 15) * Cat.CELL
		_mask = _hand + Vector2(Cat.CELL.x, 0)
	else:
		# Mobile export packs only this coat into the two unused cells
		# at the end of its already downloaded motion sheet.
		_parts = motion
		_base = Cat.pose_region(64).position
		_hand = Cat.pose_region(65).position
		_mask = _base + Cat.RARE_OFFSET

func _piece(canvas: CanvasItem, parent: Transform2D, src: Rect2, pivot: Vector2,
		joint: Vector2, angle := 0.0, tint := Color.WHITE) -> void:
	canvas.draw_set_transform_matrix(parent * Transform2D(angle, joint))
	var dest := Rect2(-pivot * 2.5, src.size * 2.5)
	canvas.draw_texture_rect_region(_parts, dest, Rect2(_base + src.position, src.size), tint)
	if _rare.a > 0:
		canvas.draw_texture_rect_region(_parts, dest, Rect2(_mask + src.position, src.size), _rare * tint)

func paint(canvas: CanvasItem, cat: Dictionary, motion: Texture2D, zoom: float, lift: float) -> void:
	var sign_x := -1.0 if cat.facing < 0 else 1.0
	var s := zoom * DRAW_SCALE
	var grip: Vector2 = cat.pos - Vector2(26 * sign_x, 263 + 72 * lift) * s
	var root := Transform2D(0, Vector2(sign_x, 1.0) * s, 0, grip)
	var t: float = cat.phase * TAU
	var kick := sin(t * 2) * lift
	var swing := sin(t) * lift
	var body := root.rotated_local(.042 * swing)
	_piece(canvas, body, TAIL, Vector2(70, 20), Vector2(-7, 132), .11 * swing)
	_piece(canvas, body, PAW, Vector2(13, 10), Vector2(54, 157 + 5 * kick), -.07 + .09 * kick, FAR)
	_piece(canvas, body, PAW, Vector2(13, 10), Vector2(-6, 166 - 5 * kick), .08 - .10 * kick)
	_piece(canvas, body, PAW, Vector2(13, 10), Vector2(91, 82 - 6 * kick), -.14 - .11 * kick, FAR)
	_piece(canvas, body, BODY, Vector2(20, 8), Vector2.ZERO)
	_piece(canvas, body, PAW, Vector2(13, 10), Vector2(3, 96 + 6 * kick), .03 + .12 * kick)
	_piece(canvas, body, BIB, Vector2(20, 0), Vector2(6, 19))

	# Keep the original open-eyed face, including bred coats and mirrored eyes.
	canvas.draw_set_transform_matrix(root * Transform2D(.29, Vector2.ONE * 2.72, 0, Vector2(109, 39)))
	canvas.draw_colored_polygon(_face, Color.WHITE, _uv, motion)
	if cat.rare.a > 0:
		canvas.draw_colored_polygon(_face, cat.rare, _rare_uv, motion)
	if cat.eyes >= 0:
		canvas.draw_texture_rect_region(motion, Rect2(-Cat.EYE_SIZE * .5, Cat.EYE_SIZE), Cat.eye_region(Cat.STANDING_START, sign_x))
	canvas.draw_set_transform_matrix(root)
	canvas.draw_texture_rect_region(_parts, Rect2(-Vector2(89, 101) / .82, HAND.size / .82), Rect2(_hand, HAND.size))
	if lift > .5:
		var glint := Color(1, 1, 1, (lift - .5) * (1.4 + .6 * swing))
		canvas.draw_texture_rect_region(_parts, Rect2(178, -45, 27, 33), Rect2(_hand + Vector2(131, 1), Vector2(26, 32)), glint)
		canvas.draw_texture_rect_region(_parts, Rect2(124, 157, 25, 32), Rect2(_hand + Vector2(130, 35), Vector2(24, 23)), glint)
	canvas.draw_set_transform(Vector2.ZERO)
