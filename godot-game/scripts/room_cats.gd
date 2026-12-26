extends Control
## The panorama shows the actual roster. No independent cat data is saved here.
const Roster = preload("res://scripts/cat_roster.gd")
const SIZE := Vector2(140, 142)
const SPOTS := [
	Vector2(1168, 977), Vector2(1008, 786), Vector2(1220, 766),
	Vector2(972, 1000), Vector2(1300, 918), Vector2(803, 837), Vector2(1480, 772),
	Vector2(681, 1000), Vector2(1614, 960), Vector2(520, 774), Vector2(1760, 800),
	Vector2(398, 978), Vector2(1900, 988), Vector2(2032, 830)
]
var _visible_cats := []
var _regions := {}
var _previous := []

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func refresh(room: String, furniture: Array[Rect2]) -> void:
	var owners := []
	for cat in GameState.cats:
		if bool(cat.at_cafe) == (room == "cafe") and not cat.get("treatment", false) and not cat.dispatching:
			owners.append([int(cat.id), Roster.coat_for(cat)])
	var stamp := [room, owners, furniture]
	if stamp == _previous:
		return
	_previous = stamp
	_visible_cats.clear()
	var spots := SPOTS.duplicate()
	if room == "house":
		spots[0] = Vector2(1031, 700)
		spots[1] = Vector2(1208, 887)
		spots[2] = Vector2(997, 969)
		spots[3] = Vector2(1275, 543)
		spots[4] = Vector2(1066, 499)
	# Prefer clear patches of floor. Moving a piece of furniture can displace
	# a cat to another spot but never changes which room the cat belongs to.
	for i in range(3, 19, 2):
		spots.append(Vector2(130 + i * 92, 1090))
	for cat in owners:
		var best := 0
		var least := INF
		for i in spots.size():
			var pos: Vector2 = spots[i]
			var area := Rect2(pos - Vector2(SIZE.x*.5, SIZE.y), SIZE).grow(-10)
			var overlap := 0.0
			for item in furniture:
				overlap += area.intersection(item).get_area()
			for placed in _visible_cats:
				overlap += area.intersection(placed.rect).get_area()
			if overlap < least:
				least = overlap
				best = i
			if least == 0.0:
				break
		if spots.is_empty():
			break
		var feet: Vector2 = spots.pop_at(best)
		var coat: String = cat[1]
		if not _regions.has(coat):
			var part := AtlasTexture.new()
			part.atlas = Roster.SHEET
			part.region = Roster.REGIONS[coat]
			part.filter_clip = true
			_regions[coat] = part
		_visible_cats.append({"id": cat[0], "texture": _regions[coat],
			"rect": Rect2(feet - Vector2(SIZE.x*.5, SIZE.y), SIZE)})
	_visible_cats.sort_custom(func(a,b): return a.rect.end.y < b.rect.end.y)
	queue_redraw()

func _draw() -> void:
	for cat in _visible_cats:
		var rect: Rect2 = cat.rect
		draw_set_transform(Vector2(rect.get_center().x, rect.end.y - 13), 0.0, Vector2(1,.21))
		for i in 5:
			draw_circle(Vector2.ZERO, 60 - i * 5, Color("54261318"), true, -1, true)
		draw_set_transform(Vector2.ZERO)
		draw_texture_rect(cat.texture, rect, false)
