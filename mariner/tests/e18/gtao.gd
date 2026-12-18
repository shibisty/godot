extends SceneTree
# E18: GTAO with bent normals (Environment.ssao_gtao / ssao_bent_normals), ported from Spartan Engine (MIT).
#   godot --path . --rendering-driver vulkan -s gtao.gd     -> "gtao_check ok"
# A floor with two walls (at x = -1.5 and x = +1.5) and a box, lit only by a sky whose -X half is blue and +X half is
# red (ambient and reflections from the sky, no lights), seen from above.
# 1. GTAO darkens the corners and the contact of the box, the open floor stays as without AO (stock SSAO for scale).
# 2. Bent normals: next to the +X wall the floor sees the sky away from the wall (-X, blue), next to the -X wall the
#    red half; without bent normals both strips have the same hue.
# 3. Specular occlusion: a mirror-like floor near a wall reflects less sky with bent normals.
# 4. Temporal accumulation: a still camera converges (frame to frame differences shrink); a moved camera starts over
#    (no trail of the old picture).

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env := Environment.new()
var floor_mat := StandardMaterial3D.new()

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image(settle := 12) -> Image:
	await _frames(settle)
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img

func _mean(img: Image, r: Rect2i) -> Color:
	var s := Color(0, 0, 0, 0)
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			s += img.get_pixel(x, y)
			n += 1
	return s / max(1, n)

func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func _diff(a: Image, b: Image, r: Rect2i) -> float:
	var s := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			s += abs(ca.r - cb.r) + abs(ca.g - cb.g) + abs(ca.b - cb.b)
			n += 1
	return s / max(1, n)

# Screen rectangle around a world point (small square).
func _rect_at(p: Vector3, half := 4) -> Rect2i:
	var s := cam.unproject_position(p)
	return Rect2i(Vector2i(s) - Vector2i(half, half), Vector2i(half * 2, half * 2))

func _box(size: Vector3, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.3, 0.3)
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

	# Sky: -X half blue, +X half red. The panorama's longitude is checked by the camera below.
	var pano := Image.create(256, 128, false, Image.FORMAT_RGBF)
	for y in 128:
		for x in 256:
			var lon := (float(x) + 0.5) / 256.0 * TAU
			# Which half lands at -X is checked by the camera below.
			var side := sin(lon - PI)
			pano.set_pixel(x, y, Color(0.1, 0.1, 1.0) if side > 0.0 else Color(1.0, 0.1, 0.1))
	var psm := PanoramaSkyMaterial.new()
	psm.panorama = ImageTexture.create_from_image(pano)
	var sky := Sky.new()
	sky.sky_material = psm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ssao_radius = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6, 6)
	floor_mat.albedo_color = Color(0.3, 0.3, 0.3)
	floor_mat.roughness = 1.0
	pm.material = floor_mat
	floor_mi.mesh = pm
	vp.add_child(floor_mi)
	_box(Vector3(0.2, 1.5, 6), Vector3(1.6, 0.75, 0)) # +X wall.
	_box(Vector3(0.2, 1.5, 6), Vector3(-1.6, 0.75, 0)) # -X wall.
	_box(Vector3(0.5, 0.5, 0.5), Vector3(0, 0.25, -0.8))

	cam = Camera3D.new()
	cam.fov = 70
	vp.add_child(cam)
	_run.call_deferred()

func _top_view() -> void:
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, -1, -0.35), Vector3(0, 0, -1)), Vector3(0, 3.2, 1.2))

