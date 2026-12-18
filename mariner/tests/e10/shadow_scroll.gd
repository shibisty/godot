extends SceneTree
# E10c: scrolling the cascades of the directional shadow cache (Forward+). Run with a Vulkan driver:
#   godot --path . --rendering-driver vulkan -s shadow_scroll.gd   -> "scroll_check ok"
# The camera walks a path (across, along and toward the sun, up); the same path is drawn twice - with scrolling
# (the cached depth shifted, only the uncovered strips drawn) and without (every moved cascade redrawn) - and the
# images at every step compared. Then: a static caster moved during the walk, one hidden, one made dynamic - full
# redraws, and still the same image as without scrolling.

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


func _walk(path: Array, scroll: bool) -> Array:
	ProjectSettings.set_setting("rendering/lights_and_shadows/directional_shadow/cache_scrolling", scroll)
	cam.position = Vector3(0, 6, 8)
	await _frames(3)
	var imgs := []
	var a := _stats()
	for p in path:
		cam.position += p
		await _frames(1)
		imgs.append(await _image())
	var b := _stats()
	var counts := Vector3i(int(b.get("total_hits", 0)) - int(a.get("total_hits", 0)), int(b.get("total_refreshes", 0)) - int(a.get("total_refreshes", 0)), int(b.get("total_scrolls", 0)) - int(a.get("total_scrolls", 0)))
	return [imgs, counts]

# Pixels that differ by more than 8 in a channel (shadow edges where the shifted depth and the redrawn one differ by
# a float's rounding can flip a texel).
func _max_diff(a: Image, b: Image) -> int:
	var da := a.get_data()
	var db := b.get_data()
	var n := 0
	for i in range(0, da.size(), 3):
		if absi(int(da[i]) - int(db[i])) > 8 or absi(int(da[i + 1]) - int(db[i + 1])) > 8 or absi(int(da[i + 2]) - int(db[i + 2])) > 8:
			n += 1
	return n

func _compare_walks(name: String, path: Array, prepare: Callable) -> Vector3i:
	await prepare.call(true)
	var with_scroll = await _walk(path, true)
	await prepare.call(false)
	var without = await _walk(path, false)
	var worst := 0.0
	var worst_max := 0
	for i in path.size():
		worst = maxf(worst, _diff(with_scroll[0][i], without[0][i]))
		worst_max = maxi(worst_max, _max_diff(with_scroll[0][i], without[0][i]))
	if OS.get_environment("SCROLL_DEBUG") != "":
		with_scroll[0][path.size() - 1].save_png("/tmp/scroll_%s_on.png" % name)
		without[0][path.size() - 1].save_png("/tmp/scroll_%s_off.png" % name)
	var c: Vector3i = with_scroll[1]
	var c0: Vector3i = without[1]
	print("  %s: with scrolling (hits, refreshes, scrolls) %s, without %s; worst mean difference %.6f, at most %d pixels differ" % [name, c, c0, worst, worst_max])
	_check(worst < 0.00005 and worst_max <= 20, "%s: the same image as without scrolling (mean %.6f, %d pixels)" % [name, worst, worst_max])
	_check(c0.z == 0, "%s: no scrolls when off" % name)
	return c

func _settle(_scroll: bool) -> void:
	await _frames(40)

