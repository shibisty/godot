extends SceneTree
# G4: wet materials (Environment.wetness, BaseMaterial3D.wetness_*).
#   godot --path . --rendering-driver vulkan -s wetness.gd [--rendering-method mobile | --rendering-driver opengl3]
#   -> "wetness_check ok"
# (Compatibility since G4b. Into an 8-bit viewport it lights in sRGB space - stock: the ratios there are of the image's
# own values, not of linear ones.)
# A floor (albedo 0.6, roughness 0.8, porosity 0.5, puddles 0.5) with a height map low on its left half (x < 0) and a
# canopy over part of the right half; the overhead map on (G1). Every value is the floor with Environment.wetness 1
# over the same with 0 (linear):
# 1. Ambient light only (no reflections): porous darkening - open 1 - 0.55 * 0.5 = 0.725, in a puddle 0.725 * 0.85,
#    under the canopy unchanged (no rain there; on Mobile there is no overhead map, so it is wet too).
# 2. The sun mirrored in the floor: the wet film (roughness 0.8 -> 0.25) brightens the highlight.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var floor_mat: StandardMaterial3D
var gamma_space := false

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
	env.ambient_light_color = Color(1, 1, 1)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.overhead_map_enabled = true
	env.overhead_map_size = 128.0
	env.overhead_map_height = 64.0
	env.overhead_map_resolution = 512
	env.overhead_map_sky_occlusion = 0.0 # Only the cover here, not the sky occlusion.
	we.environment = env
	vp.add_child(we)

	floor_mat = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.6, 0.6, 0.6)
	floor_mat.roughness = 0.8
	floor_mat.wetness_enabled = true
	floor_mat.wetness_porosity = 0.5
	floor_mat.wetness_puddles = 0.5
	var hm := Image.create(64, 64, false, Image.FORMAT_L8)
	for y in 64:
		for x in 64:
			hm.set_pixel(x, y, Color(0, 0, 0) if x < 32 else Color(1, 1, 1))
	floor_mat.heightmap_enabled = true
	floor_mat.heightmap_scale = 0.0 # No parallax: only the puddles read it.
	floor_mat.heightmap_texture = ImageTexture.create_from_image(hm)
	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20) # UV x 0 .. 1 along world x -10 .. 10: x < 0 is the low half.
	floor_mesh.mesh = pm
	floor_mesh.material_override = floor_mat
	vp.add_child(floor_mesh)
	var roof := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(4, 0.2, 4)
	roof.mesh = b
	roof.position = Vector3(6, 3, 0)
	vp.add_child(roof)

	sun = DirectionalLight3D.new()
	sun.visible = false
	vp.add_child(sun)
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
			var c := img.get_pixelv(px + Vector2i(x, y))
			s += c.g if gamma_space else c.srgb_to_linear().g # The viewport image is sRGB.
	return s / 9.0

func _ratios(points: Dictionary) -> Dictionary:
	env.wetness = 0.0
	var dry := await _image()
	env.wetness = 1.0
	var wet := await _image()
	var r := {}
	for k: String in points:
		r[k] = _at(wet, points[k]) / maxf(_at(dry, points[k]), 1e-5)
	return r

func _run() -> void:
	var mobile := RenderingServer.get_current_rendering_method() != "forward_plus"
	gamma_space = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	# 1. Ambient only, seen from above at an angle (the floor under the canopy in view from the side).
	cam.position = Vector3(1, 6, 12)
	cam.look_at(Vector3(1, 0, 0))
	var r := await _ratios({"open": Vector3(3, 0, 3), "puddle": Vector3(-5, 0, 3), "under the canopy": Vector3(6, 0, 0.5)})
	print("  ambient, wet over dry: open %.3f, puddle %.3f, under the canopy %.3f" % [r["open"], r["puddle"], r["under the canopy"]])
	_check(absf(r["open"] - 0.725) < 0.03, "porous darkening in the open (%.3f, expected 0.725)" % r["open"])
	_check(absf(r["puddle"] - 0.725 * 0.85) < 0.03, "darker in a puddle (%.3f, expected %.3f)" % [r["puddle"], 0.725 * 0.85])
	if mobile:
		_check(absf(r["under the canopy"] - 0.725) < 0.03, "no overhead map (Mobile, Compatibility): wet under the canopy too (%.3f)" % r["under the canopy"])
	else:
		_check(absf(r["under the canopy"] - 1.0) < 0.02, "dry under the canopy (%.3f)" % r["under the canopy"])

	# 2. The sun mirrored at a floor point of the open, high half: the film's highlight.
	env.ambient_light_color = Color(0, 0, 0)
	sun.visible = true
	var target := Vector3(3, 0, 3)
	cam.position = target + Vector3(0, 3, 6)
	cam.look_at(target)
	var to_cam := (cam.position - target).normalized()
	var to_sun := Vector3(-to_cam.x, to_cam.y, -to_cam.z) # The mirror direction about the floor's normal.
	sun.look_at_from_position(Vector3.ZERO, -to_sun)
	var h := await _ratios({"highlight": target})
	print("  sun highlight, wet over dry: %.2f" % h["highlight"])
	_check(h["highlight"] > (1.5 if gamma_space else 2.0), "the wet film brightens the highlight (%.2f)" % h["highlight"])

	if fails.is_empty():
		print("wetness_check ok")
	else:
		print("wetness_check FAILED: ", fails)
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
