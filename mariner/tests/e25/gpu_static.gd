extends SceneTree
# Mariner E25a: GPU static batches (GeometryInstance3D.gpu_static). A grid of 24×24 boxes and cylinders on a floor
# with a shadowed sun; the same scene drawn the stock way and from GPU static batches:
# 1. all eligible instances go into two batches (one per mesh), the frame looks the same (shadows too); the CPU culls
#    and sorts a few batches instead of hundreds of instances (objects in frame), no more draw calls;
# 2. the camera's batches draw only the instances inside the view (count read from the view commands);
# 3. a turned camera: the same as the stock way there too;
# 4. edits: move, delete, another material (own batches per mesh), hide — the same as the stock way after the same edits;
# 5. picking: instances_cull_ray finds a batched instance;
# 6. not eligible (instance shader parameter, transparency) — drawn on its own;
# 7. gpu_static off — back to the stock way.

var vp: SubViewport
var cam: Camera3D
var nodes: Array[MeshInstance3D] = []
var fails := 0
const N := 24
const STEP := 1.5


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
	cam.look_at_from_position(Vector3(-6, 14, -6), Vector3(14, 0, 14), Vector3.UP)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	vp.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(0.4, -1.0, 0.3), Vector3.UP)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	floor_mi.mesh = pm
	floor_mi.position = Vector3(30, 0, 30)
	vp.add_child(floor_mi)
	var box := BoxMesh.new()
	box.size = Vector3(0.8, 1.2, 0.8)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.3
	cyl.bottom_radius = 0.4
	cyl.height = 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.6, 0.4)
	box.material = mat
	cyl.material = mat
	for z in N:
		for x in N:
			var mi := MeshInstance3D.new()
			mi.mesh = box if (x + z) % 2 == 0 else cyl
			mi.position = Vector3(x * STEP, (0.6 if (x + z) % 2 == 0 else 1.0), z * STEP)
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
	# mean |a - b| (green) and the share of pixels that differ by more than 0.02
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


func _draws() -> Vector4i:
	# draw calls (camera, shadows), objects the CPU culled into the frame (camera, shadows)
	return Vector4i(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_OBJECTS_IN_FRAME))


func _cpu_ms(frames := 20) -> float:
	var t := 0.0
	for i in frames:
		await process_frame
		t += RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
	return t / frames


func _set_static(on: bool) -> void:
	for n in nodes:
		if is_instance_valid(n):
			n.gpu_static = on


func _info() -> Dictionary:
	return RenderingServer.scenario_get_gpu_static_info(vp.find_world_3d().scenario)


# Instances the camera's batches draw (view section commands; second uint of the first surface).
func _view_drawn() -> int:
	var rd := RenderingServer.get_rendering_device()
	var total := 0
	for mm in _info().get("multimeshes", []):
		var buf: RID = RenderingServer.multimesh_get_view_command_buffer_rd_rid(mm)
		if not buf.is_valid():
			return -1
		total += rd.buffer_get_data(buf, 4, 4).decode_u32(0)
	return total


func _visible_on_cpu() -> int:
	# instances whose bounding box touches the camera frustum (CPU reference for the GPU count)
	var planes := cam.get_frustum()
	var c := 0
	for n in nodes:
		if not is_instance_valid(n) or not n.visible:
			continue
		var ab := n.global_transform * n.get_aabb()
		var inside := true
		for p in planes:
			# p normal points out of the frustum
			var r := absf(p.normal.x) * ab.size.x * 0.5 + absf(p.normal.y) * ab.size.y * 0.5 + absf(p.normal.z) * ab.size.z * 0.5
			if p.distance_to(ab.get_center()) > r:
				inside = false
				break
		if inside:
			c += 1
	return c


