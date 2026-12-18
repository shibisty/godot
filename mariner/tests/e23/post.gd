extends SceneTree
# E23: post set - Gran Turismo 7 tone mapper, lens distortion, chromatic aberration, film grain, CAS.
#   godot --path . --rendering-driver vulkan -s post.gd                                         -> "post_check ok"
#   godot --path . --rendering-driver vulkan --rendering-method mobile -s post.gd -- gt7         -> GT7 only
#   godot --path . --rendering-driver opengl3 --rendering-method gl_compatibility -s post.gd -- gt7
# An orthographic camera looks at a quad filling the view; an unshaded shader draws known scene-linear values.
# 1. GT7: grey bands 0.02 .. 16 and saturated colours, compared with a CPU port of the same curve (the shader is
#    shared by Forward+, Mobile and Compatibility); the curve rises, saturates at 1.0 (SDR peak), keeps hues.
# 2. Lens distortion: barrel bends a straight line near the edge, the center stays; pincushion bends it the other way.
# 3. Chromatic aberration: a white line near the right edge splits, blue outwards and red inwards, by the expected
#    number of pixels.
# 4. Film grain: a grey field gets noise of the expected strength, the mean stays, it changes every frame, larger
#    grain is smoother between neighbouring pixels.
# 5. CAS: a soft edge gets steeper, flat areas stay as they are.

