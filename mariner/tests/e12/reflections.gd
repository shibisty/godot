extends SceneTree
# L2: ray traced glossy reflections (Environment.ddgi_reflections_enabled) and the screen probe reflections of rough
# surfaces.
#   godot --path . --rendering-driver vulkan -s reflections.gd     -> "reflections_check ok"
# A glossy metal floor in front of a sunlit red wall, a procedural sky. Without L2 the floor reflects the sky everywhere
# (SSR off); with it the floor in front of the wall reflects the wall (red), the floor beside the wall still reflects
# the sky. A rough floor (0.6, over max_roughness) takes its reflection from the screen probes: reddish in front of the
# wall too. Also: stable when converged, a camera move and back, off = the L1 picture, no NaN.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env: Environment
var floor_mat: StandardMaterial3D

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _box(size: Vector3, pos: Vector3, mat: StandardMaterial3D) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = mat
	m.mesh = b
	m.position = pos
	vp.add_child(m)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 192)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.raytracing_scene_enabled = true
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ddgi_enabled = true
	env.ddgi_probe_count = Vector3i(8, 4, 8)
	env.ddgi_probe_spacing = 4.0
	env.ddgi_rays_per_probe = 64
	env.ddgi_hysteresis = 0.8
	env.ddgi_screen_probes_enabled = true
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-35, 20, 0) # From behind the camera: lights the wall's front.
	vp.add_child(sun)

	floor_mat = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.7, 0.7, 0.7)
	floor_mat.metallic = 1.0
	floor_mat.roughness = 0.1
	_box(Vector3(30, 0.2, 30), Vector3(0, -0.1, 0), floor_mat)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.9, 0.05, 0.04)
	red.roughness = 1.0
	_box(Vector3(4, 2.5, 0.3), Vector3(0, 1.25, -3), red)

	cam = Camera3D.new()
	cam.fov = 60.0
	cam.look_at_from_position(Vector3(0, 1.2, 3), Vector3(0, 0, -1))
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
	for y in range(max(rect.position.y, 0), min(rect.end.y, img.get_height())):
		for x in range(max(rect.position.x, 0), min(rect.end.x, img.get_width())):
			s += img.get_pixel(x, y)
			n += 1
	return s / max(1, n)

func _at(img: Image, world: Vector3, r := 3) -> Color:
	var p := cam.unproject_position(world)
	return _mean(img, Rect2i(Vector2i(p) - Vector2i(r, r), Vector2i(2 * r + 1, 2 * r + 1)))

func _lum(c: Color) -> float:
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722

func _red(c: Color) -> float:
	return (c.r - c.b) / max(0.001, _lum(c))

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

func _finite(img: Image) -> bool:
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			var c := img.get_pixel(x, y)
			if is_nan(c.r) or is_nan(c.g) or is_nan(c.b) or is_inf(c.r):
				return false
	return true

func _run() -> void:
	_check("ddgi_reflections_enabled" in env and not env.ddgi_reflections_enabled, "property and default")
	# The floor in front of the wall (its mirror ray hits the wall) and beside it (the mirror ray misses: sky).
	var front := Vector3(0, 0, -1.4)
	var beside := Vector3(3.2, 0, -1.4)

	var l1 := await _image(50)
	env.ddgi_reflections_enabled = true
	var t0 := Time.get_ticks_msec()
	var on := await _image(40)
	print("  frame time with screen probes + reflections on lavapipe: %.0f ms" % ((Time.get_ticks_msec() - t0) / 40.0))
	var on2 := await _image(20)
	if OS.has_environment("SP_SHOTS"):
		l1.save_png("/tmp/refl_l1.png")
		on2.save_png("/tmp/refl_on.png")
	_check(_finite(on2), "no NaN / inf")
	var red_front_off := _red(_at(l1, front))
	var red_front_on := _red(_at(on2, front))
	var beside_diff: float = _lum(_at(on2, beside)) / max(0.001, _lum(_at(l1, beside)))
	print("  redness of the glossy floor in front of the wall: L1 %.3f, L2 %.3f; beside it (sky) luminance ratio %.3f" % [red_front_off, red_front_on, beside_diff])
	_check(red_front_on > red_front_off + 0.3, "the glossy floor reflects the red wall (%.3f > %.3f)" % [red_front_on, red_front_off])
	_check(beside_diff > 0.75 and beside_diff < 1.33, "beside the wall the floor still reflects the sky (%.3f)" % beside_diff)

	var on3 := await _image(10)
	var noise := _diff(on3, on2)
	print("  frame to frame after convergence: %.4f" % noise)
	_check(noise < 0.02, "stable after convergence (%.4f)" % noise)

	var pos := cam.position
	cam.look_at_from_position(pos + Vector3(1.0, 0.3, 0.0), Vector3(0, 0, -1))
	var moved := await _image(6)
	_check(_finite(moved), "no NaN / inf while moving")
	cam.look_at_from_position(pos, Vector3(0, 0, -1))
	var back := await _image(40)
	_check(_diff(back, on2) < 0.02, "after a camera move and back (%.4f)" % _diff(back, on2))

	# Rough floor (over max_roughness): the screen probes' radiance in the reflection direction.
	floor_mat.roughness = 0.6
	env.ddgi_reflections_enabled = false
	var rough_l1 := await _image(40)
	env.ddgi_reflections_enabled = true
	var rough_on := await _image(40)
	if OS.has_environment("SP_SHOTS"):
		rough_l1.save_png("/tmp/refl_rough_l1.png")
		rough_on.save_png("/tmp/refl_rough_on.png")
	var red_rough_l1 := _red(_at(rough_l1, front))
	var red_rough_on := _red(_at(rough_on, front))
	print("  rough floor in front of the wall: redness L1 %.3f, L2 %.3f" % [red_rough_l1, red_rough_on])
	_check(red_rough_on > red_rough_l1 + 0.05, "the rough floor reflects the wall through the probes (%.3f > %.3f)" % [red_rough_on, red_rough_l1])
	floor_mat.roughness = 0.1

	env.ddgi_reflections_enabled = false
	var off := await _image(40)
	_check(_diff(off, l1) < 0.01, "off again = the L1 picture (%.4f)" % _diff(off, l1))

	print("reflections_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
