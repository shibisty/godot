extends SceneTree
# Stand-in (raytracing_mode Only, layer 20, viewport cull mask = layer 20) casts the traced shadow beyond the maps.
var vp: SubViewport
var pole_ref: MeshInstance3D
var cam: Camera3D
func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 240)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.raytracing_scene_enabled = true
	vp.set("raytracing_scene_cull_mask", 1 << 19)
	vp.set("raytracing_scene_distance", 60000.0)
	if OS.get_environment("FSR") != "":
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.scaling_3d_scale = 0.77
	if OS.get_environment("TAA") != "":
		vp.use_taa = true
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.restir_enabled = true
	we.environment = env
	vp.add_child(we)
	cam = Camera3D.new()
	cam.position = Vector3(2, 8, 0)
	cam.rotation = Vector3(-PI / 2, 0, 0)
	cam.far = 120000.0
	vp.add_child(cam)
	if OS.get_environment("SIDE") != "":
		cam.rotation = Vector3.ZERO
		cam.look_at_from_position(Vector3(-4, 5, 10), Vector3(1.5, 0, 0), Vector3.UP)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_mi.mesh = pm
	floor_mi.set("raytracing_mode", 2)
	vp.add_child(floor_mi)
	var pole := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.4, 4.0, 0.4)
	pole.mesh = bm
	if OS.get_environment("ARRAY") != "":
		# как TerraRtProxy: ArrayMesh только с вершинами, нормалями, индексами; материал без отсечения граней
		var src := bm.get_mesh_arrays()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = src[Mesh.ARRAY_VERTEX]
		arr[Mesh.ARRAY_NORMAL] = src[Mesh.ARRAY_NORMAL]
		arr[Mesh.ARRAY_INDEX] = src[Mesh.ARRAY_INDEX]
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat := StandardMaterial3D.new()
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if OS.get_environment("ARRAY") == "mat":
			am.surface_set_material(0, mat)
		pole.mesh = am
	if OS.get_environment("NOGI") != "":
		pole.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if OS.get_environment("NOCAST") != "":
		pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pole.position = Vector3(0, 2, 0)
	pole.layers = 1 << 19
	pole.set("raytracing_mode", 1)
	vp.add_child(pole)
	pole_ref = pole
	if OS.get_environment("BIG") != "":
		# как тайл TerraRtProxy: сетка m×m только для лучей, далеко в стороне
		var m := int(OS.get_environment("BIG"))
		var verts := PackedVector3Array()
		var nrm := PackedVector3Array()
		var idx := PackedInt32Array()
		for j in m:
			for i in m:
				verts.append(Vector3(i * 16.0, sin(i * 0.3) * 20.0, j * 16.0))
				nrm.append(Vector3.UP)
		for j in m - 1:
			for i in m - 1:
				var k := j * m + i
				idx.append_array([k, k + 1, k + m, k + 1, k + m + 1, k + m])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_INDEX] = idx
		for t in int(OS.get_environment("BIGN")) if OS.get_environment("BIGN") != "" else 1:
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var big := MeshInstance3D.new()
			big.mesh = am
			big.layers = 1 << 19
			big.set("raytracing_mode", 1)
			big.position = Vector3(5000.0 + t * 2100.0, -500.0, 5000.0)
			vp.add_child(big)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 3.0
	sun.light_angular_distance = 0.53
	sun.light_restir = true
	sun.set("restir_shadow_mode", 1)
	vp.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(1, -1, 0), Vector3.UP)
	_run.call_deferred()
func _run() -> void:
	if OS.get_environment("MOVE") != "":
		pole_ref.position += Vector3(0, 0, 30.0)     # прочь
		for i in 20:
			await process_frame
		pole_ref.position -= Vector3(0, 0, 30.0)     # обратно (как сдвиг начала координат)
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	var lit := img.get_pixelv(Vector2i(cam.unproject_position(Vector3(2, 0, 2)))).g
	var sh := img.get_pixelv(Vector2i(cam.unproject_position(Vector3(1.5, 0, 0)))).g
	print("lit %.3f in stand-in shadow %.3f" % [lit, sh])
	print("standin_check ", "ok" if sh < 0.3 * lit else "FAILED")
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
