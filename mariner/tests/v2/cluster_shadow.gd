extends SceneTree
# V3: each shadow pass draws its own cluster LOD cut of single meshes (error below a texel of its shadow map, its side
# planes), also of meshes the camera does not see.
#   godot --path . --rendering-driver vulkan -s cluster_shadow.gd     -> "cluster_shadow_check ok"
# A big rock with its cluster DAG next to the same rock without one, each in its own viewport, the same camera:
#   offscreen - the rock outside the view, its sun shadow on the ground in view: the shadow matches the full mesh's,
#               the shadow passes drew a cut (fewer triangles than the full mesh in each pass that has the rock);
#   far       - the camera farther away (the rock in a coarser cascade): fewer shadow triangles than near;
#   spot      - a spot light's shadow (perspective pass): matches.

const W := 256
const H := 160

var fails := PackedStringArray()

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _rock(cluster: bool) -> ArrayMesh:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 128
	s.rings = 72
	var arrays := s.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		var p := verts[i]
		var d := 0.07 * sin(p.x * 7.0) * sin(p.y * 9.0 + 1.0) * sin(p.z * 5.0 + 2.0) + 0.03 * sin(p.x * 23.0 + p.z * 17.0)
		verts[i] = p * (1.0 + d)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.6, 0.55, 0.5)
	am.surface_set_material(0, m)
	if cluster:
		am.build_cluster_lod()
	return am

var rock_cluster: ArrayMesh
var rock_full: ArrayMesh

func _viewport(cluster: bool) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.positional_shadow_atlas_size = 2048
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.4, 0.6)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.27, 0.32)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	var stats: CompositorEffect = null
	if cluster:
		var comp := Compositor.new()
		stats = load("res://lib/stats.gd").new()
		comp.compositor_effects = [stats]
		we.compositor = comp
	vp.add_child(we)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.47, 0.4)
	ground.material_override = gm
	vp.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-20, 90, 0) # Low, from +X: a long shadow towards -X.
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	vp.add_child(sun)
	var spot := SpotLight3D.new()
	spot.visible = false
	spot.light_energy = 200.0
	spot.spot_range = 60.0
	spot.spot_angle = 40.0
	spot.shadow_enabled = true
	vp.add_child(spot)
	var rock := MeshInstance3D.new()
	rock.mesh = rock_cluster if cluster else rock_full
	rock.scale = Vector3(4.0, 3.0, 3.5)
	rock.position = Vector3(0, 2.0, 0)
	vp.add_child(rock)
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.far = 400.0
	vp.add_child(cam)
	cam.current = true
	return { "vp": vp, "stats": stats, "cam": cam, "sun": sun, "spot": spot }

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _diff(a: Image, b: Image) -> Vector2:
	var differ := 0
	for y in H:
		for x in W:
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if maxf(maxf(absf(ca.r - cb.r), absf(ca.g - cb.g)), absf(ca.b - cb.b)) > 0.04:
				differ += 1
	return Vector2(differ, W * H)

func _shadowed(a: Image) -> int:
	# Pixels of the ground in shadow (darker than lit ground by far).
	var n := 0
	for y in H:
		for x in W:
			if a.get_pixel(x, y).get_luminance() < 0.32:
				n += 1
	return n

func _case(a: Dictionary, b: Dictionary, from: Vector3, to: Vector3, sun: bool) -> Array:
	for v in [a, b]:
		(v.cam as Camera3D).look_at_from_position(from, to)
		(v.sun as DirectionalLight3D).light_energy = 1.0 if sun else 0.0
		(v.sun as DirectionalLight3D).shadow_enabled = sun
		(v.spot as SpotLight3D).visible = not sun
		(v.spot as SpotLight3D).look_at_from_position(Vector3(10, 6, 0), Vector3(-14, 0, 0))
	for i in 8:
		if not sun:
			# A positional shadow is drawn again only when something changed: nudge the spot every frame.
			for v in [a, b]:
				(v.spot as SpotLight3D).rotate_y(0.0002 if i % 2 == 0 else -0.0002)
		await process_frame
	await RenderingServer.frame_post_draw
	var ia: Image = _mshot((a.vp as SubViewport))
	var ib: Image = _mshot((b.vp as SubViewport))
	return [ia, ib, (a.stats.stats as PackedInt32Array).duplicate()]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	rock_cluster = _rock(true)
	rock_full = _rock(false)
	var total := rock_full.get_faces().size() / 3
	var a := _viewport(true)
	var b := _viewport(false)
	var save := OS.get_cmdline_user_args().has("save")
	var cases := [
		["offscreen", Vector3(-17, 5, 8), Vector3(-15, 0, -1), true],
		["far", Vector3(-17, 25, 80), Vector3(-15, 0, -1), true],
		["spot", Vector3(-17, 5, 8), Vector3(-15, 0, -1), false],
	]
	var res := {}
	for c in cases:
		var r: Array = await _case(a, b, c[1], c[2], c[3])
		var d := _diff(r[0], r[1])
		var s: PackedInt32Array = r[2]
		res[c[0]] = [d, s, _shadowed(r[1])]
		print("  %-9s: camera %d triangles; shadow passes %d triangles (%d clusters, %d requests, %d did not fit); %d shadowed pixels, %d of %d pixels differ from the full mesh" % [c[0], s[0], s[4], s[5], s[7], s[6], _shadowed(r[1]), int(d.x), int(d.y)])
		if save:
			(r[0] as Image).save_png("user://shadow_%s.png" % c[0])
			(r[1] as Image).save_png("user://shadow_%s_full.png" % c[0])
	var off: Array = res["offscreen"]
	var far: Array = res["far"]
	var spot: Array = res["spot"]
	_check(off[1][0] <= total / 50, "offscreen: the camera all but culls the rock (%d triangles: spheres are conservative)" % off[1][0])
	_check(off[1][7] > 0 and off[1][6] == 0, "offscreen: shadow requests made (%d), all fit (%d)" % [off[1][7], off[1][6]])
	_check(off[1][4] > 0 and off[1][4] < total * off[1][7], "offscreen: the shadow passes drew cuts (%d < %d x %d)" % [off[1][4], total, off[1][7]])
	_check(off[2] > 300, "offscreen: the rock's shadow is in view (%d pixels)" % off[2])
	_check(off[0].x <= off[0].y * 0.01, "offscreen: the shadow matches the full mesh's (%d pixels differ)" % off[0].x)
	_check(far[1][7] > 0 and far[1][4] * far[1][7] < off[1][4] * far[1][7] + 1 and far[1][4] < off[1][4], "far: a coarser shadow cut (%d < %d triangles)" % [far[1][4], off[1][4]])
	_check(far[0].x <= far[0].y * 0.01, "far: the picture matches (%d pixels differ)" % far[0].x)
	_check(spot[1][7] > 0 and spot[1][4] > 0 and spot[1][4] < total * spot[1][7], "spot: the spot's shadow passes drew cuts (%d triangles, %d requests)" % [spot[1][4], spot[1][7]])
	_check(spot[0].x <= spot[0].y * 0.01, "spot: the shadow matches the full mesh's (%d pixels differ)" % spot[0].x)
	if fails.is_empty():
		print("cluster_shadow_check ok")
	else:
		print("cluster_shadow_check FAILED: ", ", ".join(fails))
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
