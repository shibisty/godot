extends SceneTree
# Mariner F2: gathered depth of field (rendering/camera/depth_of_field/depth_of_field_mode = Gather).
#   godot --path . --rendering-driver vulkan -s dof.gd     -> "dof_check ok"     (DOF_SHOTS=1: /tmp/dof_*.png)
# Camera looking down -Z. A striped wall at 30 m with small bright spots (HDR highlights), a dark bar in focus at 8 m,
# a dark box at 1.5 m on the left. Far blur from 12 m, near blur closer than 4 m (CameraAttributesPractical, amount 0.2:
# ~13 px radius). Frames: no DOF, classic bokeh, gather.
# 1. The wall is blurred (stripe contrast down).
# 2. No halo at the sharp bar: the blurred wall right beside it is as bright as without the bar (the classic path
#    changes it), and the bar stays sharp.
# 3. The near box blurs both ways from its silhouette: darker outside, the wall shows through inside.
# 4. A highlight on the wall becomes a disc about the CoC wide, its energy kept.
# 5. The classic mode still blurs (setting 0).

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var attrs: CameraAttributesPractical
var bar: MeshInstance3D
const W := 640
const H := 360

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _shot(frames := 24) -> Image:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img

func _lum(img: Image, x: int, y: int) -> float:
	return img.get_pixel(clampi(x, 0, W - 1), clampi(y, 0, H - 1)).get_luminance()

# mean and standard deviation of the luminance in a rectangle
func _stats(img: Image, r: Rect2i) -> Vector2:
	var s := 0.0
	var s2 := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var v := _lum(img, x, y)
			s += v
			s2 += v * v
			n += 1
	var m := s / maxf(n, 1)
	return Vector2(m, sqrt(maxf(s2 / maxf(n, 1) - m * m, 0.0)))

func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	vp.add_child(mi)
	return mi

func _unlit(c: Color, energy := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if energy != 1.0:
		m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy)
	return m

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.use_hdr_2d = true
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	cam = Camera3D.new()
	cam.fov = 60.0
	vp.add_child(cam)
	attrs = CameraAttributesPractical.new()
	cam.attributes = attrs
	# the wall at 30 m: vertical stripes 0.6 m (about 7 px), gray 0.2 / 0.8
	var light := _unlit(Color(0.8, 0.8, 0.8))
	var dark := _unlit(Color(0.2, 0.2, 0.2))
	for i in range(-40, 40):
		_box(Vector3(0.6, 40.0, 0.2), Vector3(i * 0.6 + 0.3, 0.0, -30.0), light if i % 2 == 0 else dark)
	# highlights on the wall (right, upper part): tiny and very bright
	var hot := _unlit(Color(1, 1, 1), 3000.0)
	_box(Vector3(0.12, 0.12, 0.1), Vector3(18.0, 5.0, -29.85), hot)
	# the sharp bar in focus at 8 m, center-right
	bar = _box(Vector3(0.6, 20.0, 0.3), Vector3(1.6, 0.0, -8.0), _unlit(Color(0.02, 0.02, 0.02)))
	# the near box at 1.5 m on the left: its right edge at about x = 160 px
	_box(Vector3(2.0, 4.0, 0.2), Vector3(-1.4, 0.0, -1.5), _unlit(Color(0.0, 0.0, 0.0)))
	_run.call_deferred()

func _set_dof(on: bool, mode: int) -> void:
	ProjectSettings.set_setting("rendering/camera/depth_of_field/depth_of_field_mode", mode)
	attrs.dof_blur_far_enabled = on
	attrs.dof_blur_far_distance = 12.0
	attrs.dof_blur_far_transition = 5.0
	attrs.dof_blur_near_enabled = on
	attrs.dof_blur_near_distance = 4.0
	attrs.dof_blur_near_transition = 2.0
	attrs.dof_blur_amount = 0.2

# screen x of a world point
func _sx(p: Vector3) -> float:
	return cam.unproject_position(p).x

