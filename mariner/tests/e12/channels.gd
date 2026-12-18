extends SceneTree
# E12 DG3: sky and lights channels of the DDGI probes (Environment.ddgi_sky_energy / ddgi_lights_energy).
#   godot --path . --rendering-driver vulkan -s channels.gd     -> "channels_check ok"
# A room with a hole in the roof (sky light comes in) and a lamp. The probes keep the two channels apart, so the
# multipliers act at once (no waiting for the probes): the indirect light of both is the sum of each alone, and a sky
# flash (lightning: sky x3) adds twice the sky part right away.

var fails := PackedStringArray()
var vp: SubViewport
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
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ddgi_enabled = true
	env.ddgi_probe_count = Vector3i(16, 8, 16)
	env.ddgi_probe_spacing = 1.0
	env.ddgi_rays_per_probe = 64
	env.ddgi_hysteresis = 0.85
	we.environment = env
	vp.add_child(we)

	var w := Color(0.8, 0.8, 0.8)
	_box(Vector3(6.6, 0.3, 6.6), Vector3(0, -0.15, 0), w)
	_box(Vector3(0.3, 3.0, 6.0), Vector3(-3.15, 1.5, 0), Color(0.85, 0.1, 0.05))
	_box(Vector3(0.3, 3.0, 6.0), Vector3(3.15, 1.5, 0), w)
	_box(Vector3(6.6, 3.0, 0.3), Vector3(0, 1.5, -3.15), w)
	_box(Vector3(6.6, 3.0, 0.3), Vector3(0, 1.5, 3.15), w)
	_box(Vector3(4.3, 0.3, 6.6), Vector3(1.15, 3.15, 0), w)
	_box(Vector3(0.7, 0.3, 6.6), Vector3(-2.95, 3.15, 0), w)
	_box(Vector3(1.6, 0.3, 2.5), Vector3(-1.8, 3.15, -2.05), w)
	_box(Vector3(1.6, 0.3, 2.5), Vector3(-1.8, 3.15, 2.05), w)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(2.0, 2.2, -2.0)
	lamp.omni_range = 5.0
	lamp.light_energy = 1.0
	lamp.light_color = Color(1.0, 0.8, 0.5)
	vp.add_child(lamp)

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

func _lum(frames: int) -> float:
	await _frames(frames)
	var img := _mshot(vp)
	var s := 0.0
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y).srgb_to_linear() # The viewport image is sRGB; the channels add up in linear light.
			s += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			n += 1
	return s / n

func _channels(sky: float, lights: float) -> void:
	env.ddgi_sky_energy = sky
	env.ddgi_lights_energy = lights

func _run() -> void:
	cam.look_at(Vector3(-2.0, 0.6, -2.5))
	_check("ddgi_sky_energy" in env and env.ddgi_sky_energy == 1.0 and env.ddgi_lights_energy == 1.0, "properties and defaults")
	_channels(1, 1)
	var both := await _lum(100)
	# Right after a change (2 frames): the probes are the same, only the weights changed.
	_channels(0, 0)
	var none := await _lum(2)
	var none_later := await _lum(40)
	_channels(1, 0)
	var sky := await _lum(2)
	_channels(0, 1)
	var lights := await _lum(2)
	_channels(3, 1)
	var flash := await _lum(2)
	_channels(1, 1)
	var back := await _lum(2)
	var gi_sky := sky - none
	var gi_lights := lights - none
	var gi_both := both - none
	print("  mean luminance: both %.4f, none %.4f (after 40 frames %.4f), sky only %.4f, lights only %.4f, sky x3 %.4f" % [both, none, none_later, sky, lights, flash])
	print("  indirect: sky %.4f + lights %.4f = %.4f, both %.4f; sky flash adds %.4f (2 x sky = %.4f)" % [gi_sky, gi_lights, gi_sky + gi_lights, gi_both, flash - both, 2.0 * gi_sky])
	_check(gi_sky > 0.005 and gi_lights > 0.005, "both channels carry light (sky %.4f, lights %.4f)" % [gi_sky, gi_lights])
	_check(absf(none - none_later) < 0.002, "multipliers act at once, probes unchanged (%.4f vs %.4f)" % [none, none_later])
	_check(absf(gi_both - (gi_sky + gi_lights)) < 0.1 * gi_both, "channels add up (%.4f vs %.4f)" % [gi_both, gi_sky + gi_lights])
	_check(absf((flash - both) - 2.0 * gi_sky) < 0.15 * 2.0 * gi_sky, "sky x3 adds twice the sky part at once (%.4f vs %.4f)" % [flash - both, 2.0 * gi_sky])
	_check(absf(back - both) < 0.002, "back to 1, 1 = before (%.4f vs %.4f)" % [back, both])

	print("channels_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
