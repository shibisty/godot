extends SceneTree
# G4b: snow on materials (Environment.snow, BaseMaterial3D.snow_*).
#   godot --path . --rendering-driver vulkan -s snow.gd [--rendering-method mobile | --rendering-driver opengl3]
#   -> "snow_check ok"
# Unshaded dark surfaces (albedo 0.2, sRGB) with snow on, the snow's color 0.9: the image shows the cover directly.
# The overhead map on (Forward+ only; elsewhere there is none and the cover is 0).
# 1. Snow 1: the flat floor white, a 45 degree slope white (under the 55 degree limit), a 70 degree slope bare; under
#    a canopy bare (Forward+); snow 0 - all bare.
# 2. A little snow (0.15): the flat floor partly white (a dusting).
# 3. A height map, low on the left half: at snow 0.25 the low half whiter than the high one (the low places fill
#    first).
# 4. Environment.wetness reaches the Compatibility renderer too (WETNESS, there 0 before G4b): see wetness.gd.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env: Environment
var relief_mat: StandardMaterial3D

const BASE := 0.2
const SNOW := 0.9

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(BASE, BASE, BASE)
	m.snow_enabled = true
	m.snow_color = Color(SNOW, SNOW, SNOW)
	return m

func _plane(size: Vector2, pos: Vector3, tilt_deg: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.position = pos
	mi.rotation_degrees = Vector3(tilt_deg, 0, 0) # Tilted toward the camera (+Z).
	mi.material_override = mat
	vp.add_child(mi)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(400, 300)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.overhead_map_enabled = true
	env.overhead_map_size = 128.0
	env.overhead_map_height = 64.0
	env.overhead_map_resolution = 512
	env.overhead_map_sky_occlusion = 0.0
	we.environment = env
	vp.add_child(we)

	var mat := _material()
	_plane(Vector2(40, 40), Vector3(0, 0, 0), 0.0, mat) # The floor.
	_plane(Vector2(2, 2), Vector3(-3, 1.5, 2), 45.0, mat)
	_plane(Vector2(2, 2), Vector3(3, 1.5, 2), 70.0, mat)
	var roof := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(3, 0.2, 3)
	roof.mesh = b
	roof.position = Vector3(0, 4, -6)
	var roof_mat := StandardMaterial3D.new()
	roof_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	roof_mat.albedo_color = Color(0.5, 0, 0)
	roof.material_override = roof_mat
	vp.add_child(roof)

	# The relief: its own floor patch with a height map (low on the left half).
	relief_mat = _material()
	var hm := Image.create(64, 64, false, Image.FORMAT_L8)
	for y in 64:
		for x in 64:
			hm.set_pixel(x, y, Color(0, 0, 0) if x < 32 else Color(1, 1, 1))
	relief_mat.heightmap_enabled = true
	relief_mat.heightmap_scale = 0.0
	relief_mat.heightmap_texture = ImageTexture.create_from_image(hm)
	_plane(Vector2(4, 4), Vector3(0, 0.01, 6), 0.0, relief_mat)

	cam = Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _image() -> Image:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	return _mshot(vp)

func _at(img: Image, p: Vector3) -> float:
	var px := Vector2i(cam.unproject_position(p))
	var s := 0.0
	for y in range(-1, 2):
		for x in range(-1, 2):
			s += img.get_pixelv(px + Vector2i(x, y)).g
	return s / 9.0

# 0 bare .. 1 snow.
func _cover(v: float) -> float:
	return (v - BASE) / (SNOW - BASE)

func _run() -> void:
	var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
	cam.look_at_from_position(Vector3(0, 9, 14), Vector3(0, 0, 0))
	var points := {
		"floor": Vector3(-6, 0, 3), "45 deg": Vector3(-3, 1.5, 2), "70 deg": Vector3(3, 1.5, 2),
		"under the canopy": Vector3(0, 0, -6),
	}
	env.snow = 0.0
	var img := await _image()
	var bare := {}
	for k: String in points:
		bare[k] = _cover(_at(img, points[k]))
	env.snow = 1.0
	img = await _image()
	var full := {}
	for k: String in points:
		full[k] = _cover(_at(img, points[k]))
	print("  snow 0: %s" % str(bare))
	print("  snow 1: %s" % str(full))
	for k: String in points:
		_check(absf(bare[k]) < 0.03, "no snow at snow 0: %s (%.3f)" % [k, bare[k]])
	_check(full["floor"] > 0.97, "the floor white (%.3f)" % full["floor"])
	_check(full["45 deg"] > 0.9, "a 45 degree slope holds snow (%.3f)" % full["45 deg"])
	_check(full["70 deg"] < 0.03, "a 70 degree slope bare (%.3f)" % full["70 deg"])
	if forward_plus:
		_check(full["under the canopy"] < 0.05, "under the canopy bare (%.3f)" % full["under the canopy"])
	else:
		_check(full["under the canopy"] > 0.97, "no overhead map here: snow under the canopy too (%.3f)" % full["under the canopy"])

	env.snow = 0.15
	var dust := _cover(_at(await _image(), points["floor"]))
	print("  snow 0.15: the floor %.3f" % dust)
	_check(dust > 0.1 and dust < 0.6, "a dusting at little snow (%.3f)" % dust)

	env.snow = 0.25
	cam.look_at_from_position(Vector3(0, 6, 9), Vector3(0, 0, 6))
	img = await _image()
	var low := _cover(_at(img, Vector3(-1, 0, 6)))
	var high := _cover(_at(img, Vector3(1, 0, 6)))
	print("  snow 0.25 on the relief: low half %.3f, high half %.3f" % [low, high])
	_check(low > high + 0.2, "the low places fill first")

	if fails.is_empty():
		print("snow_check ok")
	else:
		print("snow_check FAILED: ", fails)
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
