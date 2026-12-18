extends SceneTree
# E24b: AMD FSR 3 frame generation (Viewport.frame_generation with SCALING_3D_MODE_FSR3), on the main window.
#   godot --path . --rendering-driver vulkan -s fg.gd     -> "fg_check ok"
# A white box on a dark background moves by a fixed step every frame (the same positions in every run).
# 1. Generated frames are presented: about one per rendered frame once running.
# 2. The generated frame lies between the two rendered ones: the box's centre is half-way (the HUD-less image and
#    the motion vectors drive it), the box keeps its size and brightness.
# 3. The UI (a Label drawn over the 3D view) is in the generated frame, where it is in the rendered one.
# 4. Box stopped: the generated frame equals the rendered one.
# 5. Off: no more generated frames.

var fails := PackedStringArray()
var cam: Camera3D
var box: MeshInstance3D
var label: Label
const STEP := 0.05 # m per frame

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

# The last generated frame (RGBA16F) as an Image.
func _generated() -> Image:
	var rid := RenderingServer.get_frame_generation_output_texture(0)
	if not rid.is_valid():
		return null
	var rd := RenderingServer.get_rendering_device()
	var fmt := rd.texture_get_format(rid)
	var data := rd.texture_get_data(rid, 0)
	return Image.create_from_data(fmt.width, fmt.height, false, Image.FORMAT_RGBAH, data)

# Centroid (x) and area of the bright pixels in a horizontal band.
func _blob(img: Image, y0: int, y1: int) -> Vector3:
	var sx := 0.0
	var n := 0.0
	var lum := 0.0
	for y in range(maxi(y0, 0), mini(y1, img.get_height())):
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.r > 0.5 and c.g > 0.5:
				sx += x
				n += 1.0
				lum += c.r
	return Vector3(sx / maxf(n, 1.0), n, lum / maxf(n, 1.0))

func _box_px() -> float:
	return cam.unproject_position(box.global_position).x

func _initialize() -> void:
	var vp := root
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR3
	vp.scaling_3d_scale = 0.67
	vp.msaa_3d = Viewport.MSAA_DISABLED

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.3, 0.3)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(1, 1, 1)
	box = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.4, 0.4, 0.4)
	box.mesh = bm
	box.material_override = white
	root.add_child(box)

	cam = Camera3D.new()
	cam.position = Vector3(0, 0, 3)
	root.add_child(cam)
	cam.current = true

	# The UI: a green label in the lower left.
	label = Label.new()
	label.text = "UI 12345"
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color(0, 1, 0))
	label.position = Vector2(20, 230)
	root.add_child(label)

	_run.call_deferred()

func _run() -> void:
	await _frames(10)
	print("fg: renderer ", RenderingServer.get_current_rendering_method(), ", ", RenderingServer.get_video_adapter_name(), ", window ", DisplayServer.window_get_size(), ", viewport ", root.get_visible_rect().size)

	# Off first: no generated frames.
	root.frame_generation = false
	await _frames(20)
	_check(RenderingServer.get_frame_generation_presented_count(0) == 0, "no generated frames while off")

	root.frame_generation = true
	box.position = Vector3(-1.0, 0, 0)
	await _frames(30)
	var before := RenderingServer.get_frame_generation_presented_count(0)
	# 1. Moving: one generated frame per rendered frame.
	var xs := []
	var cy0 := int(cam.unproject_position(Vector3(0, 0, 0)).y)
	for i in 30:
		box.position.x = -1.0 + STEP * i
		await _frames(1)
		if i >= 28:
			# The rendered frames themselves (the render target is what the screen gets, same size here).
			xs.append(_blob(_mshot(root), cy0 - 25, cy0 + 25).x)
		else:
			xs.append(_box_px())
	var after := RenderingServer.get_frame_generation_presented_count(0)
	print("fg: generated frames presented %d over 30 rendered" % (after - before))
	_check(after - before >= 24, "generated frames are presented (about one per frame)")

	# 2. The last generated frame: between the last two positions.
	var img := _generated()
	_check(img != null, "the generated frame can be read")
	if img:
		var h := img.get_height()
		var cy := int(cam.unproject_position(box.global_position).y * h / float(root.get_visible_rect().size.y))
		var sx := float(img.get_width()) / root.get_visible_rect().size.x
		var blob := _blob(img, cy - 25, cy + 25)
		var prev: float = xs[xs.size() - 2] * sx # Measured on the rendered images (window = viewport size here).
		var cur: float = xs[xs.size() - 1] * sx
		print("fg: box centre previous %.1f, current %.1f, generated %.1f (area %d px, brightness %.2f)" % [prev, cur, blob.x, blob.y, blob.z])
		_check(blob.y > 50, "the box is in the generated frame")
		_check(absf(blob.x - (prev + cur) * 0.5) < 0.3 * absf(cur - prev) + 1.0, "the generated frame is half-way")
		# 3. The UI.
		var ui := 0
		for y in range(int(225 * sx), mini(int(275 * sx), h)):
			for x in range(int(15 * sx), mini(int(160 * sx), img.get_width())):
				var c := img.get_pixel(x, y)
				if c.g > 0.6 and c.r < 0.3:
					ui += 1
		print("fg: UI pixels in the generated frame %d" % ui)
		_check(ui > 30, "the UI is in the generated frame")
		img.save_png(OS.get_temp_dir().path_join("fg_generated.png"))

	# 4. Stopped.
	await _frames(10)
	img = _generated()
	if img:
		var h2 := img.get_height()
		var cy2 := int(cam.unproject_position(box.global_position).y * h2 / float(root.get_visible_rect().size.y))
		var sx2 := float(img.get_width()) / root.get_visible_rect().size.x
		var still := _blob(img, cy2 - 25, cy2 + 25)
		var rendered := _blob(_mshot(root), cy2 - 25, cy2 + 25)
		print("fg: stopped: rendered box %.1f (%d px), generated %.1f (%d px)" % [rendered.x * sx2, rendered.y, still.x, still.y])
		_check(absf(still.x - rendered.x * sx2) < 1.0 and absf(still.y - rendered.y) < 0.1 * rendered.y, "a still box stays where it is")

	# 5. Off again.
	root.frame_generation = false
	await _frames(10)
	var off0 := RenderingServer.get_frame_generation_presented_count(0)
	await _frames(20)
	_check(RenderingServer.get_frame_generation_presented_count(0) == off0, "no generated frames after turning it off")

	if fails.is_empty():
		print("fg_check ok")
	else:
		print("fg_check FAILED: ", ", ".join(fails))
	quit()


# Mariner e2e: with MARINER_SHOTS set (run_e2e.ps1 -Shots), every frame the scene reads back is also saved there as
# <scene>_<NN>.png (at most 60 per scene) - the pictures of the feature table in the README.
var _mshot_count := 0

func _mshot(v: Viewport) -> Image:
	var img := v.get_texture().get_image()
	var dir := OS.get_environment("MARINER_SHOTS")
	if dir != "" and img != null and _mshot_count < 60:
		DirAccess.make_dir_recursive_absolute(dir)
		var scene: String = (get_script() as Script).resource_path.get_file().get_basename()
		img.save_png(dir.path_join("%s_%02d.png" % [scene, _mshot_count]))
		_mshot_count += 1
	return img
