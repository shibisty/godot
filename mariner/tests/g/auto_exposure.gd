extends SceneTree
# G2: auto exposure from a histogram of the log luminance (CameraAttributes.auto_exposure_mode = Histogram).
#   godot --path . --rendering-driver vulkan -s auto_exposure.gd     -> "auto_exposure_check ok"
# Unshaded scene, no lights: a grey wall filling the view; the output grey (linear) tells the exposure.
# 1. A small very bright patch (a lamp, 1.4 % of the frame, 300x the wall): the average mode darkens the whole frame,
#    the histogram mode (the brightest 2 % left out) keeps the wall as it was.
# 2. Without the patch both modes expose the wall alike (the same 1x1 luminance the tone mapper reads).
# 3. Separate speeds: toward a brighter scene fast (speed 8), toward a darker one slowly (speed_dark 0.5): after the
#    same wall time the brightening has converged, the darkening has not.
# 4. Center weight: bright corners around a grey center - with weight 1 the center is exposed brighter than with 0.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var attributes: CameraAttributesPractical
var wall_mat: ShaderMaterial
var lamp: MeshInstance3D
var corners: Array[MeshInstance3D] = []

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _unshaded(value: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded;\nuniform float value = 0.5;\nvoid fragment() {\n\tALBEDO = vec3(value);\n}\n"
	m.shader = sh
	m.set_shader_parameter("value", value)
	return m

func _quad(size: Vector2, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos
	vp.add_child(mi)
	return mi

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 200)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.2, 0.2)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	attributes = CameraAttributesPractical.new()
	attributes.auto_exposure_min_sensitivity = 1.0
	attributes.auto_exposure_max_sensitivity = 64000.0
	attributes.auto_exposure_speed = 8.0
	attributes.auto_exposure_speed_dark = 0.5
	attributes.auto_exposure_scale = 0.4
	we.camera_attributes = attributes
	vp.add_child(we)

	wall_mat = _unshaded(0.2)
	_quad(Vector2(40, 30), Vector3(0, 0, 0), wall_mat) # Fills the view.
	# The lamp: about 1.4 % of the frame, 300x the wall.
	lamp = _quad(Vector2(1.1, 1.1), Vector3(3.0, 1.5, 0.01), _unshaded(60.0))
	# Corners: bright, around the center.
	for c in [Vector2(-4.4, 2.6), Vector2(4.4, 2.6), Vector2(-4.4, -2.6), Vector2(4.4, -2.6)]:
		corners.append(_quad(Vector2(3.0, 2.0), Vector3(c.x, c.y, 0.01), _unshaded(4.0)))

	cam = Camera3D.new()
	cam.position = Vector3(0, 0, 8)
	cam.fov = 50.0
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _seconds(s: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000.0:
		await _frames(1)

func _grey() -> float:
	var img := _mshot(vp)
	var c := img.get_pixel(img.get_width() / 2, img.get_height() / 2).srgb_to_linear() # The viewport image is sRGB.
	return c.g

# Restart the adaptation (a new auto exposure version) and let it settle.
func _settle(histogram: bool, seconds := 2.0) -> float:
	attributes.auto_exposure_enabled = false
	attributes.auto_exposure_mode = CameraAttributes.AUTO_EXPOSURE_MODE_HISTOGRAM if histogram else CameraAttributes.AUTO_EXPOSURE_MODE_AVERAGE
	await _frames(2)
	attributes.auto_exposure_enabled = true
	await _seconds(seconds)
	return _grey()

func _run() -> void:
	_check("auto_exposure_mode" in attributes, "property")
	await _frames(10)
	for c in corners:
		c.visible = false

	# 1, 2: a lamp in the frame.
	lamp.visible = false
	var avg_plain := await _settle(false)
	var hist_plain := await _settle(true)
	lamp.visible = true
	var avg_lamp := await _settle(false)
	var hist_lamp := await _settle(true)
	print("  wall grey: average %.3f -> %.3f with the lamp, histogram %.3f -> %.3f" % [avg_plain, avg_lamp, hist_plain, hist_lamp])
	_check(absf(hist_plain - avg_plain) < 0.05 * avg_plain, "without the lamp both modes expose alike (%.3f vs %.3f)" % [hist_plain, avg_plain])
	_check(avg_lamp < avg_plain * 0.5, "the average mode darkens the frame for the lamp (%.3f -> %.3f)" % [avg_plain, avg_lamp])
	_check(absf(hist_lamp - hist_plain) < 0.1 * hist_plain, "the histogram mode leaves the lamp out (%.3f -> %.3f)" % [hist_plain, hist_lamp])
	lamp.visible = false

	# 3: speeds. Settled on the 0.2 wall; then the wall 16x brighter (exposure must drop), back to 0.2 later.
	var base := await _settle(true)
	wall_mat.set_shader_parameter("value", 3.2)
	await _seconds(0.6)
	var after_bright := _grey()
	await _seconds(2.0)
	var settled_bright := _grey()
	wall_mat.set_shader_parameter("value", 0.2)
	await _seconds(0.6)
	var after_dark := _grey()
	print("  speeds: settled %.3f; 0.6 s after 16x brighter %.3f (settled %.3f); 0.6 s after back %.3f" % [base, after_bright, settled_bright, after_dark])
	# In log space: the brightening has gone most of the way (exposure 16x lower), the darkening not.
	var progress_bright := 1.0 - absf(log(after_bright / settled_bright)) / log(16.0)
	var progress_dark := 1.0 - absf(log(after_dark / base)) / log(16.0)
	print("  progress after 0.6 s: toward brighter %.2f, toward darker %.2f" % [progress_bright, progress_dark])
	_check(progress_bright > 0.9, "fast toward a brighter scene (%.2f)" % progress_bright)
	_check(progress_dark < 0.5 and progress_dark > 0.0, "slow toward a darker scene (%.2f)" % progress_dark)

	# 4: center weight with bright corners.
	for c in corners:
		c.visible = true
	attributes.auto_exposure_center_weight = 0.0
	var flat := await _settle(true)
	attributes.auto_exposure_center_weight = 1.0
	var centered := await _settle(true)
	print("  bright corners: center grey %.3f with center weight 0, %.3f with 1" % [flat, centered])
	_check(centered > flat * 1.2, "center weight exposes for the center (%.3f > %.3f)" % [centered, flat])

	if fails.is_empty():
		print("auto_exposure_check ok")
	else:
		print("auto_exposure_check FAILED: ", fails)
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
