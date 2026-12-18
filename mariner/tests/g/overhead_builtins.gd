extends SceneTree
# G1b: the fragment built-ins SKY_OCCLUSION and OVERHEAD_COVER from the overhead map.
#   godot --path . --rendering-driver vulkan -s overhead_builtins.gd     -> "overhead_builtins_check ok"
# A canopy (6 x 6 m roof at 3 m on posts) over the ground. The ground's shader writes ALBEDO = (OVERHEAD_COVER,
# SKY_OCCLUSION, 0) unshaded; the same points with a lit StandardMaterial3D under ambient light give the automatic sky
# occlusion (brightness with the map over without it): SKY_OCCLUSION is that value.
#   * under the canopy: covered (1), the sky as the automatic occlusion;
#   * open ground: not covered (0);
#   * across the edge of the roof: the cover goes from 1 to 0 within about a meter (soft, monotonic);
#   * map off: SKY_OCCLUSION 1, OVERHEAD_COVER 0.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env: Environment
var ground: MeshInstance3D
var lit: StandardMaterial3D
var probe: ShaderMaterial

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _box(size: Vector3, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = pos
	vp.add_child(m)
	return m

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(256, 160)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.6, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.overhead_map_enabled = true
	env.overhead_map_size = 128.0
	env.overhead_map_height = 64.0
	env.overhead_map_resolution = 512
	we.environment = env
	vp.add_child(we)

	ground = _box(Vector3(80, 0.2, 80), Vector3(0, -0.1, 0))
	lit = StandardMaterial3D.new()
	lit.albedo_color = Color(0.8, 0.8, 0.8)
	probe = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() {\n\tALBEDO = vec3(OVERHEAD_COVER, SKY_OCCLUSION, 0.0);\n}\n"
	probe.shader = sh
	_box(Vector3(6, 0.3, 6), Vector3(0, 3.15, 0))
	for c in [Vector2(-2.9, -2.9), Vector2(2.9, -2.9), Vector2(-2.9, 2.9), Vector2(2.9, 2.9)]:
		_box(Vector3(0.2, 3.0, 0.2), Vector3(c.x, 1.5, c.y))

	cam = Camera3D.new()
	cam.fov = 50.0
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _image(frames := 4) -> Image:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	return _mshot(vp)

func _at(img: Image, p: Vector3) -> Color:
	var px := Vector2i(cam.unproject_position(p))
	var s := Color(0, 0, 0)
	for y in range(-1, 2):
		for x in range(-1, 2):
			s += img.get_pixelv(px + Vector2i(x, y)).srgb_to_linear() # The viewport image is sRGB.
	return s / 9.0

func _run() -> void:
	# Seen from the side, low: under the canopy and the open ground in front of it.
	cam.position = Vector3(0, 1.2, 9)
	cam.look_at(Vector3(0, 0, 0))
	var under := Vector3(0, 0, 0)
	var open := Vector3(0, 0, 6)

	ground.material_override = probe
	var img := await _image()
	var c_under := _at(img, under)
	var c_open := _at(img, open)
	print("  under the canopy: cover %.3f, sky %.3f; open ground: cover %.3f, sky %.3f" % [c_under.r, c_under.g, c_open.r, c_open.g])
	_check(c_under.r > 0.95, "under the canopy: covered (%.3f)" % c_under.r)
	_check(c_open.r < 0.05, "open ground: not covered (%.3f)" % c_open.r)
	_check(c_open.g > c_under.g + 0.3, "open ground sees more sky (%.3f vs %.3f)" % [c_open.g, c_under.g])

	# Across the roof's edge (z = 3): soft and monotonic from covered to open.
	var profile := PackedFloat32Array()
	for i in 13:
		profile.append(_at(img, Vector3(0, 0, 2.4 + 0.1 * i)).r)
	print("  cover across the edge (z 2.4 .. 3.6): ", Array(profile).map(func(v): return snappedf(v, 0.01)))
	var monotonic := true
	for i in range(1, profile.size()):
		monotonic = monotonic and profile[i] <= profile[i - 1] + 0.02
	_check(monotonic and profile[0] > 0.9 and profile[profile.size() - 1] < 0.1, "the cover drops from 1 to 0 across the edge")

	# SKY_OCCLUSION is the automatic occlusion of the lit material.
	ground.material_override = lit
	var lit_on := _at(await _image(), under)
	env.overhead_map_enabled = false
	var lit_off := _at(await _image(), under)
	var auto := lit_on.g / maxf(lit_off.g, 1e-4)
	print("  automatic occlusion under the canopy: %.3f (SKY_OCCLUSION %.3f)" % [auto, c_under.g])
	_check(absf(auto - c_under.g) < 0.05, "SKY_OCCLUSION as the automatic occlusion (%.3f vs %.3f)" % [c_under.g, auto])

	# Off: the defaults.
	ground.material_override = probe
	img = await _image()
	var c_off := _at(img, under)
	print("  map off: cover %.3f, sky %.3f" % [c_off.r, c_off.g])
	_check(c_off.r < 0.01 and c_off.g > 0.99, "map off: no cover, open sky")

	if fails.is_empty():
		print("overhead_builtins_check ok")
	else:
		print("overhead_builtins_check FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)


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
