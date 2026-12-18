extends SceneTree
# E19: dynamic resolution (Viewport.dynamic_resolution_*).
#   godot --path . --rendering-driver vulkan -s drs.gd     -> "drs_check ok"
# A full-screen quad with a costly fragment shader (the GPU time grows with the pixel count) in a 640x360 viewport.
# 0. The shader's loop count is raised (x4 steps) until a frame takes at least MIN_MS: on a fast GPU a light frame is
#    fixed passes (upscale, post), not pixels, and a lower scale does not make it cheaper (RTX 2070: 0.22 ms at full,
#    0.33 ms at 0.4 with 300 iterations).
# 1. Full resolution: measure the GPU time T.
# 2. Target 0.4 T: the scale drops (about sqrt(0.4) = 0.63 for the 3D part) until the measured time is at or under the
#    target; the 3D image really is rendered smaller (fewer distinct pixels on an edge).
# 3. Target 3 T: back to the full scale. 4. An impossible target: stops at the minimum scale.
# 5. Off: the viewport's own scale again.

const MIN_MS := 4.0

var fails := PackedStringArray()
var vp: SubViewport
var sm: ShaderMaterial

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _gpu_ms() -> float:
	return RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())

# Average GPU time over some frames.
func _measure(n := 20) -> float:
	var s := 0.0
	await _frames(4)
	for i in n:
		await _frames(1)
		s += _gpu_ms()
	return s / n

# Waits until the scale has not changed for 1.5 s (or 20 s passed).
func _settle() -> float:
	var last := vp.get_dynamic_resolution_scale()
	var since := Time.get_ticks_msec()
	var start := since
	while Time.get_ticks_msec() - start < 20000:
		await _frames(1)
		var s := vp.get_dynamic_resolution_scale()
		if not is_equal_approx(s, last):
			last = s
			since = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - since > 1500:
			break
	return last

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(640, 360)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	sm = ShaderMaterial.new()
	var sh := Shader.new()
	# Costly per pixel; also a sharp diagonal edge to see the render size.
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform int iters = 300;
void vertex() { POSITION = vec4(VERTEX.xy, 0.5, 1.0); }
void fragment() {
	vec2 p = SCREEN_UV;
	float acc = 0.0;
	for (int i = 0; i < iters; i++) {
		acc += sin(p.x * float(i) * 0.37 + p.y * 1.3) * 0.001;
	}
	float edge = step(p.x * 0.73 + 0.11, p.y);
	ALBEDO = vec3(edge, 0.0, abs(acc) * 0.01);
}
"""
	sm.shader = sh
	qm.material = sm
	mi.mesh = qm
	mi.extra_cull_margin = 16384.0
	vp.add_child(mi)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 3)
	vp.add_child(cam)
	_run.call_deferred()

# Number of distinct x positions of the diagonal edge per row (the edge is sharp; at a lower render scale the
# bilinear upscale makes it wider): average width in pixels of the transition.
func _edge_width(img: Image) -> float:
	var total := 0.0
	var rows := 0
	for y in range(40, 320, 7):
		var mid := 0
		for x in img.get_width():
			var r := img.get_pixel(x, y).r
			if r > 0.08 and r < 0.92:
				mid += 1
		total += mid
		rows += 1
	return total / rows

func _run() -> void:
	_check(vp.dynamic_resolution_enabled == false, "default off")
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var full := await _measure()
	var iters := 300
	while full > 0.0 and full < MIN_MS and iters < 300 * 4096:
		iters *= 4
		sm.set_shader_parameter("iters", iters)
		full = await _measure()
	print("  loop %d iterations per pixel" % iters)
	var full_img := _mshot(vp)
	print("  full resolution: %.2f ms" % full)
	_check(full > 0.0, "GPU time measured")

	vp.dynamic_resolution_min_scale = 0.4
	vp.dynamic_resolution_target_ms = full * 0.4
	vp.dynamic_resolution_enabled = true
	var low := await _settle()
	var low_ms := await _measure()
	if low_ms > full * 0.4 * 1.1:
		# A laptop GPU changes its clocks between the measurements (RTX 2070 Max-Q, a -Shots run: 4.54 ms at full,
		# then 3.10 ms at 0.4): once more, from a full resolution time measured right before.
		vp.dynamic_resolution_enabled = false
		full = await _measure()
		vp.dynamic_resolution_target_ms = full * 0.4
		vp.dynamic_resolution_enabled = true
		low = await _settle()
		low_ms = await _measure()
		print("  again (the GPU clocks changed): full resolution %.2f ms" % full)
	var low_img := _mshot(vp)
	print("  target %.2f ms: scale %.2f, %.2f ms (%.0f %% of full)" % [full * 0.4, low, low_ms, low_ms / full * 100.0])
	_check(low < 0.8 and low >= 0.4, "the scale drops (%.2f)" % low)
	_check(low_ms <= full * 0.4 * 1.1, "the GPU time reaches the target (%.2f <= %.2f)" % [low_ms, full * 0.4 * 1.1])
	var ew_full := _edge_width(full_img)
	var ew_low := _edge_width(low_img)
	print("  edge width: full %.2f px, scaled %.2f px" % [ew_full, ew_low])
	_check(ew_low > ew_full + 0.3, "the 3D image is rendered smaller (wider upscaled edge)")

	vp.dynamic_resolution_target_ms = full * 3.0
	var back := await _settle()
	print("  target %.2f ms: scale %.2f" % [full * 3.0, back])
	_check(is_equal_approx(back, 1.0), "back to the full scale (%.2f)" % back)

	vp.dynamic_resolution_target_ms = 0.01
	var floor_scale := await _settle()
	print("  target 0.01 ms: scale %.2f" % floor_scale)
	_check(is_equal_approx(floor_scale, 0.4), "stops at the minimum (%.2f)" % floor_scale)

	vp.scaling_3d_scale = 0.9
	vp.dynamic_resolution_target_ms = full * 3.0
	var capped := await _settle()
	print("  scaling_3d_scale 0.9, much headroom: scale %.2f" % capped)
	_check(is_equal_approx(capped, 0.9), "capped by scaling_3d_scale (%.2f)" % capped)

	vp.dynamic_resolution_enabled = false
	await _frames(3)
	_check(is_equal_approx(vp.get_dynamic_resolution_scale(), 0.9), "off: the viewport's own scale")

	print("drs_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