func _run() -> void:
	rs.directional_shadow_cache_set_enabled(true)
	cam.position = Vector3(0, 6, 8)
	await _frames(45)

	# 1. Walks: across the sun, along it, toward and away from it (the near plane moves: the depth offset), up.
	var across := []
	var along := []
	var mixed := []
	for i in 12:
		across.append(Vector3(0.37, 0, 0))
		along.append(Vector3(0, 0, -0.53))
		mixed.append(Vector3(0.21 * (1 if i % 3 else -2), 0.07 * (1 if i < 6 else -1), 0.29 * (1 if i % 2 else -1)))
	var c1 := await _compare_walks("across", across, _settle)
	_check(c1.z >= 40 and c1.y == 0, "across: the moved cascades scroll (%s)" % c1)
	var c2 := await _compare_walks("along", along, _settle)
	_check(c2.z >= 40 and c2.y == 0, "along: the moved cascades scroll (%s)" % c2)
	var c3 := await _compare_walks("mixed", mixed, _settle)
	_check(c3.z >= 40 and c3.y == 0, "mixed: the moved cascades scroll (%s)" % c3)
	var st := _stats()
	print("  stats: ", st)
	if OS.get_environment("SCROLL_QUICK") != "":
		print("scroll_check quick")
		quit()
		return

	# 2. A static caster in view moves during the walk: the cascades with it are redrawn, not scrolled.
	var moved := static_meshes[0]
	moved.position = Vector3(2, 2, -6)
	await _frames(45)
	var path2 := []
	for i in 6:
		path2.append(Vector3(0.37, 0, 0))
	var move_static := func(_s: bool) -> void:
		moved.position = Vector3(2, 2, -6)
		await _frames(45)
	var walk := func(scroll: bool) -> Array:
		ProjectSettings.set_setting("rendering/lights_and_shadows/directional_shadow/cache_scrolling", scroll)
		cam.position = Vector3(0, 6, 8)
		await _frames(3)
		var imgs := []
		var a := _stats()
		for i in path2.size():
			cam.position += path2[i]
			if i == 2:
				moved.position = Vector3(-3, 2, -10) # Static (mode STATIC below): cached right away.
			await _frames(1)
			imgs.append(await _image())
		var b := _stats()
		return [imgs, int(b.get("total_refreshes", 0)) - int(a.get("total_refreshes", 0))]
	moved.shadow_cache_mode = GeometryInstance3D.SHADOW_CACHE_MODE_STATIC
	await move_static.call(true)
	var r_on = await walk.call(true)
	await move_static.call(false)
	var r_off = await walk.call(false)
	var worst := 0.0
	for i in path2.size():
		worst = maxf(worst, _diff(r_on[0][i], r_off[0][i]))
	print("  static caster moved mid-walk: refreshes %d, worst difference %.6f" % [r_on[1], worst])
	_check(r_on[1] >= 1 and r_on[1] <= 8, "moved static caster: a redraw of the cascades it is in (%d)" % r_on[1])
	_check(worst < 0.0005, "moved static caster: same image as without scrolling (%.6f)" % worst)

	# 3. A static caster hidden mid-walk.
	var hidden := static_meshes[3]
	hidden.position = Vector3(-1, 2, -5)
	hidden.shadow_cache_mode = GeometryInstance3D.SHADOW_CACHE_MODE_STATIC
	var show := func(_s: bool) -> void:
		hidden.visible = true
		await _frames(45)
	var walk3 := func(scroll: bool) -> Array:
		ProjectSettings.set_setting("rendering/lights_and_shadows/directional_shadow/cache_scrolling", scroll)
		cam.position = Vector3(0, 6, 8)
		await _frames(3)
		var imgs := []
		for i in path2.size():
			cam.position += path2[i]
			if i == 2:
				hidden.visible = false
			await _frames(1)
			imgs.append(await _image())
		return imgs
	await show.call(true)
	var h_on = await walk3.call(true)
	await show.call(false)
	var h_off = await walk3.call(false)
	worst = 0.0
	for i in path2.size():
		worst = maxf(worst, _diff(h_on[i], h_off[i]))
	print("  static caster hidden mid-walk: worst difference %.6f" % worst)
	_check(worst < 0.0005, "hidden static caster: same image as without scrolling (%.6f)" % worst)

	# 4. Time per frame while walking (lavapipe): scrolled vs redrawn cascades, and how many casters the strips drew.
	var times := []
	for scroll in [true, false]:
		ProjectSettings.set_setting("rendering/lights_and_shadows/directional_shadow/cache_scrolling", scroll)
		cam.position = Vector3(0, 6, 8)
		await _frames(5)
		var t := Time.get_ticks_usec()
		for i in 20:
			cam.position += Vector3(0.37, 0, -0.2)
			await process_frame
		await RenderingServer.frame_post_draw
		times.append((Time.get_ticks_usec() - t) / 1000.0 / 20.0)
	print("scroll_time ms/frame walking (lavapipe): scrolling %.1f, redrawing %.1f" % [times[0], times[1]])

	rs.directional_shadow_cache_set_enabled(false)
	print("scroll_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
