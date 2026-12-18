extends SceneTree
# F1: GTAO with a visibility bitmask (Environment.ssao_gtao_thickness).
#   godot --path . --rendering-driver vulkan -s gtao_thickness.gd     -> "gtao_thickness_check ok"
# A pole (25 cm, a trunk) stands 0.68 m in front of a wall, seen from the front. Horizon-based GTAO (thickness 0) takes the pole as
# a solid horizon and darkens the wall around it (a dark halo); with a thickness of 0.2 m the wall behind the pole sees
# past it and the halo fades. The foot of the pole on the floor and the corner of the wall stay occluded.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env := Environment.new()

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _image(settle := 24) -> Image:
	for i in settle:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img

func _lum_mean(img: Image, r: Rect2i) -> float:
	var s := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := img.get_pixel(x, y)
			s += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return s / max(1, n)

func _rect_at(p: Vector3, half := 3) -> Rect2i:
	var s := cam.unproject_position(p)
	return Rect2i(Vector2i(s) - Vector2i(half, half), Vector2i(half * 2, half * 2))

func _box(size: Vector3, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.5, 0.5)
	m.roughness = 1.0
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	vp.add_child(mi)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 240)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	env.background_mode = Environment.BG_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED # Godot 4.8 reflects a colour background: the ratios would include it.
	env.background_color = Color(1, 1, 1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ssao_enabled = true
	env.ssao_gtao = true
	env.ssao_radius = 1.5
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	_box(Vector3(6, 0.1, 6), Vector3(0, -0.05, 0)) # Floor.
	_box(Vector3(6, 3, 0.2), Vector3(0, 1.5, -1.0)) # Wall, front face at z = -0.9.
	_box(Vector3(0.25, 2.4, 0.25), Vector3(0, 1.2, -0.1)) # Pole (a trunk), 0.68 m in front of the wall.
	cam = Camera3D.new()
	cam.fov = 60
	vp.add_child(cam)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, -0.15, -1), Vector3.UP), Vector3(0, 1.6, 3.2))
	_run.call_deferred()

func _run() -> void:
	_check("ssao_gtao_thickness" in env and is_equal_approx(env.ssao_gtao_thickness, 0.5), "property and default")
	var halo := _rect_at(Vector3(0.22, 1.5, -0.9), 2) # Wall next to the pole (in the image).
	var far_wall := _rect_at(Vector3(1.6, 1.5, -0.9)) # Wall away from the pole.
	var foot := _rect_at(Vector3(0.0, 0.0, 0.06), 2) # Floor at the foot of the pole (camera side).
	var open := _rect_at(Vector3(1.4, 0.0, 1.0)) # Open floor.
	var corner := _rect_at(Vector3(1.6, 0.03, -0.86), 2) # Floor at the foot of the wall.

	env.ssao_enabled = false
	var none := await _image()
	env.ssao_enabled = true
	env.ssao_gtao_thickness = 0.0
	var horizon := await _image()
	env.ssao_gtao_thickness = 0.2
	var bitmask := await _image()
	if OS.has_environment("F_SHOTS"):
		none.save_png("/tmp/f1_none.png")
		horizon.save_png("/tmp/f1_horizon.png")
		bitmask.save_png("/tmp/f1_bitmask.png")

	var r := {}
	for item in [["halo", halo], ["far wall", far_wall], ["foot", foot], ["open floor", open], ["wall corner", corner]]:
		var a := _lum_mean(none, item[1])
		r[item[0]] = [_lum_mean(horizon, item[1]) / a, _lum_mean(bitmask, item[1]) / a]
		print("  %s: horizon %.3f, bitmask %.3f (of no AO)" % [item[0], r[item[0]][0], r[item[0]][1]])
	var halo_h: float = r["halo"][0] / r["far wall"][0]
	var halo_b: float = r["halo"][1] / r["far wall"][1]
	print("  wall next to the pole / far wall: horizon %.3f, bitmask %.3f" % [halo_h, halo_b])
	_check(halo_h < 0.98, "horizon-based GTAO leaves a halo (%.3f)" % halo_h)
	_check(1.0 - halo_b < 0.5 * (1.0 - halo_h), "the bitmask removes most of the halo (%.3f)" % halo_b)
	_check(r["foot"][1] < r["open floor"][1] - 0.05, "foot of the pole stays occluded")
	_check(r["wall corner"][1] < r["open floor"][1] - 0.05, "corner of the wall stays occluded")
	_check(r["open floor"][1] > 0.93, "open floor nearly unoccluded")

	print("gtao_thickness_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
