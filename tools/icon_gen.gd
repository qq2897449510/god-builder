extends SceneTree
func _initialize() -> void:
	var svg := FileAccess.get_file_as_string("res://icon.svg")
	var img := Image.new()
	var err := img.load_svg_from_string(svg, 1.0)
	if err != OK:
		push_error("svg load failed %d" % err)
		quit(1)
		return
	img.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	img.save_png("res://icon.png")
	print("[ICON] ", img.get_width(), "x", img.get_height())
	quit(0)
