extends SceneTree
# Mariner AA1: BaseMaterial3D.ALPHA_ANTIALIASING_FRINGE (render_mode alpha_fringe) - analytic alpha-scissor edge.
# Unlit white on black, so a pixel is its coverage. Checks:
#   leaf  - a large leaf card: the fringe has partial pixels along the edge, the plain scissor has none, same area;
#   grass - grass to the horizon: far blades (mip-averaged alpha below 0.5) vanish with the scissor, not with the fringe;
#   moving - a moving leaf with TAA (motion vectors): the edge is still drawn (the surface is in the motion list).
# Prints "fringe_check ok".

var sv: SubViewport
var cam: Camera3D
var fails := []

func _initialize() -> void:
	_run.call_deferred()

func _tex(name: String) -> Texture2D:
	var l := Image.load_from_file(ProjectSettings.globalize_path("res://tex/%s_alpha256.png" % name))
	l.convert(Image.FORMAT_L8)
	var img := Image.create_empty(l.get_width(), l.get_height(), false, Image.FORMAT_LA8)
	var data := PackedByteArray()
	data.resize(l.get_width() * l.get_height() * 2)
	var src := l.get_data()
	for i in src.size():
		data[i * 2] = 255
		data[i * 2 + 1] = src[i]
	img.set_data(l.get_width(), l.get_height(), false, Image.FORMAT_LA8, data)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _mat(tex: Texture2D, fringe: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	if fringe:
		m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_FRINGE
	return m

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

# [sum of linear coverage, partial pixels, coverage in the top band (far)]
func _measure(band_top: int, band_bottom: int) -> Array:
	var img := _mshot(sv)
	var sum := 0.0
	var partial := 0
	var band := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var v := img.get_pixel(x, y).r
			var l := v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
			sum += l
			if l > 0.05 and l < 0.95:
				partial += 1
			if y >= band_top and y < band_bottom:
				band += l
	return [sum, partial, band]

func _check(cond: bool, what: String) -> void:
	print("fringe: ", "ok   " if cond else "FAIL ", what)
	if not cond:
		fails.append(what)

func _clear() -> void:
	for c in sv.get_children():
		if c is MeshInstance3D or c is MultiMeshInstance3D:
			c.queue_free()

func _run() -> void:
	sv = SubViewport.new()
	sv.size = Vector2i(640, 360)
	sv.own_world_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)
	cam = Camera3D.new()
	cam.fov = 50.0
	sv.add_child(cam)
	cam.current = true
	print("fringe: renderer ", RenderingServer.get_current_rendering_method())
	var leaf := _tex("serrated")
	var blade := _tex("blade")

	# Leaf.
	var res := {}
	for fringe in [false, true]:
		_clear()
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.2, 0.2)
		q.material = _mat(leaf, fringe)
		mi.mesh = q
		mi.position = Vector3(0, 0, -0.3)
		mi.rotation = Vector3(0.2, 0.3, 0.4)
		sv.add_child(mi)
		await _frames(4)
		res[fringe] = _measure(0, 0)
	print("fringe: leaf scissor sum %.0f partial %d, fringe sum %.0f partial %d" % [res[false][0], res[false][1], res[true][0], res[true][1]])
	_check(res[false][1] < 20, "plain scissor: no partial pixels")
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# Compatibility: the plain alpha scissor (the mode is Forward+ and Mobile).
		_check(res[true][1] < 20 and absf(res[true][0] / res[false][0] - 1.0) < 0.001, "Compatibility: the plain alpha scissor")
		print("fringe_check ", "ok" if fails.is_empty() else "FAIL " + ", ".join(fails))
		quit()
		return
	_check(res[true][1] > 300, "fringe: partial pixels along the edge")
	_check(absf(res[true][0] / res[false][0] - 1.0) < 0.02, "fringe: the same area as the scissor (2 %)")

	# Grass to the horizon.
	var rng := RandomNumberGenerator.new()
	for fringe in [false, true]:
		_clear()
		rng.seed = 7
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var q := QuadMesh.new()
		q.size = Vector2(0.06, 0.4)
		q.center_offset = Vector3(0, 0.2, 0)
		q.material = _mat(blade, fringe)
		mm.mesh = q
		mm.instance_count = 12000
		for k in mm.instance_count:
			var dist := 3.0 * pow(50.0, sqrt(rng.randf()))
			var ang := rng.randf_range(-0.85, 0.85)
			mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(sin(ang) * dist, 0.0, -cos(ang) * dist)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		sv.add_child(mmi)
		cam.position = Vector3(0, 1.6, 0)
		cam.rotation = Vector3(deg_to_rad(-8.0), 0, 0)
		await _frames(4)
		# The far band: just below the horizon.
		var horizon := int(180.0 - tan(deg_to_rad(-8.0)) / tan(deg_to_rad(25.0)) * 180.0)
		res[fringe] = _measure(horizon, horizon + 25)
	cam.position = Vector3.ZERO
	cam.rotation = Vector3.ZERO
	print("fringe: grass far band scissor %.1f fringe %.1f; total scissor %.0f fringe %.0f" % [res[false][2], res[true][2], res[false][0], res[true][0]])
	_check(res[true][2] > 2.0 * res[false][2] + 5.0, "grass: the far blades are kept")
	if RenderingServer.get_current_rendering_method() == "mobile":
		print("fringe_check ", "ok" if fails.is_empty() else "FAIL " + ", ".join(fails)) # Mobile: no TAA.
		quit()
		return

	# Moving leaf with TAA.
	_clear()
	sv.use_taa = true
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.2, 0.2)
	q.material = _mat(leaf, true)
	mi.mesh = q
	mi.position = Vector3(-0.05, 0, -0.3)
	mi.rotation = Vector3(0.2, 0.3, 0.4)
	sv.add_child(mi)
	await _frames(8)
	for i in 12:
		mi.position.x += 0.002
		await _frames(1)
	var moving := _measure(0, 0)
	print("fringe: moving with TAA sum %.0f partial %d" % [moving[0], moving[1]])
	_check(moving[1] > 300, "moving with TAA: the edge is drawn")
	print("fringe_check ", "ok" if fails.is_empty() else "FAIL " + ", ".join(fails))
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
