extends SceneTree
# E24a: AMD FSR 3.1 upscaler (Viewport.SCALING_3D_MODE_FSR3).
#   godot --path . --rendering-driver vulkan -s fsr3.gd     -> "fsr3_check ok"
# A checkered floor seen at a grazing angle (detail at every frequency), a few boxes, a moving red box on the dark
# right side. Reference: the native image (no scaling, no AA).
# 1. Static camera, 0.6 scale: FSR 3.1 converges closer to the native image than bilinear scaling, about as close as
#    FSR 2; same brightness; stable from frame to frame (the jitter is accumulated, not shown).
# 2. Without sharpening (no RCAS pass) the image is still there and a bit softer.
# 3. Moving box: its trail (ghosting) stays small, like FSR 2's.
# 4. Auto exposure (the exposure texture input): same brightness as bilinear scaling with the same exposure.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var mover: MeshInstance3D
const W := 480
const H := 270

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _grab() -> Image:
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img

func _lum(c: Color) -> float:
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722

# Mean absolute luminance difference over the left part (the static scene; the mover lives on the right).
func _err(a: Image, b: Image, x0 := 0, x1 := W * 2 / 3) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, H, 1):
		for x in range(x0, x1, 1):
			s += absf(_lum(a.get_pixel(x, y)) - _lum(b.get_pixel(x, y)))
			n += 1
	return s / n

func _mean(a: Image) -> float:
	var s := 0.0
	for y in range(0, H, 2):
		for x in range(0, W, 2):
			s += _lum(a.get_pixel(x, y))
	return s / ((H / 2) * (W / 2))

# Red left behind the moving box (left of its current position), relative to the box's own red.
func _trail(a: Image, box: Vector2i) -> Vector2:
	var trail := 0.0
	var own := 0.0
	for y in range(maxi(box.y - 25, 0), mini(box.y + 25, H)):
		for x in range(maxi(box.x - 140, 0), mini(box.x + 25, W)):
			var c := a.get_pixel(x, y)
			var red := maxf(c.r - maxf(c.g, c.b), 0.0)
			if x < box.x - 14:
				trail += red
			else:
				own += red
	return Vector2(trail, own)

func _mode(mode: int, scale: float, sharpness := 0.2) -> void:
	vp.scaling_3d_mode = mode
	vp.scaling_3d_scale = scale
	vp.fsr_sharpness = sharpness

func _static_image(mode: int, scale: float, sharpness := 0.2) -> Image:
	_mode(mode, scale, sharpness)
	mover.position = Vector3(3.2, 0.5, 0.0)
	await _frames(90)
	return _grab()

# The mover goes from left to right over 40 frames, one step per frame (the same positions in every run).
func _moving_image(mode: int, scale: float) -> Image:
	_mode(mode, scale)
	mover.position = Vector3(1.1, 0.5, 0.0)
	await _frames(30)
	for i in 40:
		mover.position.x = 1.1 + 0.04 * i
		await _frames(1)
	return _grab()

func _box_px() -> Vector2i:
	return Vector2i(cam.unproject_position(mover.global_position))

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.use_taa = false
	root.add_child(vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.25, 0.25)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = false
	vp.add_child(sun)

	# 4-texel checks: aliasing-prone at a grazing angle.
	var img := Image.create(256, 256, true, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			var on := ((x / 4) + (y / 4)) % 2 == 0
			img.set_pixel(x, y, Color(0.9, 0.9, 0.9) if on else Color(0.1, 0.1, 0.1))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = tex
	floor_mat.uv1_scale = Vector3(6, 6, 1)
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	floor_mi.mesh = pm
	floor_mi.material_override = floor_mat
	floor_mi.position = Vector3(-2.0, 0, -3.0)
	vp.add_child(floor_mi)

	var box_mat := StandardMaterial3D.new()
	box_mat.albedo_color = Color(0.3, 0.6, 0.9)
	for i in 4:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.4, 0.8 + 0.3 * i, 0.4)
		b.mesh = bm
		b.material_override = box_mat
		b.position = Vector3(-2.5 + i * 0.9, bm.size.y * 0.5, -1.0 - i * 0.7)
		b.rotation_degrees.y = 20.0 * i
		vp.add_child(b)

	# The mover: emissive red on the dark (no floor) right side.
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(1.0, 0.05, 0.05)
	mover = MeshInstance3D.new()
	var mb := BoxMesh.new()
	mb.size = Vector3(0.3, 0.3, 0.3)
	mover.mesh = mb
	mover.material_override = red
	vp.add_child(mover)

	cam = Camera3D.new()
	cam.position = Vector3(0, 1.4, 3.0)
	cam.rotation_degrees = Vector3(-14, 0, 0)
	cam.fov = 60
	vp.add_child(cam)
	cam.current = true

	_run.call_deferred()

