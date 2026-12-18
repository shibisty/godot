extends SceneTree
# Mariner E25c: mesh LOD and visibility range per instance for GPU static batches, and the fix of LOD for indirect
# multimeshes. A row of boxes going away from the camera (a mesh with a LOD that is visibly different: the top face only), a sun
# with shadows; the same scene drawn the stock way (per-instance CPU) and from GPU static batches:
# 1. LOD: the frame is the same as the stock way (the near boxes full, the far ones their LOD), and the LOD is in use
#    (frame differs from LOD off); the batch draws the instances in two LOD buckets;
# 2. visibility range (fade disabled, end 30 m): batched (one batch), the frame is the same as the stock way (shadows
#    too: out of range casts no shadow), fewer instances drawn; fade self - not batched;
# 3. indirect multimesh far away with a LOD mesh (no GPU culling): drawn whole (its commands hold the full mesh's index
#    count; a LOD's index buffer used to be read past its end).

var vp: SubViewport
var cam: Camera3D
var nodes: Array[MeshInstance3D] = []
var fails := 0
var lod_mesh: ArrayMesh
const ROWS := 5
const COUNT := 40
const STEP := 2.0


func _box_arrays() -> Array:
	# 24 vertices (4 per face), 36 indices; the LOD: the top face only.
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var faces := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
	for n: Vector3 in faces:
		var u := Vector3(n.y, n.z, n.x)
		var v := n.cross(u)
		var base := verts.size()
		for k in 4:
			var su := -1.0 if k == 0 or k == 3 else 1.0
			var sv := -1.0 if k < 2 else 1.0
			verts.append((n + u * su + v * sv) * 0.5)
			normals.append(n)
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	# Wind outward: Godot front faces are clockwise; flip each triangle if needed.
	for t in range(0, indices.size(), 3):
		var a := verts[indices[t]]
		var b := verts[indices[t + 1]]
		var c := verts[indices[t + 2]]
		if (b - a).cross(c - a).dot(normals[indices[t]]) > 0.0:
			var tmp := indices[t + 1]
			indices[t + 1] = indices[t + 2]
			indices[t + 2] = tmp
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


func _make_lod_mesh(edge: float) -> ArrayMesh:
	var arrays := _box_arrays()
	var full: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var lod := PackedInt32Array()
	lod.append_array(full.slice(12, 18)) # +Y only: far boxes lose their sides.
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {edge: lod})
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.6, 0.4)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, mat)
	return m


func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 240)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.3, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.25, 0.25)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)
	cam = Camera3D.new()
	cam.far = 500.0
	vp.add_child(cam)
	# Looking down the rows (+Z), from the side and above so each box's sides show.
	cam.look_at_from_position(Vector3(-6, 6, -6), Vector3(4, 0, 40), Vector3.UP)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	vp.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(-0.5, -1.0, 0.4), Vector3.UP)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 300)
	floor_mi.mesh = pm
	vp.add_child(floor_mi)
	lod_mesh = _make_lod_mesh(0.15)
	for r in ROWS:
		for i in COUNT:
			var mi := MeshInstance3D.new()
			mi.mesh = lod_mesh
			mi.position = Vector3(r * STEP, 0.6, i * STEP)
			mi.rotation = Vector3(0, float(i * 3 + r) * 0.05, 0)
			mi.scale = Vector3.ONE * (1.0 + 0.2 * float((i + r) % 3))
			vp.add_child(mi)
			nodes.append(mi)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func _image(frames := 8) -> Image:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img


func _diff(a: Image, b: Image) -> Vector2:
	var sum := 0.0
	var bad := 0
	for y in a.get_height():
		for x in a.get_width():
			var d := absf(a.get_pixel(x, y).g - b.get_pixel(x, y).g)
			sum += d
			if d > 0.02:
				bad += 1
	var n := float(a.get_width() * a.get_height())
	return Vector2(sum / n, bad / n)


func _set_static(on: bool) -> void:
	for n in nodes:
		n.gpu_static = on


func _info() -> Dictionary:
	return RenderingServer.scenario_get_gpu_static_info(vp.find_world_3d().scenario)


# [index count, instance count] of the first p_count view commands of the first batch (one surface).
func _commands(p_count: int) -> Array:
	var rd := RenderingServer.get_rendering_device()
	var mms: Array = _info().get("multimeshes", [])
	if mms.is_empty():
		return []
	var buf: RID = RenderingServer.multimesh_get_view_command_buffer_rd_rid(mms[0])
	var data := rd.buffer_get_data(buf, 0, 20 * p_count)
	var out := []
	for c in p_count:
		out.append([data.decode_u32(c * 20), data.decode_u32(c * 20 + 4)])
	return out


func _save(img: Image, name: String) -> void:
	if OS.get_environment("SAVE") != "":
		img.save_png(OS.get_environment("SAVE") + "_" + name + ".png")


