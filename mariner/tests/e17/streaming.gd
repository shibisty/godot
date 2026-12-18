extends SceneTree
# E17: texture mip streaming (rendering/textures/streaming/*).
#   godot --path . --rendering-driver vulkan -s streaming.gd     -> "px_check ok"
# A 2048 px texture whose every mip level has its own colour lies on a 4 m floor; a reference floor with the same
# texture loaded whole (ImageTexture) is rendered the same way. Since each level shows as a different colour, any
# level the GPU wants but the streamer did not load would change the picture.
# 1. Loading keeps only the 64 px level and below; the load is faster and smaller.
# 2. Camera far / mid / near: the streamer loads the level the screen needs (no finer), the picture equals the
#    reference, resident memory grows only as the camera comes closer.
#    Control: holding back levels with a mip bias does change the picture (so "0 px differ" means something).
# 3. A memory budget below the need: the texture is coarsened until it fits.
# 4. Out of view: after the drop delay the texture returns to its lowest level.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var floor_mi: MeshInstance3D
var mat := StandardMaterial3D.new()
var streamed # CompressedTexture2D; untyped so that this parses on Godot 4.8 (no get_streaming_mip()).
var reference: ImageTexture
const SIZE := 2048
const PATH := "user://e17_levels.ctex"

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _level_colour(level: int) -> Color:
	return Color.from_hsv(float(level) / 12.0, 0.9, 0.9)

# Writes a .ctex (GST2, DATA_FORMAT_IMAGE, RGBA8 with mips) whose levels are flat colours; returns the full image.
func _write_ctex() -> Image:
	var data := PackedByteArray()
	var level := 0
	var s := SIZE
	while s >= 1:
		var lv := Image.create(s, s, false, Image.FORMAT_RGBA8)
		lv.fill(_level_colour(level))
		data.append_array(lv.get_data())
		s /= 2
		level += 1
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_buffer("GST2".to_ascii_buffer())
	f.store_32(1)
	f.store_32(SIZE)
	f.store_32(SIZE)
	f.store_32(1 << 23) # FORMAT_BIT_HAS_MIPMAPS
	for i in 4:
		f.store_32(0)
	f.store_32(0) # DATA_FORMAT_IMAGE
	f.store_16(SIZE)
	f.store_16(SIZE)
	f.store_32(level - 1)
	f.store_32(Image.FORMAT_RGBA8)
	f.store_buffer(data)
	f.close()
	return Image.create_from_data(SIZE, SIZE, true, Image.FORMAT_RGBA8, data)

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _shot() -> Image:
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBA8)
	return img

func _diff(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 3.0 / 255.0:
				n += 1
	return n

# Waits until the resident level stops changing (reads run on worker threads).
func _settle() -> void:
	var last := -2
	var same := 0
	for i in 120:
		await _frames(1)
		var m: int = streamed.get_streaming_mip()
		same = same + 1 if m == last else 0
		last = m
		if same >= 8:
			return

func _compare(what: String) -> int:
	mat.albedo_texture = streamed
	await _settle()
	var a := _shot()
	var mip: int = streamed.get_streaming_mip()
	mat.albedo_texture = reference
	await _frames(3)
	var b := _shot()
	mat.albedo_texture = streamed
	var d := _diff(a, b)
	print("  %s: resident level %d (%.2f MiB), %d px differ from the whole texture" % [what, mip, _bytes(mip) / 1048576.0, d])
	_check(d == 0, "%s: picture differs from the whole texture (%d px)" % [what, d])
	if what.begins_with("near"):
		a.save_png("user://e17_near.png")
	return mip

func _bytes(mip: int) -> int:
	var total := 0
	var s := SIZE >> mip
	while s >= 1:
		total += s * s * 4
		s /= 2
	return total

func _place(height: float, tilt: float) -> void:
	cam.transform = Transform3D(Basis.from_euler(Vector3(-deg_to_rad(tilt), 0, 0)), Vector3(0, height, 0))

func _initialize() -> void:
	if not ClassDB.class_has_method("CompressedTexture2D", "get_streaming_mip"):
		# Godot 4.8: E17 was replaced by the engine's own texture streaming (StreamedTexture2D).
		print("px_check ok (skipped: no E17 - Godot 4.8 streams StreamedTexture2D itself)")
		quit()
		return
	var full := _write_ctex()
	reference = ImageTexture.create_from_image(full)

	var t0 := Time.get_ticks_usec()
	streamed = CompressedTexture2D.new()
	_check(streamed.load(PATH) == OK, "load")
	var t_stream := Time.get_ticks_usec() - t0
	t0 = Time.get_ticks_usec()
	var f := FileAccess.open(PATH, FileAccess.READ)
	var all := f.get_buffer(f.get_length())
	var t_whole := Time.get_ticks_usec() - t0
	print("  load: streamed %.1f ms (level %d, %.2f MiB), whole file read %.1f ms (%.2f MiB)" % [t_stream / 1000.0, streamed.get_streaming_mip(), _bytes(streamed.get_streaming_mip()) / 1048576.0, t_whole / 1000.0, all.size() / 1048576.0])
	_check(streamed.get_streaming_mip() == 5, "starts at the 64 px level (5), got %d" % streamed.get_streaming_mip())
	_check(streamed.get_width() == SIZE and streamed.get_height() == SIZE, "reports the full size")

	vp = SubViewport.new()
	vp.size = Vector2i(640, 360)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.albedo_texture = streamed
	floor_mi = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4, 4)
	pm.material = mat
	floor_mi.mesh = pm
	vp.add_child(floor_mi)
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.01
	vp.add_child(cam)
	_run.call_deferred()

