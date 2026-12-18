extends SceneTree
# E10a: directional shadow cache. Run with a Vulkan driver (lavapipe on the server):
#   godot --path . --rendering-driver vulkan -s shadow_cache.gd
# Prints "sc_check ok" or "sc_check FAIL ..." and timings ("sc_time ...").

const N_STATIC := 400 # boxes in a field (static casters)
var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var sun: DirectionalLight3D
var dyn: MeshInstance3D
var static_meshes: Array[MeshInstance3D] = []
var rs := RenderingServer

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(480, 270)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.positional_shadow_atlas_size = 0
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.4, 0.5, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.25, 0.25, 0.25)
	vp.add_child(env)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 200.0
	sun.rotation_degrees = Vector3(-50, 30, 0)
	vp.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	ground.mesh = pm
	vp.add_child(ground)
	# Columns of ~2k triangles each: the static casters cost something to draw (like buildings or rocks).
	var box := CylinderMesh.new()
	box.top_radius = 0.75
	box.bottom_radius = 0.75
	box.height = 4.0
	box.radial_segments = 64
	box.rings = 16
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in N_STATIC:
		var m := MeshInstance3D.new()
		m.mesh = box
		m.position = Vector3(rng.randf_range(-90, 90), 2.0, rng.randf_range(-140, 10))
		vp.add_child(m)
		static_meshes.append(m)
	dyn = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.5
	sm.height = 3.0
	dyn.mesh = sm
	dyn.position = Vector3(0, 3, -8)
	vp.add_child(dyn)
	cam = Camera3D.new()
	cam.position = Vector3(0, 6, 8)
	cam.rotation_degrees = Vector3(-15, 0, 0)
	cam.far = 400.0
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image() -> Image:
	await RenderingServer.frame_post_draw
	return _mshot(vp)

func _diff(a: Image, b: Image) -> float:
	# Mean absolute difference over all channels, 0..1.
	var da := a.get_data()
	var db := b.get_data()
	var s := 0.0
	for i in range(0, da.size(), 7):
		s += abs(int(da[i]) - int(db[i]))
	return s / (da.size() / 7.0) / 255.0

func _shadow_draws() -> int:
	return int(vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))

func _stats() -> Dictionary:
	return rs.directional_shadow_cache_get_stats()

# Hits and refreshes during the next n frames (from the running totals).
func _count(n: int) -> Vector2i:
	var a := _stats()
	await _frames(n)
	var b := _stats()
	return Vector2i(int(b.get("total_hits", 0)) - int(a.get("total_hits", 0)), int(b.get("total_refreshes", 0)) - int(a.get("total_refreshes", 0)))

func _time_frames(n: int) -> float:
	await _frames(2)
	var t := Time.get_ticks_usec()
	await _frames(n)
	return (Time.get_ticks_usec() - t) / 1000.0 / n

