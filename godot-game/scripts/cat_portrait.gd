extends TextureRect
## A standing portrait is independent of the cat's activity in either room.
## All eight poses were rendered with the same camera and paw positions.
const VariantArt := preload("res://scripts/cat_variant.gd")
const WebArt := preload("res://scripts/web_art.gd")
const Cycle := preload("res://scripts/standing_cycle.gd")
const Flat := preload("res://scripts/flat_ui.gd")
const PAGE_SIZE := Vector2i(1920, 2688)
const SINGLE_SIZE := Vector2i(384, 896)
const MOTION_SIZE := Vector2i(1536, 1792)
const STILL := -1
const MOTION_CACHE := 4
static var _sheets: Dictionary[int, Texture2D] = {}
static var _portraits: Dictionary[int, Texture2D] = {}
static var _motions: Dictionary[int, Texture2D] = {}
static var _loading := {}
static var _retry_at := {}
static var _files
static var _pending_art: Image

var coat: int
var neutral: Texture2D
var _rare: Color
var _eyes: int
var _time := 0.0
var _frames: Array[Texture2D] = []
var _avatar := false

static func _static_init() -> void:
	if OS.has_feature("web"):
		_files = JavaScriptBridge.get_interface("catMotion")

static func _page(page: int) -> Texture2D:
	if not _sheets.has(page):
		var sheet: Texture2D = load("res://assets/ui/cat_roster/profiles/profile-%d.png" % page)
		if Vector2i(sheet.get_size()) != PAGE_SIZE:
			var thumb := ImageTexture.create_from_image(sheet.get_image())
			thumb.set_size_override(PAGE_SIZE)
			sheet = thumb
		_sheets[page] = sheet
	return _sheets[page]

static func _store(cache: Dictionary, id: int, sheet: Texture2D, limit: int) -> Texture2D:
	cache.erase(id)
	if cache.size() >= limit:
		cache.erase(cache.keys()[0])
	cache[id] = sheet
	return sheet

static func _fetch(key: String, id: int, target: ImageTexture = null) -> void:
	if _loading.has(key) or Time.get_ticks_msec() < int(_retry_at.get(key, 0)):
		return
	# Keep the in-flight target alive even if a rapid market refresh evicts it.
	_loading[key] = target
	var image := await WebArt.fetch(_files[key], SINGLE_SIZE if target else MOTION_SIZE)
	if image:
		if target:
			target.set_image(image)
			_store(_portraits, id, target, 16)
		else:
			_store(_motions, id, ImageTexture.create_from_image(image), MOTION_CACHE)
		_retry_at.erase(key)
	else:
		if target:
			# A failed request must not strand the card on a loading symbol.
			target.set_image(_thumbnail(id))
			target.set_size_override(SINGLE_SIZE)
		_retry_at[key] = Time.get_ticks_msec() + 30000
	_loading.erase(key)

static func _single(id: int) -> Texture2D:
	# The three starter coats are already sharp even on a cold, offline roster.
	var key := "p%d" % id
	if _loading.has(key):
		return _loading[key]
	if _portraits.has(id):
		var cached := _portraits[id]
		if _retry_at.has(key):
			_fetch(key, id, cached)
		return _store(_portraits, id, cached, 16)
	var path := "res://assets/ui/cat_roster/starters/cat-%d.png" % id
	if ResourceLoader.exists(path):
		var starter: Image = load(path).get_image()
		starter.generate_mipmaps()
		return _store(_portraits, id, ImageTexture.create_from_image(starter), 16)
	# Keep a crisp, compact paw while the very first download is in flight.
	# The same ImageTexture is upgraded in place in every open view. The
	# lower two layers stay empty until the actual coat and eyes are ready.
	if not _pending_art:
		var paw := Flat.icon("paw").get_image()
		paw.convert(Image.FORMAT_RGBA8)
		_pending_art = Image.create_empty(192, 448, false, Image.FORMAT_RGBA8)
		paw.resize(64, 64, Image.INTERPOLATE_LANCZOS)
		_pending_art.blit_rect(paw, Rect2i(0, 0, 64, 64), Vector2i(64, 64))
		_pending_art.generate_mipmaps()
	var texture := ImageTexture.create_from_image(_pending_art)
	texture.set_size_override(SINGLE_SIZE)
	_store(_portraits, id, texture, 16)
	_fetch(key, id, texture)
	return texture

