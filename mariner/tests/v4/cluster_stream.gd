extends SceneTree
# V4: cluster LOD streaming (rendering/mesh_lod/cluster_streaming/pool_size_mb = 1 in this project).
#   godot --path . --rendering-driver vulkan -s cluster_stream.gd     -> "cluster_stream_check ok"
# Rocks (displaced spheres, ~18.7k triangles, ~0.4 MB of cluster indices each) with a cluster DAG; the same rocks
# without one in a second viewport are the reference:
#   start    - the first frames draw the resident coarse clusters, the finer pages arrive within some frames and the
#              picture converges to the full mesh's;
#   group a  - 8 rocks close by: more than the pool holds at full detail - it fills, nothing breaks, the picture stays
#              close to the full meshes';
#   group b  - another 8 rocks: group a's pages are evicted for them, b converges.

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

func _viewport(cluster: bool) -> Dictionary:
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
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	vp.add_child(sun)
	# Group a around x = -40, group b around x = +40; each rock its own mesh (own pages).
	var rocks := []
	for g in 2:
		for i in 8:
			var r := MeshInstance3D.new()
			r.mesh = _rock(cluster)
			r.position = Vector3((-40.0 if g == 0 else 40.0) + (i % 4) * 2.6 - 3.9, 1.0 + float(i / 4) * 2.2, 0.0)
			vp.add_child(r)
			rocks.append(r)
	var cam := Camera3D.new()
	cam.fov = 50.0
	vp.add_child(cam)
	cam.current = true
	return { "vp": vp, "stats": stats, "cam": cam, "rocks": rocks }

func _diff(a: Image, b: Image) -> float:
	var differ := 0
	var drawn := 0
	var bg := b.get_pixel(0, 0)
	for y in H:
		for x in W:
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - bg.r) + absf(ca.g - bg.g) + absf(ca.b - bg.b) < 0.03 and absf(cb.r - bg.r) + absf(cb.g - bg.g) + absf(cb.b - bg.b) < 0.03:
				continue
			drawn += 1
			if maxf(maxf(absf(ca.r - cb.r), absf(ca.g - cb.g)), absf(ca.b - cb.b)) > 0.04:
				differ += 1
	return float(differ) / maxi(drawn, 1)

func _look(a: Dictionary, b: Dictionary, x: float, dist: float) -> void:
	for v in [a, b]:
		(v.cam as Camera3D).look_at_from_position(Vector3(x, 2.2, dist), Vector3(x, 2.0, 0))

func _shot(a: Dictionary, b: Dictionary) -> Array:
	await RenderingServer.frame_post_draw
	return [_mshot((a.vp as SubViewport)), _mshot((b.vp as SubViewport)), (a.stats.stats as PackedInt32Array).duplicate(), RenderingServer.cluster_streaming_get_stats()]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := _viewport(true)
	var b := _viewport(false)
	var save := OS.get_cmdline_user_args().has("save")
	var s0: Dictionary = RenderingServer.cluster_streaming_get_stats()
	print("  streaming: ", s0)
	_check(s0.get("enabled", false), "streaming is on (pool %s indices)" % s0.get("pool_indices", 0))

	# Start: one rock of group a close up (the camera sees only it).
	_look(a, b, -43.9, 3.2)
	var first: Array = await _shot(a, b)
	for i in 30:
		await process_frame
	var settled: Array = await _shot(a, b)
	var d_first := _diff(first[0], first[1])
	var d_settled := _diff(settled[0], settled[1])
	print("  start  : first frame %d camera triangles (%.4f differ), after 30 frames %d (%.4f differ); %s" % [first[2][0], d_first, settled[2][0], d_settled, str(settled[3])])
	_check(first[2][0] < settled[2][0], "start: the first frame draws coarser clusters than later (%d < %d)" % [first[2][0], settled[2][0]])
	_check(d_settled <= 0.01, "start: the picture converges to the full mesh's (%.4f differ)" % d_settled)

	# Group a: all 8 rocks close by.
	_look(a, b, -40.0, 7.0)
	for i in 40:
		await process_frame
	var ga: Array = await _shot(a, b)
	var d_a := _diff(ga[0], ga[1])
	var sa: Dictionary = ga[3]
	print("  group a: %d camera triangles, %.4f differ; %s" % [ga[2][0], d_a, str(sa)])
	_check(sa.pool_used_indices <= sa.pool_indices, "group a: within the pool (%d of %d)" % [sa.pool_used_indices, sa.pool_indices])
	_check(d_a <= 0.03, "group a: close to the full meshes (%.4f differ)" % d_a)
	if save:
		(ga[0] as Image).save_png("user://stream_a.png")
		(ga[1] as Image).save_png("user://stream_a_full.png")

	# Group b: the other 8 rocks; group a's pages make room.
	_look(a, b, 40.0, 7.0)
	for i in 40:
		await process_frame
	var gb: Array = await _shot(a, b)
	var d_b := _diff(gb[0], gb[1])
	var sb: Dictionary = gb[3]
	print("  group b: %d camera triangles, %.4f differ; %s" % [gb[2][0], d_b, str(sb)])
	_check(sb.pages_evicted > sa.pages_evicted, "group b: pages of group a evicted (%d > %d)" % [sb.pages_evicted, sa.pages_evicted])
	_check(sb.pages_loaded > sa.pages_loaded, "group b: its pages loaded")
	_check(d_b <= 0.03, "group b: close to the full meshes (%.4f differ)" % d_b)
	if save:
		(gb[0] as Image).save_png("user://stream_b.png")
		(gb[1] as Image).save_png("user://stream_b_full.png")

	if fails.is_empty():
		print("cluster_stream_check ok")
	else:
		print("cluster_stream_check FAILED: ", ", ".join(fails))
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