func _run() -> void:
	# API present.
	_check(ClassDB.class_has_method("RenderingServer", "directional_shadow_cache_set_enabled"), "API")
	_check(GeometryInstance3D.SHADOW_CACHE_MODE_DYNAMIC == 2, "enum")

	# Reference without the cache.
	rs.directional_shadow_cache_set_enabled(false)
	await _frames(5)
	var ref := await _image()
	var draws_off := _shadow_draws()
	var t_off := await _time_frames(10)
	_check(not bool(_stats().get("enabled", false)), "stats enabled while off")

	# With the cache: first frames refresh, then everything settled is a hit.
	rs.directional_shadow_cache_set_enabled(true)
	await _frames(2)
	var s0 := _stats()
	_check(int(s0.get("cascades", 0)) == 4, "4 cascades: %s" % s0)
	await _frames(40) # > cache_static_after_frames (30): all boxes became static
	var s1 := _stats()
	print("  settled: ", s1)
	_check(int(s1.get("hits", 0)) == 4 and int(s1.get("refreshes", 0)) == 0, "all hits when still: %s" % s1)
	var img_cached := await _image()
	var d := _diff(ref, img_cached)
	print("  diff cached vs uncached: %.5f" % d)
	_check(d < 0.01, "image with cache close to without (%.5f)" % d)
	var draws_on := _shadow_draws()
	print("  shadow draws: off %d, on (hits) %d" % [draws_off, draws_on])
	_check(draws_on < draws_off, "fewer shadow draws with hits (%d vs %d)" % [draws_on, draws_off])
	var t_on := await _time_frames(10)
	print("sc_time ms/frame (lavapipe): off %.1f, on %.1f (%d static boxes)" % [t_off, t_on, N_STATIC])

	# Two cached frames are identical (no jitter of the cached depth).
	var a := await _image()
	await _frames(3)
	var b := await _image()
	_check(_diff(a, b) == 0.0, "cached frames identical (%.6f)" % _diff(a, b))

	# A moving (dynamic) object: its shadow moves, the cache keeps hitting.
	for i in 10:
		dyn.position.x += 0.6
		await process_frame
	await RenderingServer.frame_post_draw
	var s2 := _stats()
	_check(int(s2.get("refreshes", 0)) == 0 and int(s2.get("hits", 0)) == 4, "moving object: still hits: %s" % s2)
	var moved := await _image()
	rs.directional_shadow_cache_set_enabled(false)
	await _frames(3)
	var moved_ref := await _image()
	rs.directional_shadow_cache_set_enabled(true)
	await _frames(3)
	var dm := _diff(moved, moved_ref)
	print("  diff with moving object: %.5f" % dm)
	_check(dm < 0.01, "moving object shadow same as without cache (%.5f)" % dm)

	# A static box moves: refreshes, then hits again after settling.
	await _frames(40)
	static_meshes[0].position = Vector3(1, 2, -6)
	var c3 := await _count(3)
	_check(c3.y >= 1, "moved static -> refresh: %s" % c3)
	await _frames(40)
	var c4 := await _count(5)
	_check(c4.y == 0 and c4.x == 20, "settled again (5 frames x 4 hits): %s" % c4)
	var after := await _image()
	rs.directional_shadow_cache_set_enabled(false)
	await _frames(3)
	var after_ref := await _image()
	rs.directional_shadow_cache_set_enabled(true)
	await _frames(40)
	_check(_diff(after, after_ref) < 0.01, "after a static moved: same as without cache (%.5f)" % _diff(after, after_ref))

	# Camera moves a little: the near cascade (small grid step) moves - scrolled (E10c), far ones mostly hit.
	var cm := Vector2i()
	var s_before := int(_stats().get("total_scrolls", 0))
	for i in 10:
		cam.position.x += 0.05
		cm += await _count(1)
	var scrolls := int(_stats().get("total_scrolls", 0)) - s_before
	print("  camera 10 x 5 cm (hits, refreshes): ", cm, ", scrolls ", scrolls)
	_check(cm.x + cm.y + scrolls >= 30 and cm.x > 0 and cm.y == 0, "small camera moves: hits and scrolls: %s, %d" % [cm, scrolls])
	var cb := Vector2i()
	s_before = int(_stats().get("total_scrolls", 0))
	for i in 5:
		cam.position.x += 20.0
		cb += await _count(1)
	scrolls = int(_stats().get("total_scrolls", 0)) - s_before
	print("  camera 5 x 20 m (hits, refreshes): ", cb, ", scrolls ", scrolls)
	_check(cb.y + scrolls >= 16, "big camera moves: redrawn or scrolled: %s, %d" % [cb, scrolls])

	# Sun turns by less than the threshold (0.1 deg): cache kept; by more: refresh.
	await _frames(5)
	sun.rotation_degrees.y += 0.05
	var c6 := await _count(3)
	_check(c6.y == 0, "sun +0.05 deg: no refresh: %s" % c6)
	sun.rotation_degrees.y += 0.2
	var c7 := await _count(3)
	_check(c7.y >= 4, "sun +0.25 deg: refresh: %s" % c7)

	# Modes: DYNAMIC box is drawn every frame; STATIC sphere is cached even while moving.
	await _frames(5)
	var d0 := int(_stats().get("dynamic_instances", 0))
	static_meshes[1].shadow_cache_mode = GeometryInstance3D.SHADOW_CACHE_MODE_DYNAMIC
	await _frames(3)
	var d1 := int(_stats().get("dynamic_instances", 0))
	_check(d1 > d0, "mode dynamic: box drawn every frame (%d -> %d)" % [d0, d1])
	static_meshes[1].shadow_cache_mode = GeometryInstance3D.SHADOW_CACHE_MODE_AUTO

	# Turning the cache off frees it.
	rs.directional_shadow_cache_set_enabled(false)
	await _frames(2)
	_check(not bool(_stats().get("enabled", true)), "disabled")

	print("sc_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
