extends SceneTree
# G6: planar reflections (PlanarReflection3D, BaseMaterial3D.planar_reflection_*, REFLECTION, the camera's clip plane and
# raw output).
#   godot --path . --rendering-driver vulkan -s planar_reflection.gd [--rendering-method mobile | --rendering-driver opengl3]
#   -> "planar_reflection_check ok"
# A mirror floor (metallic white, roughness 0) under a PlanarReflection3D, a red box above it, a blue box below it -
# right in the reflection camera's way to the red box (only the clip plane keeps it out). Unshaded boxes: the same
# color seen from any side. The environment tone maps with AgX, exposure 1.4 and glow: the reflection must go through
# them once, like the box itself.
# 1. The reflection of the red box where its mirror image is: the box's own color (the reflection camera's output is
#    raw, the main camera tone maps both) - and not blue (the clip plane; not in Compatibility, which has none).
# 2. planar_reflection_amount 0: no box in the floor.
# 3. Roughness 0.6: the reflection blurred - red spills past the mirror image's edge.
# 4. The camera below the floor: the reflection is not rendered.
# 5. G6b: the camera above the floor but looking away from the mirror (its size out of view): not rendered.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var mirror: PlanarReflection3D
var floor_mat: StandardMaterial3D

const RED := Color(0.8, 0.1, 0.1)
const BLUE := Color(0.1, 0.1, 0.8)

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _box(size: Vector3, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	mi.material_override = m
	vp.add_child(mi)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(400, 300)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.02, 0.02, 0.02)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.4
	env.glow_enabled = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	we.environment = env
	vp.add_child(we)

	mirror = PlanarReflection3D.new()
	mirror.resolution_scale = 1.0
	vp.add_child(mirror)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	floor_mi.mesh = pm
	floor_mat = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(1, 1, 1)
	floor_mat.metallic = 1.0
	floor_mat.roughness = 0.0
	floor_mat.planar_reflection_enabled = true
	floor_mi.material_override = floor_mat
	mirror.add_child(floor_mi)

	_box(Vector3(1, 1, 1), Vector3(0, 1, -3), RED)
	_box(Vector3(2, 0.8, 0.8), Vector3(0, -0.6, 0.5), BLUE) # Below the floor, on the reflection camera's line of sight.

	cam = Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _image() -> Image:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	return _mshot(vp)

func _at(img: Image, p: Vector3, dx := 0) -> Color:
	var px := Vector2i(cam.unproject_position(p)) + Vector2i(dx, 0)
	var s := Color(0, 0, 0)
	for y in range(-1, 2):
		for x in range(-1, 2):
			s += img.get_pixelv(px + Vector2i(x, y))
	return s / 9.0

func _cs(c: Color) -> String:
	return "(%.3f, %.3f, %.3f)" % [c.r, c.g, c.b]

func _run() -> void:
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	cam.look_at_from_position(Vector3(0, 2, 4), Vector3(0, 0, -3))
	var img := await _image()
	_check(mirror.is_reflection_active(), "the reflection is rendered")
	var direct := _at(img, Vector3(0, 1, -3))
	var reflected := _at(img, Vector3(0, -1, -3))
	print("  red box: direct %s, its reflection %s (sRGB)" % [_cs(direct), _cs(reflected)])
	_check(absf(direct.r - reflected.r) < 0.06 and absf(direct.g - reflected.g) < 0.06 and absf(direct.b - reflected.b) < 0.06,
			"the reflection as bright and colored as the box (tone mapped once)")
	if not compat:
		_check(reflected.r > reflected.b * 2.0, "the reflection is red, not the blue box below the floor (the clip plane)")

	floor_mat.planar_reflection_amount = 0.0
	img = await _image()
	var none := _at(img, Vector3(0, -1, -3))
	print("  amount 0: %s" % _cs(none))
	_check(none.r < reflected.r * 0.5, "amount 0: no box in the floor")
	floor_mat.planar_reflection_amount = 1.0

	# Beside the mirror image's near right edge (dark when sharp).
	var edge := Vector3(0.5, -1.0, -2.5)
	var sharp := _at(await _image(), edge, 5).r
	floor_mat.roughness = 0.6
	var blurred := _at(await _image(), edge, 5).r
	print("  beside the mirror image's edge: roughness 0 red %.3f, roughness 0.6 red %.3f" % [sharp, blurred])
	_check(sharp < 0.15, "beside the sharp mirror image: dark (%.3f)" % sharp)
	_check(blurred > sharp + 0.03, "roughness blurs the reflection")
	floor_mat.roughness = 0.0

	cam.look_at_from_position(Vector3(0, -2, 4), Vector3(0, 0, -3))
	await _image()
	_check(not mirror.is_reflection_active(), "the camera below the mirror: no reflection rendered")

	cam.look_at_from_position(Vector3(0, 2, 4), Vector3(0, 5, 20))
	await _image()
	_check(not mirror.is_reflection_active(), "the mirror out of view: no reflection rendered")
	cam.look_at_from_position(Vector3(0, 2, 4), Vector3(0, 0, -3))
	await _image()
	_check(mirror.is_reflection_active(), "back in view: the reflection rendered again")

	if fails.is_empty():
		print("planar_reflection_check ok")
	else:
		print("planar_reflection_check FAILED: ", fails)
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