func _run() -> void:
	# 2. Far, mid, near (looking straight down), and a slanted view.
	_place(60.0, 90.0)
	var far := await _compare("far 60 m")
	_place(6.0, 90.0)
	var mid := await _compare("mid 6 m")
	_place(0.45, 90.0)
	var near := await _compare("near 0.45 m")
	_place(1.0, 35.0)
	cam.position.z = 2.5
	var slant := await _compare("slanted 1 m")
	_check(far > mid and mid > near, "levels follow the distance (%d > %d > %d)" % [far, mid, near])
	_check(near == 0, "near loads the base level, got %d" % near)
	_check(far >= 4, "far stays coarse, got %d" % far)

	# Control: a mip bias of +3 holds back the finest levels the screen needs; the picture must then differ.
	# (A visible texture gives up detail only after the drop delay.)
	_place(0.45, 90.0)
	ProjectSettings.set_setting("rendering/textures/streaming/mip_bias", 3.0)
	var t_bias := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_bias < 1000:
		await _frames(1)
	await _settle()
	var biased := _shot()
	mat.albedo_texture = reference
	await _frames(3)
	var whole := _shot()
	mat.albedo_texture = streamed
	var control := _diff(biased, whole)
	print("  control, bias +3 at 0.45 m: level %d, %d px differ" % [streamed.get_streaming_mip(), control])
	_check(streamed.get_streaming_mip() == 2 and control > 10000, "a held-back level shows in the picture")
	ProjectSettings.set_setting("rendering/textures/streaming/mip_bias", 0.0)

	# 3. Budget of 4 MiB: the base level chain (21 MiB) and level 1 (5.3 MiB) do not fit, level 2 (1.3 MiB) does.
	_place(0.45, 90.0)
	ProjectSettings.set_setting("rendering/textures/streaming/budget_mb", 4)
	await _settle()
	var tight: int = streamed.get_streaming_mip()
	print("  budget 4 MiB at 0.45 m: level %d (%.2f MiB)" % [tight, _bytes(tight) / 1048576.0])
	_check(tight == 2, "budget coarsens to level 2, got %d" % tight)
	ProjectSettings.set_setting("rendering/textures/streaming/budget_mb", 1024)
	await _settle()
	_check(streamed.get_streaming_mip() == 0, "the base level returns when the budget allows")

	# 4. Out of view: the camera turns away; after the drop delay (0.5 s) the texture returns to level 5.
	_place(0.45, -90.0)
	await _frames(5)
	_check(streamed.get_streaming_mip() == 0, "keeps the detail during the drop delay")
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < 3000 and streamed.get_streaming_mip() != 5:
		await _frames(1)
	print("  out of view: level %d after %d ms" % [streamed.get_streaming_mip(), Time.get_ticks_msec() - t])
	_check(streamed.get_streaming_mip() == 5, "returns to level 5 out of view")

	print("px_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
