extends RefCounted
## Transparent café guests, anchored at the soles. All timing is visual only.
const SHEET := preload("res://assets/ui/cafe_guests/guests.png")
const ROW := {"regular": 0, "cat_lover": 1, "photo": 2, "vip": 3}
const CELL := Vector2(184, 216)
const ORIGIN := Vector2(66, 210)
const DRINK := [14, 14, 15, 16, 16, 16, 15, 14]

static func _frame(action: String, phase: float) -> int:
	match action:
		"walk":
			return 2 + posmod(floori(phase * 10.0), 8)
		"pet":
			return 10 + posmod(floori(phase * 3.75), 4)
		"drink":
			return DRINK[posmod(floori(phase * 3.0), DRINK.size())]
		"pay":
			return 17
		_:
			return 1 if fposmod(phase, 3.4) > 3.22 else 0

static func paint(canvas: Control, pos: Vector2, kind: String, action: String, facing: float,
		phase: float, scale_factor: float = 1.0, opacity := 1.0) -> void:
	var frame := _frame(action, phase)
	var cell := Vector2(frame % 9, int(ROW.get(kind, 0)) * 2 + int(frame >= 9))
	var breath := 1.0 if action == "walk" else 1.0 + 0.008 * sin(phase * 3.1)
	canvas.draw_set_transform(pos, 0.0, scale_factor * Vector2(-1 if facing < 0 else 1, breath))
	canvas.draw_texture_rect_region(SHEET, Rect2(-ORIGIN, CELL), Rect2(cell * CELL, CELL), Color(1, 1, 1, opacity))
	canvas.draw_set_transform(Vector2.ZERO)
