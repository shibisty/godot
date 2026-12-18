extends SceneTree
# V2: GPU cluster LOD of single meshes (ArrayMesh.build_cluster_lod() + the Forward+ cut selection).
#   godot --path . --rendering-driver vulkan -s cluster_lod.gd     -> "cluster_lod_check ok"
# A rock (a displaced sphere, ~18k triangles) with its cluster DAG next to the same rock without one, each in its own
# viewport (sun with shadows on a ground plane), the same camera:
#   near   - 1 px threshold: the picture matches the full mesh, the cut has fewer triangles;
#   far    - far away: a much coarser cut, the picture still matches;
#   full   - threshold 0: the cut is the full detail (all triangles);
#   aside  - the rock half out of view: the camera list is smaller than the shadow list (the whole cut).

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
	m.roughness = 0.9
	am.surface_set_material(0, m)
	if cluster:
		am.build_cluster_lod()
	return am

var rock_cluster: ArrayMesh
var rock_full: ArrayMesh

func _viewport(cluster: bool) -> Array:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.4, 0.6)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.32, 0.38)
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
	gm.albedo_color = Color(0.45, 0.4, 0.3)
	ground.material_override = gm
	vp.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	vp.add_child(sun)
	var rock := MeshInstance3D.new()
	rock.mesh = rock_cluster if cluster else rock_full
	rock.position = Vector3(0, 0.8, 0)
	rock.scale = Vector3(1.5, 1.0, 1.2)
	vp.add_child(rock)
	var cam := Camera3D.new()
	cam.fov = 50.0
	vp.add_child(cam)
	cam.current = true
	return [vp, stats, cam]

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _diff(a: Image, b: Image) -> Vector2:
	# Pixels differing by more than 0.035 in a channel, over the pixels not of the background in either.
	var bg := a.get_pixel(0, 0)
	var differ := 0
	var drawn := 0
	for y in H:
		for x in W:
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - bg.r) + absf(ca.g - bg.g) + absf(ca.b - bg.b) < 0.03 and absf(cb.r - bg.r) + absf(cb.g - bg.g) + absf(cb.b - bg.b) < 0.03:
				continue
			drawn += 1
			if maxf(maxf(absf(ca.r - cb.r), absf(ca.g - cb.g)), absf(ca.b - cb.b)) > 0.035:
				differ += 1
	return Vector2(differ, drawn)

func _view(a: Array, b: Array, from: Vector3, to: Vector3, threshold: float) -> Array:
	for v in [a, b]:
		(v[2] as Camera3D).look_at_from_position(from, to)
		(v[0] as SubViewport).mesh_lod_threshold = threshold
	await _frames(6)
	var ia: Image = _mshot((a[0] as SubViewport))
	var ib: Image = _mshot((b[0] as SubViewport))
	return [ia, ib, (a[1].stats as PackedInt32Array).duplicate()]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	rock_cluster = _rock(true)
	rock_full = _rock(false)
	var total := rock_full.get_faces().size() / 3
	var clusters := rock_cluster.surface_get_cluster_count(0)
	print("  rock: %d triangles, %d clusters" % [total, clusters])
	_check(clusters > 0, "the rock has a cluster DAG")
	var a: Array = _viewport(true)
	var b: Array = _viewport(false)
	var save := OS.get_cmdline_user_args().has("save")

	var cases := [
		["near", Vector3(0.5, 1.6, 4.5), Vector3(0, 0.7, 0), 1.0],
		["far", Vector3(10, 6, 70), Vector3(0, 0.7, 0), 1.0],
		["full", Vector3(0.5, 1.6, 4.5), Vector3(0, 0.7, 0), 0.0],
		["aside", Vector3(-2.6, 1.6, 4.0), Vector3(-2.6, 0.9, 0), 1.0],
	]
	var results := {}
	for c in cases:
		var r: Array = await _view(a, b, c[1], c[2], c[3])
		var d := _diff(r[0], r[1])
		var s: PackedInt32Array = r[2]
		results[c[0]] = [d, s]
		print("  %-5s: camera %d triangles (%d clusters), shadow %d; %d of %d drawn pixels differ from the full mesh" % [c[0], s[0], s[2], s[1], int(d.x), int(d.y)])
		if save:
			(r[0] as Image).save_png("user://cluster_%s.png" % c[0])
			(r[1] as Image).save_png("user://cluster_%s_full.png" % c[0])

	var near: Array = results["near"]
	var far: Array = results["far"]
	var full: Array = results["full"]
	var aside: Array = results["aside"]
	_check(near[1][0] > 0 and near[1][0] < total, "near: a cut below the full detail (%d of %d)" % [near[1][0], total])
	_check(near[0].x <= near[0].y * 0.01, "near: the picture matches the full mesh (%d of %d pixels differ)" % [near[0].x, near[0].y])
	_check(far[1][0] > 0 and far[1][0] < total / 4, "far: a much coarser cut (%d of %d)" % [far[1][0], total])
	_check(far[0].x <= far[0].y * 0.02, "far: the picture matches the full mesh (%d of %d pixels differ)" % [far[0].x, far[0].y])
	_check(full[1][0] == total and full[1][1] == total, "threshold 0: the full detail (%d, %d of %d)" % [full[1][0], full[1][1], total])
	_check(full[0].x <= full[0].y * 0.002, "threshold 0: the same picture (%d of %d pixels differ)" % [full[0].x, full[0].y])
	_check(aside[1][0] > 0 and aside[1][0] < aside[1][1], "aside: the camera list is smaller than the shadow list (%d < %d)" % [aside[1][0], aside[1][1]])
	_check(aside[0].x <= aside[0].y * 0.01, "aside: the picture matches (%d of %d pixels differ)" % [aside[0].x, aside[0].y])
	if fails.is_empty():
		print("cluster_lod_check ok")
	else:
		print("cluster_lod_check FAILED: ", ", ".join(fails))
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