func _run() -> void:
	_check("ssao_gtao" in env and env.ssao_gtao == false and env.ssao_bent_normals == true, "properties and defaults")

	# Which sky colour is at -X: look that way.
	cam.transform = Transform3D(Basis.looking_at(Vector3(-1, 0.3, 0), Vector3.UP), Vector3(0, 3, 0))
	var look := await _image(4)
	var minus_x := _mean(look, Rect2i(140, 20, 40, 30))
	print("  sky towards -X: (%.2f, %.2f, %.2f)" % [minus_x.r, minus_x.g, minus_x.b])
	_check(minus_x.b > minus_x.r * 2.0, "sky is blue towards -X (the test's own setup)")

	_top_view()
	var open := _rect_at(Vector3(0.6, 0, 0.6)) # Open floor.
	var corner_p := _rect_at(Vector3(1.43, 0, 0.4)) # Floor next to the +X wall.
	var corner_m := _rect_at(Vector3(-1.43, 0, 0.4)) # Floor next to the -X wall.
	var contact := _rect_at(Vector3(0, 0, -0.52)) # Floor at the foot of the box (camera side).

	env.ssao_enabled = false
	var none := await _image()
	env.ssao_enabled = true
	env.ssao_gtao = false
	var stock := await _image()
	env.ssao_gtao = true
	env.ssao_bent_normals = false
	var gtao_plain := await _image(20)
	env.ssao_bent_normals = true
	var gtao_bent := await _image(20)
	if OS.has_environment("GTAO_SHOTS"):
		none.save_png("/tmp/gtao_none.png")
		stock.save_png("/tmp/gtao_stock.png")
		gtao_plain.save_png("/tmp/gtao_plain.png")
		gtao_bent.save_png("/tmp/gtao_bent.png")

	# 1. Occlusion.
	for item in [["open floor", open], ["+X corner", corner_p], ["-X corner", corner_m], ["box contact", contact]]:
		var r: Rect2i = item[1]
		print("  %s: no AO %.3f, stock SSAO %.3f, GTAO %.3f, GTAO + bent %.3f" % [item[0], _lum(_mean(none, r)), _lum(_mean(stock, r)), _lum(_mean(gtao_plain, r)), _lum(_mean(gtao_bent, r))])
	var open_ratio := _lum(_mean(gtao_plain, open)) / _lum(_mean(none, open))
	var corner_ratio := _lum(_mean(gtao_plain, corner_p)) / _lum(_mean(none, corner_p))
	var contact_ratio := _lum(_mean(gtao_plain, contact)) / _lum(_mean(none, contact))
	_check(open_ratio > 0.93, "open floor nearly unoccluded (%.3f)" % open_ratio)
	_check(corner_ratio < 0.9 and corner_ratio < open_ratio - 0.05, "corner occluded (%.3f)" % corner_ratio)
	_check(contact_ratio < 0.9 and contact_ratio < open_ratio - 0.05, "box contact occluded (%.3f)" % contact_ratio)

	# 2. Bent normals: hue of the strips next to the walls.
	var hue_p_plain := _mean(gtao_plain, corner_p)
	var hue_m_plain := _mean(gtao_plain, corner_m)
	var hue_p_bent := _mean(gtao_bent, corner_p)
	var hue_m_bent := _mean(gtao_bent, corner_m)
	var bias_p_plain: float = hue_p_plain.b / max(hue_p_plain.r, 1e-4)
	var bias_m_plain: float = hue_m_plain.b / max(hue_m_plain.r, 1e-4)
	var bias_p: float = hue_p_bent.b / max(hue_p_bent.r, 1e-4)
	var bias_m: float = hue_m_bent.b / max(hue_m_bent.r, 1e-4)
	print("  blue/red next to +X wall: %.3f -> %.3f with bent normals; next to -X wall: %.3f -> %.3f" % [bias_p_plain, bias_p, bias_m_plain, bias_m])
	_check(abs(bias_p_plain - bias_m_plain) < 0.1, "without bent normals both strips alike")
	_check(bias_p > bias_p_plain * 1.15, "+X strip turns towards the -X (blue) sky")
	_check(bias_m < bias_m_plain / 1.15, "-X strip turns towards the +X (red) sky")

	# 3. Specular occlusion: a smooth metal floor reflects the sky; the strip at the wall's foot reflects less.
	floor_mat.metallic = 1.0
	floor_mat.roughness = 0.35
	env.ssao_bent_normals = false
	var spec_plain := await _image(20)
	env.ssao_bent_normals = true
	var spec_bent := await _image(20)
	var spec_open := _lum(_mean(spec_bent, open)) / _lum(_mean(spec_plain, open))
	var spec_corner := _lum(_mean(spec_bent, corner_p)) / _lum(_mean(spec_plain, corner_p))
	print("  metal floor, bent / plain: open %.3f, at the +X wall %.3f" % [spec_open, spec_corner])
	_check(spec_corner < spec_open - 0.05, "reflection occluded next to the wall")
	floor_mat.metallic = 0.0
	floor_mat.roughness = 1.0

	# 4. Temporal accumulation. Right after a camera cut the history is empty; a still camera then converges, the
	# frame-to-frame change falls.
	var full := Rect2i(Vector2i.ZERO, vp.size)
	# Without the sky's specular for this step: its own frame-to-frame change (Godot 4.8 reflects the background more)
	# would hide the GTAO history's.
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	await _image(6)
	cam.position.x += 0.3
	var c0 := await _image(1)
	var c1 := await _image(1)
	var early := _diff(c0, c1, full)
	var s0 := await _image(12)
	var s1 := await _image(1)
	var late := _diff(s0, s1, full)
	print("  frame to frame: right after a camera cut %.5f, settled %.5f" % [early, late])
	_check(late < early * 0.75, "a still camera settles (%.5f -> %.5f)" % [early, late])
	# The first frame after a cut against the settled picture: noise only, no trail of the old view.
	var trail := _diff(c0, s1, full)
	print("  first frame after the cut vs settled: %.5f (a trail of the old view would be large)" % trail)
	_check(trail < 0.01, "no trail after a camera cut")
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# Off again = no AO.
	env.ssao_enabled = false
	_top_view()
	var off_again := await _image()
	_check(_diff(none, off_again, full) < 0.002, "off again = no AO")
	# Stock SSAO after GTAO still works (the texture formats differ).
	env.ssao_enabled = true
	env.ssao_gtao = false
	var stock_again := await _image()
	_check(_diff(stock, stock_again, full) < 0.01, "stock SSAO unchanged after GTAO (%.5f)" % _diff(stock, stock_again, full))

	print("gtao_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
