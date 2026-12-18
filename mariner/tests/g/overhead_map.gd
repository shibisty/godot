extends SceneTree
# G1a: the overhead map (Environment.overhead_map_*) and its sky occlusion of the ambient light.
#   godot --path . --rendering-driver vulkan -s overhead_map.gd     -> "overhead_map_check ok"
# Ambient light only (a uniform color, no lights, no SSAO): a point's brightness with the map over its brightness
# without it (linear, the viewport image is sRGB) is the sky visibility the map gives it. Compared with the true cosine weighted sky visibility of the same
# point, ray cast here against the boxes of the scene:
#   * a canopy (6 x 6 m roof at 3 m on thin posts, open sides) - an overhang: sky through the sides only;
#   * a bridge (2 m wide, 20 m long, at 4 m) - covered, sky from the two open sides;
#   * the foot of a wall (4 m tall, 10 m long) - open, half the sky behind the wall;
#   * open ground - nearly the whole sky (the posts and walls on the horizon).
# Also: a camera move of less than half a texel changes nothing (the map moves in whole texels); off - no change.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env: Environment
var boxes: Array[AABB] = []

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _box(size: Vector3, pos: Vector3, color := Color(0.8, 0.8, 0.8)) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	b.material = mat
	m.mesh = b
	m.position = pos
	vp.add_child(m)
	boxes.append(AABB(pos - size * 0.5, size))

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(256, 160)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.6, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.overhead_map_size = 128.0
	env.overhead_map_height = 64.0
	env.overhead_map_resolution = 512 # 0.25 m texels.
	env.overhead_map_sky_occlusion_radius = 16.0
	we.environment = env
	vp.add_child(we)

	_box(Vector3(80, 0.2, 80), Vector3(0, -0.1, 0)) # Ground (its top at 0).
	# Canopy at x = -8: roof 6 x 0.3 x 6, underside at 3 m; posts 0.2 m at the corners.
	_box(Vector3(6, 0.3, 6), Vector3(-8, 3.15, 0))
	for c in [Vector2(-10.9, -2.9), Vector2(-5.1, -2.9), Vector2(-10.9, 2.9), Vector2(-5.1, 2.9)]:
		_box(Vector3(0.2, 3.0, 0.2), Vector3(c.x, 1.5, c.y))
	# Bridge at x = 8: 2 m wide (x 7..9), along z (-10..10), underside at 4 m; no piers in the middle.
	_box(Vector3(2, 0.3, 20), Vector3(8, 4.15, 0))
	# Wall at z = -12: 10 m long along x, 4 m tall, 0.3 m thick.
	_box(Vector3(10, 4, 0.3), Vector3(0, 2, -12))

	cam = Camera3D.new()
	cam.fov = 50.0
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image(frames := 4) -> Image:
	await _frames(frames)
	return _mshot(vp)

func _center(img: Image) -> float:
	var c := Vector2i(img.get_width() / 2, img.get_height() / 2)
	var s := 0.0
	var n := 0
	for y in range(c.y - 2, c.y + 3):
		for x in range(c.x - 2, c.x + 3):
			var p := img.get_pixel(x, y).srgb_to_linear() # The viewport image is sRGB.
			s += p.r * 0.2126 + p.g * 0.7152 + p.b * 0.0722
			n += 1
	return s / n

func _hit(o: Vector3, d: Vector3) -> bool:
	for b in boxes:
		if b.position.y < -0.05 and b.size.y < 0.5:
			continue # The ground.
		var t0 := 0.0
		var t1 := 1e9
		var ok := true
		for a in 3:
			var inv: float = 1.0 / d[a] if absf(d[a]) > 1e-9 else 1e9
			var ta: float = (b.position[a] - o[a]) * inv
			var tb: float = (b.end[a] - o[a]) * inv
			if ta > tb:
				var t := ta
				ta = tb
				tb = t
			t0 = maxf(t0, ta)
			t1 = minf(t1, tb)
			if t0 > t1:
				ok = false
				break
		if ok:
			return true
	return false

