extends SceneTree
# E15a: motion blur by the motion vectors (CameraAttributes.motion_blur_*).
#   godot --path . --rendering-driver vulkan -s motion_blur.gd     -> "mb_check ok"
# A white box moves sideways 0.25 m per frame in front of a black wall. Without blur its edges are sharp; with blur
# they smear over about intensity x the motion of a frame. Nothing moving: the image is the same as without blur. A
# camera panning over still boxes: camera_motion = 0 keeps them sharp, 1 blurs them.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var box: MeshInstance3D
var attrs: CameraAttributesPractical

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _unshaded(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	return m

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 180)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	RenderingServer.viewport_set_force_motion_vectors(vp.get_viewport_rid(), true)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	attrs = CameraAttributesPractical.new()
	we.camera_attributes = attrs
	vp.add_child(we)
	var wall := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(200, 100, 0.2)
	wm.material = _unshaded(Color(0, 0, 0))
	wall.mesh = wm
	wall.position = Vector3(0, 0, -20)
	vp.add_child(wall)
	box = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.5, 3, 1)
	bm.material = _unshaded(Color(1, 1, 1))
	box.mesh = bm
	vp.add_child(box)
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

# Pixels of the middle row that are neither black nor white: the smear.
func _smear() -> int:
	var img := _mshot(vp)
	var y := img.get_height() / 2
	var n := 0
	for x in img.get_width():
		var v := img.get_pixel(x, y).r
		if v > 0.06 and v < 0.94:
			n += 1
	return n

# Moves the box (or the camera) for some frames, returns the mean smear of the last ones.
func _measure(box_step: float, cam_step: float) -> float:
	box.position = Vector3(-3, 0, -6)
	cam.position = Vector3.ZERO
	var total := 0.0
	for f in 16:
		box.position.x += box_step
		cam.position.x += cam_step
		await _frame()
		if f >= 8:
			total += _smear()
	return total / 8.0

func _run() -> void:
	attrs.motion_blur_enabled = false
	var sharp_moving := await _measure(0.25, 0.0)
	attrs.motion_blur_enabled = true
	attrs.motion_blur_intensity = 0.5
	attrs.motion_blur_max_length = 0.15
	var blurred := await _measure(0.25, 0.0)
	attrs.motion_blur_intensity = 1.0
	var blurred_long := await _measure(0.25, 0.0)
	# Nothing moves.
	attrs.motion_blur_enabled = false
	var still_off := await _measure(0.0, 0.0)
	var img_off := _mshot(vp)
	attrs.motion_blur_enabled = true
	var still_on := await _measure(0.0, 0.0)
	var img_on := _mshot(vp)
	var diff := 0
	for y in img_off.get_height():
		for x in img_off.get_width():
			if absf(img_off.get_pixel(x, y).r - img_on.get_pixel(x, y).r) > 0.02:
				diff += 1
	# The camera pans over the still box.
	attrs.motion_blur_intensity = 0.5
	attrs.motion_blur_camera_motion = 0.0
	var pan_objects_only := await _measure(0.0, 0.15)
	attrs.motion_blur_camera_motion = 1.0
	var pan_full := await _measure(0.0, 0.15)

	# 0.25 m per frame at 6 m with a 75 degree view, 180 px high: about 4.9 px per frame (2.4 px blur at 0.5, on
	# both edges of the box); the pan 0.15 m: 2.9 px per frame.
	print("  smear px (middle row): moving box without blur %.1f, blur 0.5 %.1f, blur 1.0 %.1f" % [sharp_moving, blurred, blurred_long])
	print("  still: %.1f / %.1f px, differing pixels %d; camera pan: camera_motion 0 %.1f, 1 %.1f" % [still_off, still_on, diff, pan_objects_only, pan_full])
	_check(sharp_moving <= 2.0, "sharp without blur (%.1f)" % sharp_moving)
	_check(blurred >= 3.0, "a moving box smears with blur (%.1f px)" % blurred)
	_check(blurred_long > blurred * 1.4, "longer with a larger intensity (%.1f vs %.1f)" % [blurred_long, blurred])
	_check(diff == 0, "nothing moves: same image as without blur (%d px)" % diff)
	_check(pan_objects_only <= 2.0, "camera motion 0: a panning camera does not blur still things (%.1f)" % pan_objects_only)
	_check(pan_full >= 1.5, "camera motion 1: it does (%.1f)" % pan_full)

	print("mb_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
