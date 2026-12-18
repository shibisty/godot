extends SceneTree
# E12: DDGI probes on the raytracing scene.
#   godot --path . --rendering-driver vulkan -s ddgi.gd     -> "ddgi_check ok"
# A closed room (thick walls, one red) with a hole in the roof; the sun shines through it onto the floor next to the red
# wall. Without DDGI the shaded walls get the bright sky ambient; with DDGI they get the light bounced inside the room:
# darker than the sky ambient, but brighter with the sun than without, and tinted red near the red wall.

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
	# Roof with a hole over x in [-2.6, -1.0], z in [-0.8, 0.8].
	_box(Vector3(4.3, 0.3, 6.6), Vector3(1.15, 3.15, 0), w)
	_box(Vector3(0.7, 0.3, 6.6), Vector3(-2.95, 3.15, 0), w)
	_box(Vector3(1.6, 0.3, 2.5), Vector3(-1.8, 3.15, -2.05), w)
	_box(Vector3(1.6, 0.3, 2.5), Vector3(-1.8, 3.15, 2.05), w)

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
	# Look from the inside at the far corner: the -z wall (shaded) and the white floor near the red wall.
	cam.look_at(Vector3(-2.0, 0.6, -2.5))
	_check("ddgi_enabled" in env and not env.ddgi_enabled, "property and default")
	_check(env.ddgi_probe_count == Vector3i(16, 8, 16), "probe count kept")

	var off := await _image()
	env.ddgi_enabled = true
	var t0 := Time.get_ticks_msec()
	var on := await _image(40)
	var dt := (Time.get_ticks_msec() - t0) / 40.0
	print("  frame time with DDGI on lavapipe: %.0f ms" % dt)
	sun.light_energy = 0.0
	var on_nosun := await _image(40)
	sun.light_energy = 1.0
	var on2 := await _image(40)
	if OS.has_environment("DDGI_SHOTS"):
		off.save_png("/tmp/ddgi_off.png")
		on.save_png("/tmp/ddgi_on.png")
		on_nosun.save_png("/tmp/ddgi_on_nosun.png")
	var full := Rect2i(Vector2i.ZERO, vp.size)
	var m_off := _mean(off, full)
	var m_on := _mean(on2, full)
	var m_nosun := _mean(on_nosun, full)
	print("  mean luminance: sky ambient %.4f, DDGI %.4f, DDGI without sun %.4f" % [_lum(m_off), _lum(m_on), _lum(m_nosun)])
	_check(_lum(m_on) < _lum(m_off) * 0.8, "inside the room DDGI is darker than the sky ambient (%.4f < %.4f)" % [_lum(m_on), _lum(m_off)])
	_check(_lum(m_on) > _lum(m_nosun) * 1.1, "bounced sun light brightens the room (%.4f > %.4f)" % [_lum(m_on), _lum(m_nosun)])
	_check(_lum(m_nosun) > 0.002, "some sky light comes in through the hole (%.4f)" % _lum(m_nosun))
	# Red bleeding: the redness (r - g relative to luminance) of the white surfaces grows with DDGI.
	var red_off: float = (m_off.r - m_off.g) / max(0.001, _lum(m_off))
	var red_on: float = (m_on.r - m_on.g) / max(0.001, _lum(m_on))
	print("  redness: sky ambient %.3f, DDGI %.3f" % [red_off, red_on])
	_check(red_on > red_off + 0.1, "red wall bleeds onto the room (%.3f > %.3f)" % [red_on, red_off])
	var on3 := await _image(20)
	_check(_diff(on3, on2) < 0.02, "stable after convergence (%.4f)" % _diff(on3, on2))

	# The grid follows the camera (scrolling): move 4 m, back, the picture converges back.
	cam.position += Vector3(0, 0, -4.0)
	await _image(10)
	cam.position += Vector3(0, 0, 4.0)
	var back := await _image(40)
	_check(_diff(back, on2) < 0.03, "after scrolling away and back (%.4f)" % _diff(back, on2))

	# Probe budget: 256 of the 2048 probes per frame (round robin) converges to the same picture.
	env.ddgi_probes_per_frame = 256
	var budget := await _image(120)
	_check(_diff(budget, on2) < 0.03, "256 probes per frame = all probes (%.4f)" % _diff(budget, on2))
	cam.position += Vector3(0, 0, -4.0)
	await _image(10)
	cam.position += Vector3(0, 0, 4.0)
	var budget_back := await _image(120)
	_check(_diff(budget_back, on2) < 0.03, "budget: scrolling away and back (%.4f)" % _diff(budget_back, on2))
	env.ddgi_probes_per_frame = 0

	# Relocation: in the closed room (roof hole shut, no sun) every bit of light is a leak. Probes in the planes of the
	# walls / floor / ceiling (spacing 1 m, room walls at whole meters) leak less when they move off the surfaces.
	var lid := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(1.8, 0.3, 1.8)
	lid.mesh = lb
	lid.position = Vector3(-1.8, 3.15, 0)
	vp.add_child(lid)
	sun.light_energy = 0.0
	env.ddgi_hysteresis = 0.8 # Converge fast: both measurements free of the lit room before.
	env.ddgi_relocation = false
	var leak_off := await _image(80)
	env.ddgi_relocation = true
	var leak_on := await _image(80)
	if OS.has_environment("DDGI_SHOTS"):
		leak_off.save_png("/tmp/ddgi_leak_noreloc.png")
		leak_on.save_png("/tmp/ddgi_leak_reloc.png")
	var l_off := _lum(_mean(leak_off, full))
	var l_on := _lum(_mean(leak_on, full))
	print("  closed room (all light is leak): without relocation %.4f, with %.4f" % [l_off, l_on])
	_check(l_on < l_off * 0.7, "relocation reduces leaks (%.4f < %.4f)" % [l_on, l_off])
	lid.queue_free()
	sun.light_energy = 1.0
	env.ddgi_hysteresis = 0.97

	# Off: the same picture as without.
	env.ddgi_enabled = false
	var off2 := await _image()
	_check(_diff(off, off2) < 0.002, "off again = start (%.5f)" % _diff(off, off2))

	print("ddgi_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