func _run() -> void:
	print("E25c gpu lod / visibility range:")
	vp.mesh_lod_threshold = 1.0
	var ref := await _image(12)
	vp.mesh_lod_threshold = 0.0
	var ref_full := await _image(12)
	vp.mesh_lod_threshold = 1.0
	var df := _diff(ref, ref_full)
	print("  stock way, LOD on vs off: mean %.5f, pixels %.4f" % [df.x, df.y])
	_check(df.y > 0.005, "1: the LOD is in use in this view")
	_set_static(true)
	var img := await _image(12)
	_save(ref, "lod_ref")
	_save(img, "lod_gpu")
	df = _diff(ref, img)
	print("  LOD, batches vs stock: mean %.5f, pixels %.4f (batches %d)" % [df.x, df.y, _info()["batches"]])
	_check(_info()["batches"] == 1, "1: one batch")
	_check(df.x < 0.002 and df.y < 0.005, "1: the same frame as the stock way")
	var cmds := _commands(2)
	print("  view commands (index count, instances): %s" % str(cmds))
	_check(cmds.size() == 2 and cmds[0][0] == 36 and cmds[1][0] == 6 and cmds[0][1] > 0 and cmds[1][1] > 0, "1: two LOD buckets, both drawn")
	vp.mesh_lod_threshold = 0.0
	var img_full := await _image(8)
	df = _diff(ref_full, img_full)
	print("  LOD off, batches vs stock: mean %.5f, pixels %.4f" % [df.x, df.y])
	_check(df.x < 0.002 and df.y < 0.005, "1: LOD off - the same frame")
	vp.mesh_lod_threshold = 1.0

	# Visibility range: end 30 m, margin 2 m, fade disabled.
	_set_static(false)
	for n in nodes:
		n.visibility_range_end = 30.0
		n.visibility_range_end_margin = 2.0
	var ref_r := await _image(12)
	_set_static(true)
	var img_r := await _image(12)
	_save(ref_r, "range_ref")
	_save(img_r, "range_gpu")
	df = _diff(ref_r, img_r)
	var active := 0
	for n in nodes:
		if n.is_gpu_static_active():
			active += 1
	var cmds_r := _commands(2)
	var drawn: int = cmds_r[0][1] + cmds_r[1][1]
	print("  range, batches vs stock: mean %.5f, pixels %.4f; batched %d, drawn %d" % [df.x, df.y, active, drawn])
	_check(active == nodes.size() and _info()["batches"] == 1, "2: batched with a visibility range")
	_check(df.x < 0.002 and df.y < 0.005, "2: the same frame (shadows too)")
	_check(drawn > 0 and drawn < nodes.size() * 3 / 4, "2: out of range not drawn")
	nodes[0].visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	await _image(4)
	_check(not nodes[0].is_gpu_static_active() and nodes[1].is_gpu_static_active(), "2: fade self - not batched")
	_set_static(false)
	for n in nodes:
		n.visibility_range_end = 0.0
		n.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		n.visible = false

	# A user indirect multimesh with the LOD mesh, far away (whole-multimesh LOD on the CPU would pick the LOD).
	var mm := RenderingServer.multimesh_create()
	RenderingServer.multimesh_allocate_data(mm, 8, RenderingServer.MULTIMESH_TRANSFORM_3D, false, false, true)
	RenderingServer.multimesh_set_mesh(mm, lod_mesh.get_rid())
	var buf := PackedFloat32Array()
	for i in 8:
		buf.append_array([1, 0, 0, float(i) * 1.5 - 3.0, 0, 1, 0, 0.6, 0, 0, 1, 40.0])
	RenderingServer.multimesh_set_buffer(mm, buf)
	RenderingServer.multimesh_set_visible_instances(mm, 8)
	var mm_inst := RenderingServer.instance_create2(mm, vp.find_world_3d().scenario)
	cam.look_at_from_position(Vector3(3, 3, 25), Vector3(3, 0.6, 40), Vector3.UP)
	vp.mesh_lod_threshold = 0.0
	var mm_full := await _image(12)
	vp.mesh_lod_threshold = 50.0
	var mm_lod := await _image(12)
	_save(mm_full, "mm_full")
	_save(mm_lod, "mm_lod")
	df = _diff(mm_full, mm_lod)
	print("  indirect multimesh, LOD threshold 50 vs off: mean %.5f, pixels %.4f" % [df.x, df.y])
	_check(df.x < 0.0005 and df.y < 0.001, "3: indirect multimesh drawn whole")
	RenderingServer.free_rid(mm_inst)
	RenderingServer.free_rid(mm)
	print("gpu_lod_check ", "ok" if fails == 0 else "FAILED (%d)" % fails)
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