func _run() -> void:
	await _frames(10)
	print("fsr3: renderer ", RenderingServer.get_current_rendering_method(), ", ", RenderingServer.get_video_adapter_name())

	# 1. Static image.
	var native := await _static_image(Viewport.SCALING_3D_MODE_BILINEAR, 1.0)
	var bilinear := await _static_image(Viewport.SCALING_3D_MODE_BILINEAR, 0.6)
	var fsr2 := await _static_image(Viewport.SCALING_3D_MODE_FSR2, 0.6)
	var fsr3 := await _static_image(Viewport.SCALING_3D_MODE_FSR3, 0.6)
	await _frames(1)
	var fsr3_next := _grab()
	var e_bil := _err(bilinear, native)
	var e_fsr2 := _err(fsr2, native)
	var e_fsr3 := _err(fsr3, native)
	var m_nat := _mean(native)
	var m_fsr3 := _mean(fsr3)
	var flicker := _err(fsr3, fsr3_next)
	print("fsr3: error vs native: bilinear %.4f, FSR 2 %.4f, FSR 3.1 %.4f; mean native %.4f FSR 3.1 %.4f; frame to frame %.4f" % [e_bil, e_fsr2, e_fsr3, m_nat, m_fsr3, flicker])
	_check(m_fsr3 > 0.02, "FSR 3.1 image is not black")
	_check(absf(m_fsr3 - m_nat) < 0.03 * m_nat + 0.002, "FSR 3.1 keeps the brightness")
	_check(e_fsr3 < e_bil, "FSR 3.1 is closer to native than bilinear")
	_check(e_fsr3 < 1.3 * e_fsr2, "FSR 3.1 is about as close as FSR 2")
	_check(flicker < 0.25 * e_bil, "FSR 3.1 is stable from frame to frame")

	# 2. No sharpening (sharpness 2 -> no RCAS pass).
	var soft := await _static_image(Viewport.SCALING_3D_MODE_FSR3, 0.6, 2.0)
	var e_soft := _err(soft, native)
	print("fsr3: without sharpening %.4f, mean %.4f" % [e_soft, _mean(soft)])
	_check(_mean(soft) > 0.02 and absf(_mean(soft) - m_nat) < 0.03 * m_nat + 0.002, "FSR 3.1 without sharpening keeps the brightness")
	_check(e_soft < e_bil, "FSR 3.1 without sharpening is closer to native than bilinear")

	# 3. Moving box.
	var mv_native := await _moving_image(Viewport.SCALING_3D_MODE_BILINEAR, 1.0)
	var bx := _box_px()
	var mv_fsr2 := await _moving_image(Viewport.SCALING_3D_MODE_FSR2, 0.6)
	var mv_fsr3 := await _moving_image(Viewport.SCALING_3D_MODE_FSR3, 0.6)
	var t_nat := _trail(mv_native, bx)
	var t_fsr2 := _trail(mv_fsr2, bx)
	var t_fsr3 := _trail(mv_fsr3, bx)
	print("fsr3: box at %s; trail/own native %.1f/%.1f, FSR 2 %.1f/%.1f, FSR 3.1 %.1f/%.1f" % [str(bx), t_nat.x, t_nat.y, t_fsr2.x, t_fsr2.y, t_fsr3.x, t_fsr3.y])
	_check(t_fsr3.y > 0.5 * t_nat.y, "FSR 3.1 shows the moving box")
	# The window behind the box also catches the box's own left edge: compare with the native image.
	var ghost3 := maxf(t_fsr3.x - t_nat.x, 0.0)
	var ghost2 := maxf(t_fsr2.x - t_nat.x, 0.0)
	_check(ghost3 < 0.1 * t_nat.y, "FSR 3.1 leaves little trail behind the moving box")
	_check(ghost3 < ghost2 * 1.5 + 0.05 * t_nat.y, "FSR 3.1 trail is no worse than FSR 2's")

	# 4. Auto exposure.
	var attributes := CameraAttributesPractical.new()
	attributes.auto_exposure_enabled = true
	attributes.auto_exposure_speed = 20.0
	cam.attributes = attributes
	var ae_bil := await _static_image(Viewport.SCALING_3D_MODE_BILINEAR, 0.6)
	var ae_fsr3 := await _static_image(Viewport.SCALING_3D_MODE_FSR3, 0.6)
	print("fsr3: auto exposure mean bilinear %.4f, FSR 3.1 %.4f" % [_mean(ae_bil), _mean(ae_fsr3)])
	_check(_mean(ae_fsr3) > 0.02 and absf(_mean(ae_fsr3) - _mean(ae_bil)) < 0.06 * _mean(ae_bil) + 0.003, "FSR 3.1 with auto exposure keeps the brightness")
	cam.attributes = null

	fsr3.save_png(OS.get_temp_dir().path_join("fsr3_static.png"))
	native.save_png(OS.get_temp_dir().path_join("fsr3_native.png"))
	bilinear.save_png(OS.get_temp_dir().path_join("fsr3_bilinear.png"))
	mv_fsr3.save_png(OS.get_temp_dir().path_join("fsr3_moving.png"))

	if fails.is_empty():
		print("fsr3_check ok")
	else:
		print("fsr3_check FAILED: ", ", ".join(fails))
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
