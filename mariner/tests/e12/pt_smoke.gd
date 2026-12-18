extends SceneTree
# E5c / E5d: the path tracer runs (Vulkan and D3D12) on the room of ddgi.gd with an omni light.
#   godot --path . --rendering-driver vulkan -s pt_smoke.gd     -> "pt_smoke_check ok"
#   godot --path . --rendering-driver d3d12 -s pt_smoke.gd      -> the same numbers
# The traced image is lit (not black, no NaN) and differs from the rasterized one (the path tracer replaced it).

var fails := PackedStringArray()
var vp: SubViewport
var sun: DirectionalLight3D
var cam: Camera3D
var env: Environment

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _box(size: Vector3, pos: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	b.material = mat
	m.mesh = b
	m.position = pos
	vp.add_child(m)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 180)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.raytracing_scene_enabled = true
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.65, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.6, 0.8)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ddgi_probe_count = Vector3i(16, 8, 16)
	env.ddgi_probe_spacing = 1.0
	env.ddgi_rays_per_probe = 64
	we.environment = env
	vp.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-70, 90, 0) # Steep, from +x: through the roof hole onto the floor at the red wall.
	vp.add_child(sun)

	# Room: inside 6 x 3 x 6 m, walls 0.3 m thick; red wall at -x; a 1.6 x 1.6 m hole in the roof.
	var w := Color(0.8, 0.8, 0.8)
	_box(Vector3(6.6, 0.3, 6.6), Vector3(0, -0.15, 0), w) # Floor.
	_box(Vector3(0.3, 3.0, 6.0), Vector3(-3.15, 1.5, 0), Color(0.85, 0.08, 0.05)) # Red wall.
	_box(Vector3(0.3, 3.0, 6.0), Vector3(3.15, 1.5, 0), w)
	_box(Vector3(6.6, 3.0, 0.3), Vector3(0, 1.5, -3.15), w)
	_box(Vector3(6.6, 3.0, 0.3), Vector3(0, 1.5, 3.15), w)
	_box(Vector3(6.6, 0.3, 6.6), Vector3(0, 3.15, 0), w) # Closed roof.

	cam = Camera3D.new()
	cam.position = Vector3(1.5, 1.5, 1.5)
	cam.fov = 80.0
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image(frames := 4) -> Image:
	await _frames(frames)
	return _mshot(vp)

func _mean(img: Image, rect: Rect2i) -> Color:
	var s := Color(0, 0, 0, 0)
	var n := 0
	for y in range(rect.position.y, rect.end.y, 2):
		for x in range(rect.position.x, rect.end.x, 2):
			s += img.get_pixel(x, y)
			n += 1
	return s / max(1, n)

func _lum(c: Color) -> float:
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722

func _diff(a: Image, b: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			s += abs(ca.r - cb.r) + abs(ca.g - cb.g) + abs(ca.b - cb.b)
			n += 1
	return s / max(1, n)

func _run() -> void:
	cam.look_at(Vector3(-2.0, 0.6, -2.5))
	var omni := OmniLight3D.new()
	omni.position = Vector3(-1, 1, -2)
	omni.omni_range = 4.0
	vp.add_child(omni)
	var off := await _image()
	env.pathtracing_enabled = true
	var on := await _image(8)
	var full := Rect2i(Vector2i.ZERO, vp.size)
	var lum_raster := _lum(_mean(off, full))
	var lum_pt := _lum(_mean(on, full))
	print("pt smoke lum raster %.4f pt %.4f" % [lum_raster, lum_pt])
	_check(lum_pt > 0.05 and lum_pt < 1.0, "the traced image is lit (%.4f)" % lum_pt)
	_check(absf(lum_pt - lum_raster) > 0.02, "the traced image differs from the raster (%.4f vs %.4f)" % [lum_pt, lum_raster])
	if fails.is_empty():
		print("pt_smoke_check ok")
	else:
		print("pt_smoke_check FAIL: ", "; ".join(fails))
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
