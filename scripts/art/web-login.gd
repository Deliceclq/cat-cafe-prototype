extends SceneTree


func _init() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.size() != 2 or paths[0] == paths[1]:
		printerr("Expected separate input and output PNG paths")
		quit(1)
		return

	# Reuse the same half-resolution level the 720 x 1280 Web canvas samples.
	var image := Image.load_from_file(paths[0])
	if image == null or image.get_size() != Vector2i(1584, 2816) or image.generate_mipmaps() != OK:
		printerr("Expected a 1584 x 2816 login background for --mobile-login")
		quit(1)
		return
	var pixels := image.get_data().slice(image.get_mipmap_offset(1), image.get_mipmap_offset(2))
	var reduced := Image.create_from_data(792, 1408, false, image.get_format(), pixels)
	if reduced == null or reduced.save_png(paths[1]) != OK:
		printerr("Could not prepare the mobile login background")
		quit(1)
		return
	quit()