var fails := PackedStringArray()
var vp: SubViewport
var env: Environment
var attributes: CameraAttributesPractical
var mat: ShaderMaterial
const W := 400
const H := 300

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform int mode = 0;
uniform vec3 value = vec3(0.18);
const float BANDS[6] = float[](0.02, 0.18, 0.5, 1.0, 4.0, 16.0);
const vec3 COLOURS[3] = vec3[](vec3(4.0, 0.4, 0.1), vec3(0.2, 3.0, 0.3), vec3(0.6, 0.6, 8.0));
void fragment() {
	vec3 c = value;
	if (mode == 1) {
		if (UV.y < 0.5) {
			c = vec3(BANDS[min(int(UV.x * 6.0), 5)]);
		} else {
			c = COLOURS[min(int(UV.x * 3.0), 2)];
		}
	} else if (mode == 2) {
		c = vec3(0.02);
		if (abs(UV.x - 0.9) < 0.005) {
			c = vec3(1.0);
		}
	} else if (mode == 3) {
		c = mix(vec3(0.03), vec3(0.5), smoothstep(0.495, 0.505, UV.x));
	}
	ALBEDO = c;
}
"""

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image() -> Image:
	await _frames(4)
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img

func _lin(img: Image, x: int, y: int) -> Color:
	return img.get_pixel(x, y).srgb_to_linear()

func _mean(img: Image, cx: int, cy: int, half := 3) -> Color:
	var c := Color(0, 0, 0, 0)
	var n := 0
	for y in range(cy - half, cy + half):
		for x in range(cx - half, cx + half):
			c += _lin(img, x, y)
			n += 1
	return c / n

# --- CPU port of tonemap_gt7_inc.glsl ---------------------------------------------------------------------------
func _pq_inv(v: float) -> float:
	var y := maxf(v * 0.01, 0.0)
	var ym := pow(y, 0.1593017578125)
	return pow((0.8359375 + 18.8515625 * ym) / (1.0 + 18.6875 * ym), 78.84375)

func _pq(n: float) -> float:
	var np := pow(clampf(n, 0.0, 1.0), 1.0 / 78.84375)
	var l := maxf(np - 0.8359375, 0.0) / (18.8515625 - 18.6875 * np)
	return pow(l, 1.0 / 0.1593017578125) * 100.0

func _ictcp(c: Vector3) -> Vector3:
	var l := _pq_inv((c.x * 1688.0 + c.y * 2146.0 + c.z * 262.0) / 4096.0)
	var m := _pq_inv((c.x * 683.0 + c.y * 2951.0 + c.z * 462.0) / 4096.0)
	var s := _pq_inv((c.x * 99.0 + c.y * 309.0 + c.z * 3688.0) / 4096.0)
	return Vector3((l + m) * 0.5, (6610.0 * l - 13613.0 * m + 7003.0 * s) / 4096.0, (17933.0 * l - 17390.0 * m - 543.0 * s) / 4096.0)

func _ictcp_inv(i: Vector3) -> Vector3:
	var l := _pq(i.x + 0.00860904 * i.y + 0.11103 * i.z)
	var m := _pq(i.x - 0.00860904 * i.y - 0.11103 * i.z)
	var s := _pq(i.x + 0.560031 * i.y - 0.320627 * i.z)
	return Vector3(maxf(3.43661 * l - 2.50645 * m + 0.0698454 * s, 0.0), maxf(-0.79133 * l + 1.9836 * m - 0.192271 * s, 0.0), maxf(-0.0259499 * l - 0.0989137 * m + 1.12486 * s, 0.0))

func _curve(x: float, peak: float) -> float:
	var k := (0.444 - 1.0) / (0.25 - 1.0)
	if x < 0.0:
		return 0.0
	if x >= 0.444 * peak:
		return peak * 0.444 + peak * k + (-peak * k * exp(0.444 / k)) * exp(x * (-1.0 / (k * peak)))
	var t := clampf(x / 0.538, 0.0, 1.0)
	var wl := t * t * (3.0 - 2.0 * t)
	return (1.0 - wl) * 0.538 * pow(maxf(x / 0.538, 0.0), 1.28) + wl * x

func _mul(r0: Vector3, r1: Vector3, r2: Vector3, v: Vector3) -> Vector3:
	return Vector3(r0.dot(v), r1.dot(v), r2.dot(v))

func gt7(c: Vector3) -> Vector3:
	var peak := 2.5
	var rgb := _mul(Vector3(0.6274040, 0.3292820, 0.0433136), Vector3(0.0690970, 0.9195400, 0.0113612), Vector3(0.0163916, 0.0880132, 0.8955950), c * 2.5)
	var ucs := _ictcp(rgb)
	var skew := Vector3(_curve(rgb.x, peak), _curve(rgb.y, peak), _curve(rgb.z, peak))
	var sucs := _ictcp(skew)
	var t := clampf((ucs.x / _pq_inv(peak) - 0.98) / (1.16 - 0.98), 0.0, 1.0)
	var chroma := 1.0 - t * t * (3.0 - 2.0 * t)
	var scaled := _ictcp_inv(Vector3(sucs.x, ucs.y * chroma, ucs.z * chroma))
	var o := (skew * 0.4 + scaled * 0.6)
	o = Vector3(minf(o.x, peak), minf(o.y, peak), minf(o.z, peak))
	o = _mul(Vector3(1.6604910, -0.5876411, -0.0728499), Vector3(-0.1245505, 1.1328999, -0.0083494), Vector3(-0.0181508, -0.1005789, 1.1187297), o) / 2.5
	return Vector3(clampf(o.x, 0.0, 1.0), clampf(o.y, 0.0, 1.0), clampf(o.z, 0.0, 1.0))

# ------------------------------------------------------------------------------------------------------------------

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	attributes = CameraAttributesPractical.new()
	we.camera_attributes = attributes
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.0
	cam.position = Vector3(0, 0, 5)
	vp.add_child(cam)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(3.0 * W / H, 3.0)
	mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	mat.shader = sh
	qm.material = mat
	quad.mesh = qm
	vp.add_child(quad)
	_run.call_deferred()

# Compatibility (stock behaviour, the same for ACES and AgX): with a tone mapper other than Linear the unshaded ALBEDO
# is taken as sRGB and linearized before tone mapping.
func _in(c: Vector3, renderer: String) -> Vector3:
	if renderer != "gl_compatibility":
		return c
	var l := Color(c.x, c.y, c.z).srgb_to_linear()
	return Vector3(l.r, l.g, l.b)

func _gt7_test(renderer: String) -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_GT7
	mat.set_shader_parameter("mode", 1)
	var img := await _image()
	var bands := [0.02, 0.18, 0.5, 1.0, 4.0, 16.0]
	# Mobile keeps scene values up to 2.0 (10-bit buffer).
	var cap := 2.0 if renderer == "mobile" else 1e9
	var prev := -1.0
	var line := "  GT7 grey:"
	for i in 6:
		var got := _mean(img, int((i + 0.5) / 6.0 * W), int(0.25 * H))
		var want := gt7(_in(Vector3.ONE * minf(bands[i], cap), renderer))
		line += " %.2f->%.3f (cpu %.3f)" % [bands[i], got.g, want.y]
		_check(absf(got.g - want.y) < 0.012 + 0.02 * want.y, "%s GT7 grey %.2f: %.3f, CPU %.3f" % [renderer, bands[i], got.g, want.y])
		_check(got.g >= prev - 0.002, "%s GT7 rises at %.2f" % [renderer, bands[i]])
		prev = got.g
	print(line)
	_check(prev > 0.97 and prev <= 1.0, "%s GT7 saturates at the SDR peak (%.3f)" % [renderer, prev])
	var colours := [Vector3(4.0, 0.4, 0.1), Vector3(0.2, 3.0, 0.3), Vector3(0.6, 0.6, 8.0)]
	line = "  GT7 colour:"
	for i in 3:
		var got := _mean(img, int((i + 0.5) / 3.0 * W), int(0.75 * H))
		var c: Vector3 = colours[i]
		var want := gt7(_in(Vector3(minf(c.x, cap), minf(c.y, cap), minf(c.z, cap)), renderer))
		line += " (%.2f %.2f %.2f / cpu %.2f %.2f %.2f)" % [got.r, got.g, got.b, want.x, want.y, want.z]
		_check(Vector3(got.r, got.g, got.b).distance_to(want) < 0.03 + 0.03 * want.length(), "%s GT7 colour %d" % [renderer, i])
	print(line)
	# Hue kept: the dominant channel stays dominant.
	var red := _mean(img, int(W / 6.0), int(0.75 * H))
	var blue := _mean(img, int(5.0 * W / 6.0), int(0.75 * H))
	if renderer != "gl_compatibility": # There the linearized inputs (4 -> 28) are bright enough to fade to white.
		_check(red.r > red.g and red.r > red.b and blue.b > blue.r and blue.b > blue.g, "%s GT7 keeps hues" % renderer)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR

# x of the brightest column of row y (centroid of a channel above the floor).
func _centroid(img: Image, y: int, ch: int, x0: int, x1: int) -> float:
	var s := 0.0
	var sw := 0.0
	for x in range(x0, x1):
		var v: float = _lin(img, x, y)[ch]
		v = maxf(v - 0.05, 0.0)
		s += x * v
		sw += v
	return s / maxf(sw, 1e-6)

func _grain_stats(img: Image) -> Vector3: # mean, std, lag-1 correlation of the sRGB green channel.
	var vals := PackedFloat32Array()
	for y in range(50, 250):
		for x in range(100, 300):
			vals.append(img.get_pixel(x, y).g)
	var mean := 0.0
	for v in vals:
		mean += v
	mean /= vals.size()
	var var_ := 0.0
	for v in vals:
		var_ += (v - mean) * (v - mean)
	var_ /= vals.size()
	var cov := 0.0
	var n := 0
	for i in range(vals.size() - 1):
		if (i + 1) % 200 != 0:
			cov += (vals[i] - mean) * (vals[i + 1] - mean)
			n += 1
	cov /= n
	return Vector3(mean, sqrt(var_), cov / maxf(var_, 1e-12))

func _run() -> void:
	await _frames(10)
	var args := OS.get_cmdline_user_args()
	var renderer: String = ProjectSettings.get_setting("rendering/renderer/rendering_method")
	if RenderingServer.get_current_rendering_method() != "":
		renderer = RenderingServer.get_current_rendering_method()
	print("  renderer: ", renderer)
	await _gt7_test(renderer)
	if "gt7" in args:
		_finish("post_gt7_check")
		return

	# 2. Lens distortion: the line at x = 0.9 W, at the middle row and near the top.
	mat.set_shader_parameter("mode", 2)
	var img := await _image()
	var mid0 := _centroid(img, H / 2, 1, 300, W)
	var top0 := _centroid(img, 20, 1, 300, W)
	_check(absf(mid0 - top0) < 0.6, "straight line without distortion (%.1f / %.1f)" % [mid0, top0])
	attributes.image_lens_distortion = 0.4
	img = await _image()
	var mid_b := _centroid(img, H / 2, 1, 250, W)
	var top_b := _centroid(img, 20, 1, 250, W)
	attributes.image_lens_distortion = -0.2
	img = await _image()
	var mid_p := _centroid(img, H / 2, 1, 250, W)
	var top_p := _centroid(img, 20, 1, 250, W)
	print("  line x mid/top: none %.1f/%.1f, barrel %.1f/%.1f, pincushion %.1f/%.1f" % [mid0, top0, mid_b, top_b, mid_p, top_p])
	# Barrel: the edge is squeezed towards the center more at the corners (the line bows outwards in the middle).
	_check(mid_b - top_b > 2.0, "barrel bends the line (%.1f)" % (mid_b - top_b))
	_check(top_p - mid_p > 2.0, "pincushion bends it the other way (%.1f)" % (top_p - mid_p))
	attributes.image_lens_distortion = 0.0

	# 3. Chromatic aberration: offset = (0.9 - 0.5) * amount * 0.02 * W pixels per side.
	attributes.image_chromatic_aberration = 1.0
	img = await _image()
	var r := _centroid(img, H / 2, 0, 300, W)
	var b := _centroid(img, H / 2, 2, 300, W)
	var g := _centroid(img, H / 2, 1, 300, W)
	var expect := 2.0 * 0.4 * 0.02 * W
	print("  chromatic aberration: red %.1f green %.1f blue %.1f (blue - red %.1f, expected %.1f)" % [r, g, b, b - r, expect])
	_check(absf((b - r) - expect) < 1.5, "fringes of the expected width")
	_check(absf(g - mid0) < 0.6, "green stays")
	attributes.image_chromatic_aberration = 0.0

	# 4. Film grain on mid grey.
	mat.set_shader_parameter("mode", 0)
	mat.set_shader_parameter("value", Vector3.ONE * 0.18)
	img = await _image()
	var s0 := _grain_stats(img)
	attributes.image_film_grain = 0.5
	attributes.image_film_grain_size = 1.0
	img = await _image()
	var s1 := _grain_stats(img)
	await _frames(1)
	var img2 := _mshot(vp)
	img2.convert(Image.FORMAT_RGBAF)
	var changed := 0
	for i in 200:
		if absf(img.get_pixel(100 + i, 150).g - img2.get_pixel(100 + i, 150).g) > 0.5 / 255.0:
			changed += 1
	attributes.image_film_grain_size = 3.0
	img = await _image()
	var s3 := _grain_stats(img)
	print("  grain: off mean %.4f std %.4f; 0.5 mean %.4f std %.4f corr %.2f; size 3 std %.4f corr %.2f; changed %d/200" % [s0.x, s0.y, s1.x, s1.y, s1.z, s3.y, s3.z, changed])
	_check(s0.y < 0.5 / 255.0, "no grain by default")
	_check(s1.y > 2.0 / 255.0 and s1.y < 12.0 / 255.0, "grain strength (%.1f / 255)" % (s1.y * 255.0))
	_check(absf(s1.x - s0.x) < 1.5 / 255.0, "grain keeps the mean")
	_check(changed > 100, "grain moves every frame")
	_check(s3.z > s1.z + 0.2, "larger grain is smoother")
	attributes.image_film_grain = 0.0

	# 5. CAS on a soft edge.
	mat.set_shader_parameter("mode", 3)
	img = await _image()
	var slope0 := 0.0
	for x in range(150, 250):
		slope0 = maxf(slope0, img.get_pixel(x + 1, H / 2).g - img.get_pixel(x, H / 2).g)
	var flat0 := img.get_pixel(50, H / 2).g
	attributes.image_sharpening = 1.0
	img = await _image()
	var slope1 := 0.0
	for x in range(150, 250):
		slope1 = maxf(slope1, img.get_pixel(x + 1, H / 2).g - img.get_pixel(x, H / 2).g)
	var flat1 := img.get_pixel(50, H / 2).g
	print("  CAS: steepest step %.4f -> %.4f, flat %.4f -> %.4f" % [slope0, slope1, flat0, flat1])
	_check(slope1 > slope0 * 1.1, "CAS steepens the edge")
	_check(absf(flat1 - flat0) < 0.5 / 255.0, "CAS keeps flat areas")
	attributes.image_sharpening = 0.0
	_finish("post_check")

func _finish(tag: String) -> void:
	if fails.is_empty():
		print(tag, " ok")
	else:
		print(tag, " FAILED: ", ", ".join(fails))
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