# True sky visibility of a floor point, cosine weighted about the up axis (stratified directions).
func _true_visibility(p: Vector3) -> float:
	var n := 48
	var seen := 0.0
	for i in n:
		for j in n:
			var u := (i + 0.5) / n
			var v := (j + 0.5) / n
			var r := sqrt(u)
			var phi := TAU * v
			var d := Vector3(r * cos(phi), sqrt(1.0 - u), r * sin(phi))
			if not _hit(p + Vector3(0, 0.01, 0), d):
				seen += 1.0
	return seen / (n * n)

# Brightness of the floor point p with the map over without it, seen from a camera in front of it.
func _ratio(p: Vector3, from: Vector3) -> Array:
	cam.position = from
	cam.look_at(p)
	env.overhead_map_enabled = false
	var off := _center(await _image())
	env.overhead_map_enabled = true
	var on := _center(await _image())
	return [on / maxf(off, 1e-4), off, on]

func _run() -> void:
	_check("overhead_map_enabled" in env and not env.overhead_map_enabled, "property and default")
	var points := [
		["open ground", Vector3(0, 0, 8), Vector3(0, 1.5, 13)],
		["under the canopy", Vector3(-8, 0, 0), Vector3(-8, 1.2, 5.5)],
		["under the bridge", Vector3(8, 0, 0), Vector3(3, 1.0, 0)],
		["at the foot of the wall", Vector3(0, 0, -11.2), Vector3(0, 1.5, -6)],
	]
	var results := {}
	for pt in points:
		var r: Array = await _ratio(pt[1], pt[2])
		var t := _true_visibility(pt[1])
		results[pt[0]] = [r[0], t]
		print("  %s: map %.3f (off %.3f, on %.3f), true sky visibility %.3f" % [pt[0], r[0], r[1], r[2], t])

	_check(absf(results["open ground"][0] - results["open ground"][1]) < 0.05, "open ground: as the true sky visibility (%.3f vs %.3f)" % results["open ground"])
	for name in ["under the canopy", "under the bridge", "at the foot of the wall"]:
		var m: float = results[name][0]
		var t: float = results[name][1]
		_check(absf(m - t) < 0.12, "%s: as the true sky visibility (%.3f vs %.3f)" % [name, m, t])
	# The same order as the true visibilities: the canopy darkest, then the foot of the wall, then the bridge.
	var order_map: bool = results["under the canopy"][0] < results["at the foot of the wall"][0] and results["at the foot of the wall"][0] < results["under the bridge"][0]
	var order_true: bool = results["under the canopy"][1] < results["at the foot of the wall"][1] and results["at the foot of the wall"][1] < results["under the bridge"][1]
	_check(order_map == order_true, "the same order as the true visibilities")

	# Whole texels: a camera move of 0.1 m (texel 0.25 m) under the canopy - the map does not change.
	cam.position = Vector3(-8, 1.2, 5.5)
	cam.look_at(Vector3(-8, 0, 0))
	var a := _center(await _image())
	cam.position += Vector3(0.1, 0, 0)
	cam.look_at(Vector3(-8, 0, 0))
	var b := _center(await _image())
	print("  camera moved 0.1 m: %.4f -> %.4f" % [a, b])
	_check(absf(a - b) < 0.01, "a small camera move does not change the occlusion (%.4f vs %.4f)" % [a, b])

	if OS.has_environment("OVERHEAD_SHOTS"):
		cam.position = Vector3(0, 6, 16)
		cam.look_at(Vector3(0, 0, 0))
		env.overhead_map_enabled = false
		(await _image()).save_png("/tmp/overhead_off.png")
		env.overhead_map_enabled = true
		(await _image()).save_png("/tmp/overhead_on.png")

	if fails.is_empty():
		print("overhead_map_check ok")
	else:
		print("overhead_map_check FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)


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
