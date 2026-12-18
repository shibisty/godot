extends SceneTree
# E14b: indirect MultiMesh instances culled per shadow pass (RenderingServer.multimesh_set_indirect_shadow_culling).
#   godot --path . --rendering-driver vulkan -s shadow_cull.gd     -> "msc_check ok"
# A "forest" of 6400 posts over 400 x 400 m as one indirect MultiMesh (the instance count written into the command
# buffer, as a generator does), the sun with 4 cascades up to 150 m. Without culling every cascade draws all 6400; with
# it each cascade only the posts that touch it. The image must stay the same.

const SIDE := 80
const COUNT := SIDE * SIDE

var fails := PackedStringArray()
var vp: SubViewport
var mm: RID

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(480, 270)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.65, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.3, 0.35)
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 40, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 150.0
	vp.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 600)
	ground.mesh = plane
	vp.add_child(ground)
	var cam := Camera3D.new()
	cam.position = Vector3(1.5, 3.0, 2.5)
	cam.rotation_degrees = Vector3(-12, 20, 0)
	cam.far = 500.0
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _render_ms(frames: int) -> float:
	var total := 0.0
	for i in frames:
		await _frames(1)
		total += RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid()) + RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	return total / frames

func _diff(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.05:
				n += 1
	return n

func _run() -> void:
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 6.0, 0.6)
	mm = RenderingServer.multimesh_create()
	RenderingServer.multimesh_set_mesh(mm, box.get_rid())
	RenderingServer.multimesh_allocate_data(mm, COUNT, RenderingServer.MULTIMESH_TRANSFORM_3D, false, false, true)
	var data := PackedFloat32Array()
	data.resize(COUNT * 12)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in COUNT:
		var x := -200.0 + (i % SIDE) * 5.0 + rng.randf_range(-1.5, 1.5)
		var z := -200.0 + (i / SIDE) * 5.0 + rng.randf_range(-1.5, 1.5)
		var o := i * 12
		data[o + 0] = 1.0
		data[o + 3] = x
		data[o + 5] = 1.0
		data[o + 7] = 3.0
		data[o + 10] = 1.0
		data[o + 11] = z
	RenderingServer.multimesh_set_buffer(mm, data)
	var inst := RenderingServer.instance_create2(mm, vp.find_world_3d().scenario)
	await _frames(2)
	# The instance count, written on the GPU as a generator would (surface 0: {index count, instance count, ...}).
	var rd := RenderingServer.get_rendering_device()
	var count_bytes := PackedInt32Array([COUNT]).to_byte_array()
	RenderingServer.call_on_render_thread(func(): rd.buffer_update(RenderingServer.multimesh_get_command_buffer_rd_rid(mm), 4, 4, count_bytes))

	var ms_off := await _render_ms(12)
	var img_off := _mshot(vp)

	RenderingServer.multimesh_set_indirect_shadow_culling(mm, true)
	await _frames(3)
	var ms_on := await _render_ms(12)
	var img_on := _mshot(vp)
	var cmd_rid := RenderingServer.multimesh_get_shadow_command_buffer_rd_rid(mm)
	_check(cmd_rid.is_valid(), "shadow command buffer exists")
	var counts := PackedInt32Array()
	if cmd_rid.is_valid():
		var bytes := rd.buffer_get_data(cmd_rid)
		var u := bytes.to_int32_array()
		for s in u.size() / 5:
			counts.append(u[s * 5 + 1])
	var d := _diff(img_off, img_on)
	print("  instances per pass with culling: %s (without: %d each)" % [counts, COUNT])
	print("  render time without %.1f ms, with %.1f ms; differing pixels %d" % [ms_off, ms_on, d])
	_check(counts.size() >= 4, "a section per cascade (%d)" % counts.size())
	if counts.size() >= 4:
		var total := 0
		for c in counts:
			total += c
		_check(counts[0] > 0 and counts[0] < COUNT / 10, "the first cascade draws few posts (%d)" % counts[0])
		_check(total < COUNT * 4 / 2, "less than half of 4 x %d drawn in all cascades (%d)" % [COUNT, total])
		for i in range(1, 4):
			_check(counts[i] >= counts[i - 1], "farther cascades are larger (%s)" % counts)
	_check(d <= 30, "same image (%d px)" % d)

	RenderingServer.multimesh_set_indirect_shadow_culling(mm, false)
	await _frames(4)
	var d_back := _diff(img_off, _mshot(vp))
	_check(d_back <= 30, "off again: same image (%d px)" % d_back)

	RenderingServer.free_rid(inst)
	RenderingServer.free_rid(mm)
	print("msc_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