func _run() -> void:
	_check(int(ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_mode", -1)) == 1, "Gather is the default mode")
	_set_dof(false, 1)
	var ref := await _shot()
	_set_dof(true, 0)
	var classic := await _shot()
	_set_dof(true, 1)
	var gather := await _shot()
	# the same without the bar: its effect on the blurred wall beside it, apart from the stripes' pattern
	bar.visible = false
	var gather_nobar := await _shot()
	_set_dof(true, 0)
	var classic_nobar := await _shot()
	bar.visible = true
	_set_dof(true, 1)
	if OS.has_environment("DOF_SHOTS"):
		ref.save_png("/tmp/dof_ref.png")
		classic.save_png("/tmp/dof_classic.png")
		gather.save_png("/tmp/dof_gather.png")

	var bar_l := int(_sx(Vector3(1.3, 0, -8.0)))
	var bar_r := int(_sx(Vector3(1.9, 0, -8.0)))
	var near_r := int(_sx(Vector3(-0.4, 0, -1.6))) + 1 # left of the center the side face shows: the back edge
	print("  bar %d..%d px, near box edge %d px" % [bar_l, bar_r, near_r])

	# 1. the wall is blurred (left of the bar, away from the near box)
	var wall := Rect2i(near_r + 60, 40, bar_l - near_r - 90, 120)
	var s_ref := _stats(ref, wall)
	var s_cl := _stats(classic, wall)
	var s_ga := _stats(gather, wall)
	print("  wall stripes sd: none %.3f, classic %.3f, gather %.3f (mean %.3f / %.3f / %.3f)" % [s_ref.y, s_cl.y, s_ga.y, s_ref.x, s_cl.x, s_ga.x])
	_check(s_ga.y < s_ref.y * 0.4, "1: the wall is blurred (%.3f vs %.3f)" % [s_ga.y, s_ref.y])
	# the stripes are sRGB 0.2 / 0.8: linear mean 0.317 (the sharp frame's mean in a window depends on the stripe phase)
	var lin := (pow((0.2 + 0.055) / 1.055, 2.4) + pow((0.8 + 0.055) / 1.055, 2.4)) * 0.5
	_check(absf(s_ga.x - lin) < 0.03, "1: the blur keeps the mean (%.3f vs %.3f)" % [s_ga.x, lin])
	_check(s_cl.y < s_ref.y * 0.6, "5: the classic mode still blurs (%.3f)" % s_cl.y)

	# 2. no halo beside the sharp bar: the wall 2..8 px right and left of the bar, with the bar vs without it
	var beside := func(img: Image) -> float:
		return (_stats(img, Rect2i(bar_r + 2, 40, 6, 120)).x + _stats(img, Rect2i(bar_l - 8, 40, 6, 120)).x) * 0.5
	var halo_ga: float = beside.call(gather) / maxf(beside.call(gather_nobar), 1e-4)
	var halo_cl: float = beside.call(classic) / maxf(beside.call(classic_nobar), 1e-4)
	print("  beside the bar, with / without it: classic %.3f, gather %.3f" % [halo_cl, halo_ga])
	_check(halo_ga > 0.97 and halo_ga < 1.03, "2: no halo of the sharp bar on the blurred wall (%.3f; classic %.3f)" % [halo_ga, halo_cl])
	# the bar stays sharp: its middle is as dark as without DOF
	var mid := (bar_l + bar_r) / 2
	var bar_ga := _stats(gather, Rect2i(mid - 1, 40, 3, 120)).x
	var bar_ref := _stats(ref, Rect2i(mid - 1, 40, 3, 120)).x
	print("  bar middle: none %.4f, gather %.4f" % [bar_ref, bar_ga])
	_check(bar_ga < bar_ref + 0.06, "2: the bar in focus stays sharp (%.4f vs %.4f)" % [bar_ga, bar_ref])

	# 3. the near box blurs beyond its silhouette: darkening 2..8 px outside its edge, and its own edge 2..8 px inside
	#    lets the wall through (the classic path blurs it only inward)
	var outside := func(img: Image) -> float:
		return _stats(img, Rect2i(near_r + 2, 200, 6, 100)).x
	var inside := func(img: Image) -> float:
		return _stats(img, Rect2i(near_r - 8, 200, 6, 100)).x
	var o_ref: float = outside.call(ref)
	var o_cl: float = outside.call(classic)
	var o_ga: float = outside.call(gather)
	print("  outside the near box: none %.3f, classic %.3f, gather %.3f" % [o_ref, o_cl, o_ga])
	_check(o_ga < o_ref * 0.85, "3: the near box blurs beyond its silhouette (%.3f vs %.3f)" % [o_ga, o_ref])
	var i_ref: float = inside.call(ref)
	var i_ga: float = inside.call(gather)
	print("  inside the near box edge: none %.3f, classic %.3f, gather %.3f" % [i_ref, inside.call(classic), i_ga])
	_check(i_ga > i_ref + 0.03, "3: the wall shows through the blurred edge of the near box (%.3f vs %.3f)" % [i_ga, i_ref])

	# 4. the highlight: a disc about the CoC wide, energy kept
	var hp := cam.unproject_position(Vector3(18.0, 5.0, -29.85))
	var hr := Rect2i(int(hp.x) - 30, int(hp.y) - 30, 60, 60)
	var e_ref := 0.0
	var e_ga := 0.0
	var lit := 0
	var base := _stats(gather, Rect2i(int(hp.x) - 60, int(hp.y) + 40, 30, 20)).x
	for y in range(hr.position.y, hr.end.y):
		for x in range(hr.position.x, hr.end.x):
			e_ref += _lum(ref, x, y)
			var v := _lum(gather, x, y)
			e_ga += v
			if v > base + 1.0:
				lit += 1
	var e_base := base * hr.size.x * hr.size.y
	var e_ref_bg := _stats(ref, Rect2i(int(hp.x) - 60, int(hp.y) + 40, 30, 20)).x * hr.size.x * hr.size.y
	var k := (e_ga - e_base) / maxf(e_ref - e_ref_bg, 1e-3)
	var radius := sqrt(float(lit) / PI)
	print("  highlight: disc %d px (radius %.1f), energy gather / none %.2f" % [lit, radius, k])
	_check(radius > 6.0 and radius < 18.0, "4: the highlight is a disc about the CoC wide (radius %.1f px)" % radius)
	_check(k > 0.6 and k < 1.4, "4: the highlight keeps its energy (%.2f)" % k)

	print("dof_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
