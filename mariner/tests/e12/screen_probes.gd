extends SceneTree
# L1: screen space probes of the DDGI (Environment.ddgi_screen_probes_enabled).
#   godot --path . --rendering-driver vulkan -s screen_probes.gd     -> "screen_probes_check ok"
# A sunlit white ground with a red cube and a small white post on it, under a coarse DDGI grid (4 m spacing: the
# grid cannot resolve the light next to a 1 m cube). With the screen probes the ground right at the sunlit red face
# turns red (bounce at contact range); without them the ground at the cube is about as red as the ground far away.
# Also: off = the DDGI picture, stable when converged, after a camera move, both probe sizes, no NaN.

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
	mat.roughness = 1.0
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
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.65, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.6, 0.8)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ddgi_enabled = true
	env.ddgi_probe_count = Vector3i(8, 4, 8)
	env.ddgi_probe_spacing = 4.0
	env.ddgi_rays_per_probe = 64
	env.ddgi_hysteresis = 0.8
	we.environment = env
	vp.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-40, 60, 0) # From +x +z (behind the camera's right): lights the red face we see.
	vp.add_child(sun)

	_box(Vector3(40, 0.2, 40), Vector3(0, -0.1, 0), Color(0.8, 0.8, 0.8)) # Ground.
	_box(Vector3(1, 1, 1), Vector3(0, 0.5, 0), Color(0.9, 0.06, 0.04)) # Red cube.
	_box(Vector3(0.25, 1.5, 0.25), Vector3(-2.5, 0.75, 1.5), Color(0.8, 0.8, 0.8)) # Post.

	cam = Camera3D.new()
	cam.position = Vector3(3.2, 2.2, 3.2)
	cam.fov = 60.0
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
	return (c.r - c.g) / max(0.001, _lum(c))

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
	cam.look_at(Vector3(0, 0.3, 0))
	_check("ddgi_screen_probes_enabled" in env and not env.ddgi_screen_probes_enabled, "property and default")
	_check(env.ddgi_screen_probes_size == 16 and is_equal_approx(env.ddgi_screen_probes_hysteresis, 0.9), "defaults")

	# Sample points: the ground just off the sunlit red face (+x) and the ground far off in the open.
	var near_red := Vector3(0.62, 0.0, 0.0)
	var far := Vector3(2.0, 0.0, -2.5)
	var ddgi_only := await _image(60)
	env.ddgi_screen_probes_enabled = true
	var t0 := Time.get_ticks_msec()
	var sp := await _image(40)
	var dt := (Time.get_ticks_msec() - t0) / 40.0
	print("  frame time with DDGI + screen probes on lavapipe: %.0f ms" % dt)
	var sp2 := await _image(20)
	if OS.has_environment("SP_SHOTS"):
		ddgi_only.save_png("/tmp/sp_ddgi.png")
		sp2.save_png("/tmp/sp_on.png")
	_check(_finite(sp2), "no NaN / inf")
	var d_on := _diff(sp2, ddgi_only)
	print("  difference to the DDGI picture: %.4f" % d_on)
	_check(d_on > 0.003, "the screen probes change the picture (%.4f)" % d_on)

	var red_near_off := _red(_at(ddgi_only, near_red))
	var red_far_off := _red(_at(ddgi_only, far))
	var red_near_on := _red(_at(sp2, near_red))
	var red_far_on := _red(_at(sp2, far))
	print("  redness of the ground at the red face / far: DDGI %.3f / %.3f, screen probes %.3f / %.3f" % [red_near_off, red_far_off, red_near_on, red_far_on])
	_check(red_near_on - red_far_on > (red_near_off - red_far_off) + 0.03, "red bleeding at contact range (%.3f > %.3f)" % [red_near_on - red_far_on, red_near_off - red_far_off])

	# Stable when converged (temporal accumulation; the rays jitter every frame).
	var sp3 := await _image(10)
	var noise := _diff(sp3, sp2)
	print("  frame to frame after convergence: %.4f" % noise)
	_check(noise < 0.02, "stable after convergence (%.4f)" % noise)

	# Camera move away and back: the history is dropped / reprojected, the picture comes back.
	cam.position += Vector3(-1.5, 0.5, 0.5)
	cam.look_at(Vector3(0, 0.3, 0))
	var moved := await _image(6)
	_check(_finite(moved), "no NaN / inf while moving")
	cam.position = Vector3(3.2, 2.2, 3.2)
	cam.look_at(Vector3(0, 0.3, 0))
	var back := await _image(40)
	_check(_diff(back, sp2) < 0.02, "after a camera move and back (%.4f)" % _diff(back, sp2))

	# 8 px probes: the same light (within noise).
	env.ddgi_screen_probes_size = 8
	var small := await _image(40)
	_check(_finite(small), "8 px: no NaN / inf")
	print("  8 px vs 16 px: %.4f; redness at the red face %.3f" % [_diff(small, sp2), _red(_at(small, near_red))])
	_check(_diff(small, sp2) < 0.03, "8 px probes give the same light (%.4f)" % _diff(small, sp2))
	_check(_red(_at(small, near_red)) - _red(_at(small, far)) > (red_near_off - red_far_off) + 0.03, "8 px: red bleeding at contact range")
	env.ddgi_screen_probes_size = 16

	# Off: the DDGI picture again.
	env.ddgi_screen_probes_enabled = false
	var off := await _image(30)
	_check(_diff(off, ddgi_only) < 0.01, "off again = DDGI alone (%.4f)" % _diff(off, ddgi_only))

	print("screen_probes_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