func _run() -> void:
	print("E25a gpu static:")
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var ref := await _image(12)
	var d_cpu := _draws()
	var t_cpu := await _cpu_ms()
	_set_static(true)
	var img := await _image(12)
	var d_gpu := _draws()
	var t_gpu := await _cpu_ms()
	var info := _info()
	var active := 0
	for n in nodes:
		if n.is_gpu_static_active():
			active += 1
	print("  batches %d, batched %d, active %d of %d" % [info["batches"], info["instances"], active, nodes.size()])
	print("  objects culled on the CPU: camera %d -> %d, shadows %d -> %d; draw calls: camera %d -> %d, shadows %d -> %d" % [
		d_cpu.z, d_gpu.z, d_cpu.w, d_gpu.w, d_cpu.x, d_gpu.x, d_cpu.y, d_gpu.y])
	print("  render CPU time of the viewport: %.2f -> %.2f ms" % [t_cpu, t_gpu])
	_check(info["batches"] == 2 and info["instances"] == N * N and active == N * N, "1: all in two batches (one per mesh)")
	if OS.get_environment("SAVE") != "":
		img.save_png(OS.get_environment("SAVE"))
	var df := _diff(ref, img)
	print("  image vs stock: mean %.5f, pixels > 0.02: %.4f" % [df.x, df.y])
	_check(df.x < 0.002 and df.y < 0.005, "1: the same frame (shadows too)")
	_check(d_gpu.z <= 4 and d_cpu.z > 200 and d_gpu.x <= d_cpu.x, "1: the CPU culls batches, not instances; no more draw calls")

	# a view of a part of the grid
	cam.look_at_from_position(Vector3(10, 3, 10), Vector3(30, 0, 14), Vector3.UP)
	await _image(6)
	var drawn := _view_drawn()
	var expect := _visible_on_cpu()
	print("  camera draws %d instances of %d (CPU frustum test: %d)" % [drawn, N * N, expect])
	_check(drawn > 0 and drawn < N * N and absi(drawn - expect) <= expect / 10 + 4, "2: GPU-culled to the view")

	cam.look_at_from_position(Vector3(70, 10, 70), Vector3(40, 0, 40), Vector3.UP)
	var img2 := await _image(10)
	_set_static(false)
	var ref2 := await _image(12)
	df = _diff(ref2, img2)
	print("  turned camera: mean %.5f, pixels %.4f" % [df.x, df.y])
	_check(df.x < 0.002 and df.y < 0.005, "3: the same from another view")
	cam.look_at_from_position(Vector3(-6, 14, -6), Vector3(14, 0, 14), Vector3.UP)

	# edits on both paths
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.9, 0.1, 0.1)
	var _edit := func() -> void:
		nodes[5].position += Vector3(0, 1.5, 0)
		nodes[41].visible = false
		nodes[83].material_override = red
		nodes[84].material_override = red
	_set_static(true)
	await _image(4)
	_edit.call()
	var del: MeshInstance3D = nodes[122]
	del.queue_free()
	var img3 := await _image(12)
	info = _info()
	print("  after edits: batches %d, batched %d" % [info["batches"], info["instances"]])
	# the red override on a box and a cylinder: two more batches
	_check(info["batches"] == 4 and info["instances"] == N * N - 2, "4: material override -> own batches, hidden and deleted out")
	_set_static(false)
	var ref3 := await _image(12)
	df = _diff(ref3, img3)
	print("  edits vs stock: mean %.5f, pixels %.4f" % [df.x, df.y])
	_check(df.x < 0.002 and df.y < 0.005, "4: edits drawn the same")

	_set_static(true)
	await _image(4)
	var target: MeshInstance3D = nodes[300]
	var from := target.global_position + Vector3(0, 10, 0)
	var hits := RenderingServer.instances_cull_ray(from, target.global_position, vp.find_world_3d().scenario)
	_check(target.get_instance_id() in hits, "5: picking finds a batched instance")

	var odd: MeshInstance3D = nodes[401]
	odd.transparency = 0.5
	var odd2: MeshInstance3D = nodes[402]
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial; instance uniform vec4 tint : source_color = vec4(1.0); void fragment() { ALBEDO = tint.rgb; }"
	sm.shader = sh
	odd2.material_override = sm
	odd2.set_instance_shader_parameter("tint", Color(0, 1, 0))
	await _image(4)
	_check(not odd.is_gpu_static_active() and not odd2.is_gpu_static_active() and nodes[400].is_gpu_static_active(), "6: transparency / instance parameters drawn on their own")

	_set_static(false)
	await _image(4)
	_check(_info()["batches"] == 0, "7: off - no batches left")
	print("gpu_static_check ", "ok" if fails == 0 else "FAILED (%d)" % fails)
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
