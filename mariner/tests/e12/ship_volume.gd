extends SceneTree
# E12 DG2: DDGI grid in the frame of the ship (DDGIVolume3D).
#   godot --path . --rendering-driver vulkan -s ship_volume.gd     -> "ship_check ok"
# A closed room lit by a lamp, all on the "ship" (camera too). The ship rolls 20 degrees and moves 1.7 m: in the ship's
# frame nothing changed, so the picture must stay the same right away. With the world grid only, the probes sit at other
# places relative to the walls after the move and the light changes until they converge again.

var fails := PackedStringArray()
var vp: SubViewport
var ship: Node3D
var cam: Camera3D
var env: Environment
var volume: DDGIVolume3D

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _box(parent: Node, size: Vector3, pos: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	b.material = mat
	m.mesh = b
	m.position = pos
	parent.add_child(m)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 180)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.raytracing_scene_enabled = true
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.65, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.6, 0.8)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ddgi_enabled = true
	env.ddgi_probe_count = Vector3i(16, 8, 16)
	env.ddgi_probe_spacing = 0.6
	env.ddgi_hysteresis = 0.85 # Converge within the 90 frames of each step (the test compares converged pictures).
	env.ddgi_rays_per_probe = 64
	we.environment = env
	vp.add_child(we)

	ship = Node3D.new()
	vp.add_child(ship)
	# Room on the ship: inside 4 x 2.6 x 4 m, walls 0.25 m, one red wall; off the whole meters on purpose.
	var c := Vector3(0.37, 1.3, -0.21)
	var w := Color(0.8, 0.8, 0.8)
	_box(ship, Vector3(4.5, 0.25, 4.5), c + Vector3(0, -1.425, 0), w)
	_box(ship, Vector3(4.5, 0.25, 4.5), c + Vector3(0, 1.425, 0), w)
	_box(ship, Vector3(0.25, 2.6, 4.0), c + Vector3(-2.125, 0, 0), Color(0.85, 0.08, 0.05))
	_box(ship, Vector3(0.25, 2.6, 4.0), c + Vector3(2.125, 0, 0), w)
	_box(ship, Vector3(4.5, 2.6, 0.25), c + Vector3(0, 0, -2.125), w)
	_box(ship, Vector3(4.5, 2.6, 0.25), c + Vector3(0, 0, 2.125), w)
	var lamp := OmniLight3D.new()
	lamp.position = c + Vector3(-1.2, 0.8, -1.2)
	lamp.omni_range = 6.0
	lamp.light_energy = 2.0
	lamp.light_color = Color(1.0, 0.85, 0.6)
	ship.add_child(lamp)
	cam = Camera3D.new()
	cam.fov = 80.0
	cam.position = c + Vector3(1.4, 0.0, 1.4)
	ship.add_child(cam)
	cam.current = true

	volume = DDGIVolume3D.new()
	volume.position = c
	volume.size = Vector3(6.0, 4.4, 6.0) # The room + a probe spacing on each side (the grid fades over its outer cell).
	volume.probe_spacing = 0.6
	volume.rays_per_probe = 64
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image(frames := 4) -> Image:
	await _frames(frames)
	return _mshot(vp)

func _mean(img: Image) -> Color:
	var s := Color(0, 0, 0, 0)
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			s += img.get_pixel(x, y)
			n += 1
	return s / max(1, n)

func _lum(c: Color) -> float:
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722

func _diff(a: Image, b: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			s += abs(ca.r - cb.r) + abs(ca.g - cb.g) + abs(ca.b - cb.b)
			n += 1
	return s / max(1, n)

# Image before the ship moves (converged), 3 frames after the move, converged after the move; the ship goes back.
func _move_test(label: String) -> Array:
	ship.transform = Transform3D()
	var before := await _image(90)
	ship.transform = Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(20.0)), Vector3(1.7, 0.4, -0.9))
	var right_after := await _image(3)
	var later := await _image(90)
	ship.transform = Transform3D()
	if OS.has_environment("DDGI_SHOTS"):
		later.save_png("/tmp/ship_%s_later.png" % label.replace(" ", "_"))
	var d_now := _diff(before, right_after)
	var d_later := _diff(before, later)
	print("  %s: change right after the move %.4f, after converging %.4f, mean luminance %.4f" % [label, d_now, d_later, _lum(_mean(before))])
	return [before, right_after, d_now, d_later]

func _run() -> void:
	cam.look_at(cam.global_position + Vector3(-1, -0.25, -1))
	_check("size" in volume and is_equal_approx(volume.probe_spacing, 0.6), "DDGIVolume3D properties")

	var world := await _move_test("world grid only")
	ship.add_child(volume)
	var local := await _move_test("ship grid")
	if OS.has_environment("DDGI_SHOTS"):
		(world[0] as Image).save_png("/tmp/ship_world_before.png")
		(world[1] as Image).save_png("/tmp/ship_world_after.png")
		(local[0] as Image).save_png("/tmp/ship_local_before.png")
		(local[1] as Image).save_png("/tmp/ship_local_after.png")
	_check(local[2] < 0.01, "ship grid: the picture holds right after the move (%.4f)" % local[2])
	_check(local[2] < world[2] * 0.5, "ship grid holds better than the world grid (%.4f < %.4f)" % [local[2], world[2]])
	_check(_lum(_mean(local[0])) > 0.01, "the lamp lights the room (%.4f)" % _lum(_mean(local[0])))

	# Hidden / removed: back to the world grid (same as without the volume, after converging).
	var w0: Image = world[0]
	var l0: Image = local[0]
	print("  world grid vs ship grid picture: %.4f" % _diff(w0, l0))
	volume.visible = false
	var hidden := await _image(90)
	_check(_diff(hidden, w0) < 0.5 * _diff(hidden, l0), "hidden volume: like the world grid (%.4f vs %.4f)" % [_diff(hidden, w0), _diff(hidden, l0)])
	volume.visible = true
	var shown := await _image(90)
	_check(_diff(shown, l0) < 0.5 * _diff(shown, w0), "shown again: like the ship grid (%.4f vs %.4f)" % [_diff(shown, l0), _diff(shown, w0)])
	volume.queue_free()
	var removed := await _image(90)
	_check(_diff(removed, w0) < 0.5 * _diff(removed, l0), "removed volume: like the world grid (%.4f vs %.4f)" % [_diff(removed, w0), _diff(removed, l0)])

	print("ship_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
