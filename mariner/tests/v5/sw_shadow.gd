extends SceneTree
# V5a: the software raster in orthogonal shadow passes. An indirect multimesh with software_raster and
# indirect_shadow_culling: in each directional cascade (and the object map E10b) the instances at most 32 texels across
# go to the software raster, their depth is merged into the shadow map; the others are drawn by the GPU.
#   godot --path . --rendering-driver vulkan -s sw_shadow.gd     -> "sw_shadow_check ok"
# The stones only cast shadows (SHADOW_CASTING_SETTING_SHADOWS_ONLY), so the picture is the lit ground and their
# shadows. Three viewports per case with the same scene:
#   gpu  - software_raster off (the reference);
#   sw   - software_raster on: the same shadows, the software raster drew triangles in the shadow passes;
#   none - no stones: how much of the picture the stones' shadows are.
# Cases: "cascades" - stones from 2 m to 55 m (near cascades: GPU, far ones: software); "object" - small stones on the
# layer of the sun's object shadow map (E10b, the ship's map), not in the cascades.

const W := 320
const H := 200
const STONE_LAYER := 1
const OBJECT_LAYER := 1 << 1

var fails := PackedStringArray()

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _stone_mesh() -> ArrayMesh:
	var s := SphereMesh.new()
	s.radius = 0.12
	s.height = 0.2
	s.radial_segments = 10
	s.rings = 5
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.get_mesh_arrays())
	return am

var mesh: ArrayMesh

func _stones(scenario: RID, software: bool, object: bool) -> Array:
	var count := 900 if object else 1500
	var mm := RenderingServer.multimesh_create()
	RenderingServer.multimesh_allocate_data(mm, count, RenderingServer.MULTIMESH_TRANSFORM_3D, false, false, true)
	RenderingServer.multimesh_set_mesh(mm, mesh.get_rid())
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 if object else 7
	var buf := PackedFloat32Array()
	for i in count:
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		var p: Vector3
		if object:
			# A 6 x 6 m patch of pebbles 0.4 m above the ground (a deck), in front of the camera.
			b = b.scaled(Vector3.ONE * rng.randf_range(0.25, 0.5))
			p = Vector3(rng.randf_range(-3.0, 3.0), 0.4 + rng.randf_range(0.0, 0.1), rng.randf_range(-9.0, -3.0))
		else:
			var dist := lerpf(2.0, 55.0, pow(rng.randf(), 1.3))
			b = b.scaled(Vector3.ONE * rng.randf_range(1.0, 3.0))
			p = Vector3(rng.randf_range(-0.55, 0.55) * dist, rng.randf_range(0.1, 0.4), -dist)
		buf.append_array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z])
	RenderingServer.multimesh_set_buffer(mm, buf)
	RenderingServer.multimesh_set_visible_instances(mm, count)
	RenderingServer.multimesh_set_custom_aabb(mm, AABB(Vector3(-35, -1, -60), Vector3(70, 3, 62)) if not object else AABB(Vector3(-4, 0, -10), Vector3(8, 1.5, 8)))
	RenderingServer.multimesh_set_indirect_view_culling(mm, true)
	RenderingServer.multimesh_set_indirect_shadow_culling(mm, true)
	RenderingServer.multimesh_set_software_raster(mm, software)
	var inst := RenderingServer.instance_create2(mm, scenario)
	RenderingServer.instance_geometry_set_cast_shadows_setting(inst, RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	RenderingServer.instance_set_layer_mask(inst, OBJECT_LAYER if object else STONE_LAYER)
	return [mm, inst]

func _viewport(stones: bool, software: bool, object: bool) -> Array:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.4, 0.6)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.25, 0.25)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	var comp := Compositor.new()
	var rb: CompositorEffect = load("res://lib/readback.gd").new()
	comp.compositor_effects = [rb]
	we.compositor = comp
	vp.add_child(we)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 300)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.8, 0.78, 0.7)
	ground.material_override = gm
	vp.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_blur = 0.0
	if object:
		sun.object_shadow_layers = OBJECT_LAYER
		sun.object_shadow_size = 2048
		sun.object_shadow_from_cascade = 0 # Only in the object map.
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.05
	cam.far = 200.0
	vp.add_child(cam)
	if object:
		cam.look_at_from_position(Vector3(0.0, 4.0, 1.0), Vector3(0, 0, -7))
	else:
		cam.look_at_from_position(Vector3(0.0, 6.0, 4.0), Vector3(0, 0, -18))
	cam.current = true
	var res := [vp, rb, RID(), RID()]
	if stones:
		var s := _stones(vp.find_world_3d().scenario, software, object)
		res[2] = s[0]
		res[3] = s[1]
	return res

