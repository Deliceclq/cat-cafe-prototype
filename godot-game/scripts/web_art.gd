extends RefCounted
## Validate complete WebP responses before handing any bytes to the decoder.
## The base texture is always usable, even on an interrupted download.

static func decode(result: int, code: int, bytes: PackedByteArray, sizes: Array, lossy := false) -> Image:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or bytes.size() < 25 \
			or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.decode_u32(4) != bytes.size() - 8:
		return null
	var format := bytes.slice(8, 16).get_string_from_ascii()
	if format != "WEBPVP8L" and not (lossy and format == "WEBPVP8 "):
		return null
	var image := Image.new()
	if image.load_webp_from_buffer(bytes) != OK or image.get_size() not in sizes:
		return null
	return image

# Keep the same texture reference in already visible panels and sprites.
static func upgrade(url: String, texture: ImageTexture, size: Vector2i) -> bool:
	var image := await fetch(url, size)
	if not image:
		return false
	texture.set_image(image)
	return true

static func fetch(url: String, size: Vector2i) -> Image:
	var request := HTTPRequest.new()
	request.timeout = 30.0
	request.body_size_limit = 2 * 1024 * 1024
	GameState.add_child(request)
	for attempt in 3:
		if attempt:
			await request.get_tree().create_timer(float(attempt * attempt)).timeout
		if request.request(url) != OK:
			continue
		var response: Array = await request.request_completed
		var image := decode(response[0], response[1], response[3], [size])
		if image:
			image.fix_alpha_edges()
			image.generate_mipmaps()
			request.queue_free()
			return image
	request.queue_free()
	return null
