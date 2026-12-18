extends SceneTree
# E13: occlusion culling of all instances by the depth of earlier frames (Viewport.use_hiz_occlusion_culling).
#   godot --path . --rendering-driver vulkan -s hiz.gd     -> "hiz_check ok"
# One world, two or three viewports with the same camera: A culls by the reprojected depth, B does not. The images
# must be the same in every frame (no popping, also while the camera moves past the edge of the wall and while the
# "ship" with the camera and its own wall moves and turns), and A must draw far fewer objects behind the wall.
# The project turns off rendering/occlusion_culling/jitter_projection: no 9-frame delay before an object is culled,
# so every wrong cull would show at once (the strictest case).

var fails := PackedStringArray()
var world_vp: SubViewport
var views: Array[SubViewport] = []
var cams: Array[Camera3D] = []
var ship: Node3D

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _box(parent: Node, size: Vector3, pos: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	b.material = mat
	m.mesh = b
	m.position = pos
	parent.add_child(m)

func _view(hiz: bool) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(320, 180)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.use_hiz_occlusion_culling = hiz
	root.add_child(vp)
	if world_vp == null:
		world_vp = vp
	else:
		vp.world_3d = world_vp.find_world_3d()
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	views.append(vp)
	cams.append(cam)
	return vp

func _initialize() -> void:
	_view(true) # A: Hi-Z culling (with the ship's reference frame in the ship part).
	_view(false) # B: none.
	_view(true) # C: Hi-Z culling without the reference frame (ship part only, for comparison).
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.65, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.4, 0.45)
	we.environment = env
	world_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	world_vp.add_child(sun)

	# The wall and 120 boxes behind it (world), a few boxes in front.
	_box(world_vp, Vector3(20, 10, 0.5), Vector3(0, 0, -10), Color(0.8, 0.8, 0.8))
	for i in 12:
		for j in 10:
			_box(world_vp, Vector3(1, 1, 1), Vector3(-11 + i * 2.0, -4.5 + j, -25 - (i % 3) * 3.0), Color(0.9, 0.3, 0.2))
	for i in 3:
		_box(world_vp, Vector3(1, 1, 1), Vector3(-3 + i * 3.0, -2, -6), Color(0.2, 0.6, 0.3))

	# The "ship": a deckhouse wall 4 m in front of the camera, moving with it (far from the first part).
	ship = Node3D.new()
	ship.position = Vector3(0, 0, -200)
	world_vp.add_child(ship)
	_box(ship, Vector3(6, 3, 0.3), Vector3(0, 0, -4), Color(0.9, 0.9, 0.8))
	for i in 60:
		for j in 5:
			_box(world_vp, Vector3(0.8, 0.8, 0.8), Vector3(-30 + i * 1.5, -2 + j * 1.0, -230), Color(0.3, 0.3, 0.9))
	_run.call_deferred()

func _set_cams(t: Transform3D) -> void:
	for c in cams:
		c.global_transform = t

func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func _objects(i: int) -> int:
	return views[i].get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME)

# Pixels that differ between viewport i and B (index 1).
func _diff(i: int) -> int:
	var a := _mshot(views[i])
	var b := _mshot(views[1])
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.1:
				n += 1
	return n

func _run() -> void:
	_check(world_vp.use_hiz_occlusion_culling and not views[1].use_hiz_occlusion_culling, "property")
	views[2].render_target_update_mode = SubViewport.UPDATE_DISABLED

	# 1. Static: after a few frames A draws only what is in front of / on the wall.
	_set_cams(Transform3D())
	for i in 12:
		await _frame()
	var obj_a := _objects(0)
	var obj_b := _objects(1)
	var d_static := _diff(0)
	print("  static: objects A %d, B %d; differing pixels %d" % [obj_a, obj_b, d_static])
	_check(obj_b >= 120 and obj_a < obj_b - 100, "boxes behind the wall culled (%d vs %d)" % [obj_a, obj_b])
	_check(d_static == 0, "same image when static (%d px)" % d_static)

	# 2. The camera moves past the edge of the wall (0.2 m per frame): revealed boxes must never be missing.
	var worst := 0
	var culled_frames := 0
	for f in 70:
		_set_cams(Transform3D(Basis(), Vector3(f * 0.2, 0, 0)))
		await _frame()
		worst = maxi(worst, _diff(0))
		if _objects(0) < _objects(1):
			culled_frames += 1
	print("  moving past the edge: worst differing pixels %d, frames with culling %d / 70" % [worst, culled_frames])
	_check(worst <= 20, "no popping while moving (%d px)" % worst)
	_check(culled_frames > 30, "culling while moving (%d frames)" % culled_frames)

	# 3. The ship with the camera and its deckhouse moves 1 m and turns 0.4 degree per frame (60 m/s at 60 fps).
	views[2].render_target_update_mode = SubViewport.UPDATE_ALWAYS
	world_vp.hiz_occlusion_reference_radius = 30.0
	var worst_ref := 0
	var worst_noref := 0
	var culled_ref := 0
	for f in 60:
		ship.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(f * 0.4)), Vector3(f * 1.0, 0, -200))
		world_vp.hiz_occlusion_reference = ship.global_transform
		_set_cams(ship.global_transform)
		await _frame()
		if f < 6:
			continue
		worst_ref = maxi(worst_ref, _diff(0))
		worst_noref = maxi(worst_noref, _diff(2))
		if _objects(0) < _objects(1):
			culled_ref += 1
	print("  ship: worst differing pixels with the reference frame %d, without %d; frames with culling %d / 54" % [worst_ref, worst_noref, culled_ref])
	_check(worst_ref <= 20, "no popping on the moving ship with the reference frame (%d px)" % worst_ref)
	_check(culled_ref > 40, "culling on the moving ship (%d frames)" % culled_ref)
	# Without the reference frame the deckhouse is moved like the world: objects next to it are wrongly culled.
	_check(worst_noref > 0, "without the reference frame the deckhouse culls wrongly (shows the frame matters, %d px)" % worst_noref)

	# 4. Off again: everything drawn.
	world_vp.use_hiz_occlusion_culling = false
	_set_cams(Transform3D())
	for i in 3:
		await _frame()
	_check(_objects(0) == _objects(1), "off again: all drawn (%d vs %d)" % [_objects(0), _objects(1)])

	print("hiz_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
