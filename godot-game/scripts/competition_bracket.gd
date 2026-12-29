extends Control
## Compact eight-cat bracket used by the competition sheet.

const Flat = preload("res://scripts/flat_ui.gd")

var data: Dictionary = {}

func setup(value: Dictionary) -> void:
	data = value
	custom_minimum_size = Vector2(578, 690)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()

func _short(value: String, length := 5) -> String:
	return value if value.length() <= length else value.left(length - 1) + "…"

func _draw() -> void:
	var width := size.x if size.x > 0 else 578.0
	var font := Flat.font()
	var entrants: Array = data.get("entrants", []) if data.get("entrants", []) is Array else []
	while entrants.size() < 8:
		entrants.append("挑战者 %d" % (entrants.size() + 1))
	var matches: Array = data.get("matches", []) if data.get("matches", []) is Array else []
	var finished := bool(data.get("finished", false))
	var eliminated := String(data.get("eliminated", ""))
	var portraits: Array = data.get("portraits", []) if data.get("portraits", []) is Array else []
	var trophy := Vector2(width * .5, 31)
	draw_style_box(Flat.box("ffd477", 8, "8a6046", 3), Rect2(trophy + Vector2(-18, -17), Vector2(36, 27)))
	draw_arc(trophy + Vector2(-18, -6), 12, PI * .5, PI * 1.5, 14, Color("8a6046"), 4.0)
	draw_arc(trophy + Vector2(18, -6), 12, -PI * .5, PI * .5, 14, Color("8a6046"), 4.0)
	draw_line(trophy + Vector2(0, 10), trophy + Vector2(0, 20), Color("8a6046"), 5.0)
	draw_line(trophy + Vector2(-16, 22), trophy + Vector2(16, 22), Color("8a6046"), 5.0)
	draw_string(font, Vector2(width * .5 - 70, 70), "★  冠军奖杯  ★", HORIZONTAL_ALIGNMENT_CENTER, 140, 20, Color("754a35"))
	var x0 := 17.0
	var gap := (width - 34.0) / 8.0
	var y_bottom := 610.0
	var y_r1 := 480.0
	var y_r2 := 335.0
	var y_final := 190.0
	var line_color := Color("c9bca8")
	for i in 4:
		var left := x0 + gap * (i * 2 + .5)
		var right := x0 + gap * (i * 2 + 1.5)
		var mid := (left + right) * .5
		draw_line(Vector2(left, y_bottom - 24), Vector2(left, y_r1 + 24), line_color, 3.0)
		draw_line(Vector2(right, y_bottom - 24), Vector2(right, y_r1 + 24), line_color, 3.0)
		draw_line(Vector2(left, y_r1 + 24), Vector2(right, y_r1 + 24), line_color, 3.0)
		draw_line(Vector2(mid, y_r1 + 24), Vector2(mid, y_r1), line_color, 3.0)
	for i in 2:
		var left := x0 + gap * (i * 4 + 1.5)
		var right := x0 + gap * (i * 4 + 3.5)
		var mid := (left + right) * .5
		draw_line(Vector2(left, y_r1 - 24), Vector2(left, y_r2 + 24), line_color, 3.0)
		draw_line(Vector2(right, y_r1 - 24), Vector2(right, y_r2 + 24), line_color, 3.0)
		draw_line(Vector2(left, y_r2 + 24), Vector2(right, y_r2 + 24), line_color, 3.0)
		draw_line(Vector2(mid, y_r2 + 24), Vector2(mid, y_r2), line_color, 3.0)
	var center := width * .5
	draw_line(Vector2(center - gap * 2, y_r2 - 24), Vector2(center - gap * 2, y_final + 24), line_color, 3.0)
	draw_line(Vector2(center + gap * 2, y_r2 - 24), Vector2(center + gap * 2, y_final + 24), line_color, 3.0)
	draw_line(Vector2(center - gap * 2, y_final + 24), Vector2(center + gap * 2, y_final + 24), line_color, 3.0)
	draw_line(Vector2(center, y_final + 24), Vector2(center, y_final + 8), line_color, 3.0)
	draw_string(font, Vector2(7, y_bottom - 42), "参赛猫", HORIZONTAL_ALIGNMENT_LEFT, 70, 16, Color("786b5d"))
	draw_string(font, Vector2(7, y_r1 - 42), "八强", HORIZONTAL_ALIGNMENT_LEFT, 70, 16, Color("786b5d"))
	draw_string(font, Vector2(7, y_r2 - 42), "四强", HORIZONTAL_ALIGNMENT_LEFT, 70, 16, Color("786b5d"))
	draw_string(font, Vector2(7, y_final - 40), "决赛", HORIZONTAL_ALIGNMENT_LEFT, 70, 16, Color("786b5d"))
	for i in 8:
		var x := x0 + gap * (i + .5)
		var is_player := i == 0 or String(entrants[i]) == String(data.get("cat_name", ""))
		var muted := finished and is_player and eliminated != "冠军"
		_draw_node(Vector2(x, y_bottom), _short(String(entrants[i])), is_player, muted, font, 14,
			portraits[i] if i < portraits.size() else null)
	for i in 4:
		var won := i == 0 and matches.size() > 0 and bool(matches[0].get("won", false))
		_draw_node(Vector2(x0 + gap * (i * 2 + 1.0), y_r1), "晋级" if won else "对战", won, matches.size() > 0 and i == 0 and not won, font, 13)
	for i in 2:
		var won := i == 0 and matches.size() > 1 and bool(matches[1].get("won", false))
		_draw_node(Vector2(x0 + gap * (i * 4 + 2.0), y_r2), "晋级" if won else "对战", won, matches.size() > 1 and i == 0 and not won, font, 13)
	_draw_node(Vector2(center, y_final), "冠军" if finished and eliminated == "冠军" else "决赛", finished and eliminated == "冠军", finished and eliminated != "冠军", font, 15)
	if finished:
		var reward := int(data.get("reward", 0))
		var reward_text := "奖励已领取  +%d 金币" % reward if reward > 0 else "奖励已领取"
		draw_string(font, Vector2(width * .5 - 150, 674), reward_text, HORIZONTAL_ALIGNMENT_CENTER, 300, 19, Color("6f4b35"))

func _draw_node(center: Vector2, label: String, highlight: bool, muted: bool, font: Font, pts: int, portrait: Texture2D = null) -> void:
	var fill := Color("d9efe5") if highlight else (Color("e9e1d4") if muted else Color("fffaf0"))
	var stroke := Color("69a98e") if highlight else (Color("b5a79a") if muted else Color("d6c6ac"))
	draw_circle(center, 24.0, fill)
	draw_arc(center, 24.0, 0, TAU, 28, stroke, 3.0)
	if portrait:
		draw_texture_rect(portrait, Rect2(center - Vector2(18, 22), Vector2(36, 36)), false)
	draw_string(font, center + Vector2(-34, 42), label, HORIZONTAL_ALIGNMENT_CENTER, 68, pts, Color("806d5b") if muted else Color("443b35"))
