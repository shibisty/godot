extends SceneTree
# Mariner E25b: occlusion culling of GPU static batches (and indirect multimeshes with view culling) on the GPU, by the
# depth pyramid the CPU culls the other instances with. A grid of 24×24 boxes behind a wall with an occluder:
# 1. the camera in front of the wall (the outer columns in sight beside it): the batches draw only the instances the
#    wall doesn't hide - about as many as the CPU leaves of the same instances drawn the stock way; the frame is the
#    same as the stock way;
# 2. the camera above the wall: all instances in the view are drawn again;
# 3. back behind the wall: hidden again (after the occlusion timers);
# 4. ignore_occlusion_culling: those instances (an own batch) are drawn though hidden;
# 5. Viewport.use_hiz_occlusion_culling (depth of earlier frames instead of occluders): the same culling.

var vp: SubViewport
var cam: Camera3D
var nodes: Array[MeshInstance3D] = []
var wall: MeshInstance3D
var occluder: OccluderInstance3D
var fails := 0
const N := 24
const STEP := 1.5
const FRONT := Vector3(17, 2.5, -12)
const TARGET := Vector3(17, 1.5, 20)


func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 240)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.use_occlusion_culling = true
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
	cam.look_at_from_position(FRONT, TARGET, Vector3.UP)
	var sun := DirectionalLight3D.new()
	vp.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(0.4, -1.0, 0.3), Vector3.UP)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	floor_mi.mesh = pm
	floor_mi.position = Vector3(17, 0, 17)
	vp.add_child(floor_mi)
	# The wall: 12 m wide, 6 m high, in front of the middle of the grid (the outer columns stay in sight).
	wall = MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(12, 6, 0.5)
	wall.mesh = wm
	wall.position = Vector3(17, 3, -4)
	vp.add_child(wall)
	occluder = OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = wm.size
	occluder.occluder = bo
	occluder.position = wall.position
	vp.add_child(occluder)
	var box := BoxMesh.new()
	box.size = Vector3(0.8, 1.2, 0.8)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.6, 0.4)
	box.material = mat
	for z in N:
		for x in N:
			var mi := MeshInstance3D.new()
			mi.mesh = box
			mi.position = Vector3(x * STEP, 0.6, z * STEP)
			mi.rotation = Vector3(0, float(x * 7 + z * 3) * 0.1, 0)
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


func _objects() -> int:
	return vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME)


func _set_static(on: bool) -> void:
	for n in nodes:
		n.gpu_static = on


func _info() -> Dictionary:
	return RenderingServer.scenario_get_gpu_static_info(vp.find_world_3d().scenario)


# Instances the camera's batches draw, per batch multimesh.
func _view_drawn_list() -> Array[int]:
	var rd := RenderingServer.get_rendering_device()
	var out: Array[int] = []
	for mm in _info().get("multimeshes", []):
		var buf: RID = RenderingServer.multimesh_get_view_command_buffer_rd_rid(mm)
		out.append(rd.buffer_get_data(buf, 4, 4).decode_u32(0) if buf.is_valid() else -1)
	return out


func _view_drawn() -> int:
	var t := 0
	for d in _view_drawn_list():
		t += d
	return t


func _in_frustum() -> int:
	var planes := cam.get_frustum()
	var c := 0
	for n in nodes:
		var ab := n.global_transform * n.get_aabb()
		var inside := true
		for p in planes:
			var r := absf(p.normal.x) * ab.size.x * 0.5 + absf(p.normal.y) * ab.size.y * 0.5 + absf(p.normal.z) * ab.size.z * 0.5
			if p.distance_to(ab.get_center()) > r:
				inside = false
				break
		if inside:
			c += 1
	return c


func _run() -> void:
	print("E25b gpu occlusion:")
	# The stock way: the CPU culls the instances hidden by the wall.
	var ref := await _image(16)
	var cpu_objects := _objects() - 2 # Floor and wall.
	var frustum := _in_frustum()
	_set_static(true)
	var img := await _image(16)
	var drawn := _view_drawn()
	print("  in the view %d, stock way drawn (CPU occlusion) %d, GPU drawn %d" % [frustum, cpu_objects, drawn])
	_check(_info()["batches"] == 1 and _info()["instances"] == N * N, "1: one batch")
	_check(drawn < frustum * 2 / 3, "1: the wall hides instances on the GPU")
	# The GPU tests each instance's own box in view space, the CPU its world box: the GPU may hide a few more (the
	# same frame below shows none of them was visible).
	_check(drawn >= cpu_objects * 3 / 4 and drawn <= cpu_objects + cpu_objects / 4 + 8, "1: about as many as the CPU leaves")
	if OS.get_environment("SAVE") != "":
		img.save_png(OS.get_environment("SAVE") + "_front.png")
	var df := _diff(ref, img)
	print("  image vs stock: mean %.5f, pixels > 0.02: %.4f" % [df.x, df.y])
	_check(df.x < 0.002 and df.y < 0.005, "1: the same frame")

	# Above the wall: everything in the view is drawn.
	cam.look_at_from_position(Vector3(17, 30, -14), TARGET, Vector3.UP)
	await _image(6)
	var drawn_above := _view_drawn()
	var frustum_above := _in_frustum()
	print("  above the wall: in the view %d, GPU drawn %d" % [frustum_above, drawn_above])
	_check(drawn_above >= frustum_above - 2 and drawn_above <= frustum_above + frustum_above / 10 + 4, "2: all in the view drawn above the wall")

	cam.look_at_from_position(FRONT, TARGET, Vector3.UP)
	await _image(16)
	var drawn_back := _view_drawn()
	print("  back behind the wall: GPU drawn %d" % drawn_back)
	_check(absi(drawn_back - drawn) <= 4, "3: hidden again")

	# ignore_occlusion_culling: an own batch, never culled by occlusion.
	var ignored := 0
	for i in nodes.size():
		if (i / N) >= 12 and (i % N) >= 8 and (i % N) < 16:
			nodes[i].ignore_occlusion_culling = true
			ignored += 1
	await _image(16)
	var lists := _view_drawn_list()
	print("  ignore_occlusion_culling on %d hidden ones: batches %d, drawn per batch %s" % [ignored, _info()["batches"], str(lists)])
	_check(_info()["batches"] == 2 and lists.has(ignored), "4: ignore_occlusion_culling drawn though hidden")
	for n in nodes:
		n.ignore_occlusion_culling = false
	await _image(16)

	# Viewport.use_hiz_occlusion_culling: the depth of earlier frames instead of the occluders.
	occluder.visible = false
	vp.use_occlusion_culling = false
	await _image(8)
	var no_occ := _view_drawn()
	vp.use_hiz_occlusion_culling = true
	var img_hiz := await _image(24)
	var drawn_hiz := _view_drawn()
	print("  without occluders %d; depth of earlier frames: GPU drawn %d" % [no_occ, drawn_hiz])
	_check(no_occ >= frustum - 2 and drawn_hiz < frustum * 2 / 3, "5: the depth of earlier frames hides them too")
	vp.use_hiz_occlusion_culling = false
	_set_static(false)
	var ref_hiz := await _image(16)
	df = _diff(ref_hiz, img_hiz)
	print("  hiz image vs stock: mean %.5f, pixels %.4f" % [df.x, df.y])
	_check(df.x < 0.002 and df.y < 0.005, "5: the same frame")
	print("gpu_occlusion_check ", "ok" if fails == 0 else "FAILED (%d)" % fails)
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