static func _thumbnail(id: int) -> Image:
	var source := _page(id / 15).get_image()
	var cell := Vector2i(id % 5, id / 5 % 3)
	var small := Image.create_empty(64, 150, false, Image.FORMAT_RGBA8)
	for layer in 2:
		var start := cell * 64 + Vector2i(0, layer * 192)
		small.blit_rect(source, Rect2i(start, Vector2i(64, 64)), Vector2i(0, layer * 64))
	var eyes_at := Vector2i(cell.x * 32, 384 + roundi(cell.y * 128.0 / 6.0))
	small.blit_rect(source, Rect2i(eyes_at, Vector2i(32, 21)), Vector2i(0, 128))
	return small

static func _region(sheet: Texture2D, position: Vector2, id: int, rare: Color, eyes: int, frame := STILL) -> Texture2D:
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(position, VariantArt.PORTRAIT_SIZE)
	atlas.filter_clip = true
	if rare.a == 0 and eyes < 0:
		return atlas
	return VariantArt.new(atlas, id, rare, eyes, frame)

static func portrait(id: int, rare: Color, eyes: int, hd: bool) -> Texture2D:
	if hd and _files != null and _files["p%d" % id] is String:
		return _region(_single(id), Vector2.ZERO, id, rare, eyes)
	var position := Vector2(id % 5, id / 5 % 3) * VariantArt.PORTRAIT_SIZE
	return _region(_page(id / 15), position, id, rare, eyes)

static func prepare(id: int) -> void:
	if _files != null and _files["p%d" % id] is String:
		_single(id)

static func pose_at(seconds: float) -> int:
	# The full-resolution initial portrait supplies frame 0.
	return Cycle.frame_at(seconds) - 1

func setup(id: int, rare: Color, eyes: int, avatar := false) -> void:
	coat = id
	_rare = rare
	_eyes = eyes
	_avatar = avatar
	expand_mode = EXPAND_IGNORE_SIZE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	stretch_mode = STRETCH_KEEP_ASPECT_CENTERED
	neutral = portrait(id, rare, eyes, true)
	texture = neutral
	visibility_changed.connect(func(): set_process(is_visible_in_tree()))

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _avatar and not get_global_rect().intersects(get_viewport_rect()):
		if not _frames.is_empty():
			texture = neutral
			_frames.clear()
			_time = 0.0
		return
	_time = fposmod(_time + delta, Cycle.PERIOD)
	if _frames.is_empty():
		var key := "i%d" % coat
		# Let rapid swipes pass without fetching motion sheets for skipped cats.
		if not _motions.has(coat):
			if _files != null:
				if _time >= (0.55 if _avatar else 0.12) and not _loading.has(key) and _files[key] is String:
					_fetch(key, coat)
				return
			_store(_motions, coat, load("res://assets/ui/cat_roster/idle/idle-%d.png" % coat), MOTION_CACHE)
		var sheet := _motions[coat]
		for slot in Cycle.FRAMES:
			var origin := Vector2((slot % 4) * SINGLE_SIZE.x, (slot / 4) * SINGLE_SIZE.y)
			_frames.append(_region(sheet, origin, coat, _rare, _eyes, slot))
	var frame := pose_at(_time + (coat * 0.67 if _avatar else 0.0))
	# Never swap an already-sharp pose back to a still-downloading thumbnail.
	var still_key := "p%d" % coat
	if frame == STILL and (_loading.has(still_key) or _retry_at.has(still_key)):
		frame = 0
	var next := neutral if frame == STILL else _frames[frame]
	if texture != next:
		texture = next
