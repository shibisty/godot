extends SceneTree
# G3: light clip volumes (Light3D.clip_volume_*): outside its box a light does not shine.
#   godot --path . --rendering-driver vulkan -s light_clip.gd [--rendering-method mobile]  -> "light_clip_check ok"
# A floor, no ambient light. An omni light (range 10, no shadows) at (0, 2, 0) with its box 4 x 3 x 4 m around the
# space below it (a cabin), a spot light pointing down at (8, 3, 0), turned, with a box 2 x 2 x 6 m along its own z
# (which points down): floor brightness inside and outside the boxes with the clip on and off.
# Fog (Forward+): the light scattered by volumetric fog around the omni light is less with its box than without.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env: Environment
var omni: OmniLight3D
var spot: SpotLight3D

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(400, 300)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0, 0, 0)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)
	var floor_mesh := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(40, 0.2, 40)
	floor_mesh.mesh = b
	floor_mesh.position = Vector3(0, -0.1, 0)
	vp.add_child(floor_mesh)

	omni = OmniLight3D.new()
	omni.position = Vector3(0, 2, 0)
	omni.omni_range = 10.0
	omni.light_energy = 2.0
	omni.clip_volume_offset = Vector3(0, -1, 0) # y from -0.5 to 2.5 m: the floor is inside.
	omni.clip_volume_size = Vector3(4, 3, 4)
	vp.add_child(omni)

	spot = SpotLight3D.new()
	spot.position = Vector3(8, 3, 0)
	spot.rotation = Vector3(-PI / 2, 0, 0) # Pointing down: its -z is world -y, its +z world +y.
	spot.spot_range = 10.0
	spot.spot_angle = 60.0
	spot.light_energy = 4.0
	# Along its own axes: x 2 m (world x), y 2 m (world z), z 6 m (world y).
	spot.clip_volume_size = Vector3(2, 2, 6)
	spot.clip_volume_offset = Vector3(0, 0, -0.5) # z: world y from -0.5 to 5.5 m.
	vp.add_child(spot)

	cam = Camera3D.new()
	cam.position = Vector3(4, 14, 10)
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _image() -> Image:
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	return _mshot(vp)

func _at(img: Image, p: Vector3) -> float:
	var px := Vector2i(cam.unproject_position(p))
	var s := 0.0
	for y in range(-1, 2):
		for x in range(-1, 2):
			s += img.get_pixelv(px + Vector2i(x, y)).srgb_to_linear().r # The viewport image is sRGB.
	return s / 9.0

func _mean(img: Image) -> float:
	var s := 0.0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			s += img.get_pixel(x, y).srgb_to_linear().r
	return s / float((img.get_height() / 4) * (img.get_width() / 4))

func _run() -> void:
	cam.look_at(Vector3(4, 0, 0))
	var points := {
		"omni, inside": Vector3(1.5, 0, 0),
		"omni, outside": Vector3(-3.0, 0, 0),
		"spot, inside": Vector3(8.0, 0, 0.6),
		"spot, outside": Vector3(8.0, 0, 1.8),
	}
	omni.clip_volume_enabled = false
	spot.clip_volume_enabled = false
	var off := await _image()
	omni.clip_volume_enabled = true
	spot.clip_volume_enabled = true
	var on := await _image()
	var r := {}
	for k: String in points:
		r[k] = [_at(off, points[k]), _at(on, points[k])]
		print("  %s: %.4f without the box, %.4f with it" % [k, r[k][0], r[k][1]])
	for k in ["omni, inside", "spot, inside"]:
		_check(r[k][0] > 0.02 and absf(r[k][1] - r[k][0]) < 0.02 * r[k][0] + 0.002, "%s: unchanged (%.4f vs %.4f)" % [k, r[k][1], r[k][0]])
	for k in ["omni, outside", "spot, outside"]:
		_check(r[k][0] > 0.01 and r[k][1] < 0.002, "%s: dark with the box (%.4f, was %.4f)" % [k, r[k][1], r[k][0]])

	if RenderingServer.get_current_rendering_method() == "forward_plus":
		# Fog: only the omni light, the floor away; the scattered light around it.
		spot.visible = false
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.05
		omni.light_volumetric_fog_energy = 4.0
		omni.clip_volume_enabled = false
		var fog_off := _mean(await _image())
		omni.clip_volume_enabled = true
		var fog_on := _mean(await _image())
		print("  fog around the omni light: %.4f without the box, %.4f with it" % [fog_off, fog_on])
		_check(fog_on < fog_off * 0.8 and fog_on > 0.0, "the fog is lit only inside the box (%.4f vs %.4f)" % [fog_on, fog_off])

	if fails.is_empty():
		print("light_clip_check ok")
	else:
		print("light_clip_check FAILED: ", fails)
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