func _shadow_mask(img: Image) -> PackedByteArray:
	# Ground pixels in shadow: darker than halfway between the lit and the shadowed ground.
	var mask := PackedByteArray()
	mask.resize(W * H)
	for y in H:
		for x in W:
			var c := img.get_pixel(x, y)
			var sky := absf(c.r - 0.3) < 0.02 and absf(c.g - 0.4) < 0.02 and absf(c.b - 0.6) < 0.02
			mask[y * W + x] = 1 if not sky and c.get_luminance() < 0.45 else 0
	return mask

func _case(object: bool) -> void:
	var name := "object" if object else "cascades"
	var gpu: Array = _viewport(true, false, object)
	var sw: Array = _viewport(true, true, object)
	var none: Array = _viewport(false, false, object)
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var ref: Image = _mshot((gpu[0] as SubViewport))
	var img: Image = _mshot((sw[0] as SubViewport))
	var bare: Image = _mshot((none[0] as SubViewport))
	if OS.get_cmdline_user_args().has("save"):
		ref.save_png("user://shadow_%s_gpu.png" % name)
		img.save_png("user://shadow_%s_sw.png" % name)
		bare.save_png("user://shadow_%s_none.png" % name)
	var m_ref := _shadow_mask(ref)
	var m_sw := _shadow_mask(img)
	var m_none := _shadow_mask(bare)
	var stone_shadow := 0
	var differ := 0
	var shadowed_ref := 0
	var shadowed_sw := 0
	for i in W * H:
		if m_ref[i] == 1 and m_none[i] == 0:
			stone_shadow += 1
		if m_ref[i] != m_sw[i]:
			differ += 1
		shadowed_ref += m_ref[i]
		shadowed_sw += m_sw[i]
	var st: PackedByteArray = sw[1].shadow_stats
	var tri: int = st.decode_u32(0) if st.size() >= 16 else -1
	var px: int = st.decode_u32(4) if st.size() >= 16 else -1
	var large: int = st.decode_u32(8) if st.size() >= 16 else -1
	var st_gpu: PackedByteArray = gpu[1].shadow_stats
	print("  %s: stone shadows %d pixels; software %d shadowed vs GPU %d, %d of %d pixels differ; shadow passes: %d triangles, %d texels, %d too large; GPU viewport stats %d bytes" % [name, stone_shadow, shadowed_sw, shadowed_ref, differ, W * H, tri, px, large, st_gpu.size()])
	_check(stone_shadow > W * H / 100, "%s: the stones cast shadows (%d pixels)" % [name, stone_shadow])
	_check(differ <= maxi(stone_shadow / 10, 40), "%s: the software shadows match the GPU's (%d pixels differ of %d)" % [name, differ, stone_shadow])
	_check(tri > 0 and px > 0, "%s: the software raster drew in the shadow passes (%d triangles)" % [name, tri])
	_check(large == 0, "%s: no triangle too large for the software raster (%d)" % [name, large])
	_check(st_gpu.size() == 0, "%s: no software shadows without software_raster" % name)
	if not object:
		var st_cam: PackedByteArray = sw[1].stats
		_check(st_cam.size() == 0 or st_cam.decode_u32(0) == 0, "%s: shadow-only stones are not in the camera's software raster" % name)
	for v in [gpu, sw, none]:
		if v[3].is_valid():
			RenderingServer.free_rid(v[3])
			RenderingServer.free_rid(v[2])
		(v[0] as SubViewport).queue_free()
	await process_frame

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	mesh = _stone_mesh()
	await _case(false)
	await _case(true)
	if fails.is_empty():
		print("sw_shadow_check ok")
	else:
		print("sw_shadow_check FAILED: ", ", ".join(fails))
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
