extends SceneTree
# E20: ReSTIR DI - Light3D.light_restir lights with ray traced shadows (Environment.restir_*).
#   godot --path . --rendering-driver vulkan -s restir.gd     -> "restir_check ok"
# A white floor seen from above, black sky and ambient, linear tonemap; light shadows (shadow maps) off everywhere.
#  A: one omni light beside a box; B: 150 small omni lights scattered on the right half; C: a light without the flag.
# Reference: the same scene with ReSTIR off (the rasterizer's clustered lights, no shadows).
# 1. Where nothing is in the way, ReSTIR gives the rasterizer's light (light A, the mean of the 150 lights).
# 2. Behind the box (from light A) the floor is in shadow with ReSTIR, lit in the reference.
# 3. Light C (no flag) is the same in both.
# 4. The denoiser removes most of the pixel noise.
# 5. Light A moves: the light follows within a few frames.

var fails := PackedStringArray()
var vp: SubViewport
var env: Environment
var cam: Camera3D
var light_a: OmniLight3D
var spot: SpotLight3D
var white: StandardMaterial3D
const W := 320
const H := 240

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image(frames := 40) -> Image:
	await _frames(frames)
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img

func _lin(img: Image, x: int, y: int) -> float:
	return img.get_pixel(x, y).g # HDR viewport: linear.

func _mean_at(img: Image, p: Vector3, half := 3) -> float:
	var s := cam.unproject_position(p)
	var v := 0.0
	var n := 0
	for y in range(int(s.y) - half, int(s.y) + half):
		for x in range(int(s.x) - half, int(s.x) + half):
			v += _lin(img, x, y)
			n += 1
	return v / n

# Mean over the screen rectangle of a world region of the floor (x0..x1, z0..z1).
func _mean_rect(img: Image, x0: float, x1: float, z0: float, z1: float) -> float:
	var a := cam.unproject_position(Vector3(x0, 0, z0))
	var b := cam.unproject_position(Vector3(x1, 0, z1))
	var v := 0.0
	var n := 0
	for y in range(int(minf(a.y, b.y)), int(maxf(a.y, b.y))):
		for x in range(int(minf(a.x, b.x)), int(maxf(a.x, b.x))):
			v += _lin(img, x, y)
			n += 1
	return v / maxi(n, 1)

# Mean absolute difference of horizontal neighbours relative to the mean (pixel noise) over a region.
func _noise(img: Image, x0: float, x1: float, z0: float, z1: float) -> float:
	var a := cam.unproject_position(Vector3(x0, 0, z0))
	var b := cam.unproject_position(Vector3(x1, 0, z1))
	var d := 0.0
	var m := 0.0
	var n := 0
	for y in range(int(minf(a.y, b.y)), int(maxf(a.y, b.y))):
		for x in range(int(minf(a.x, b.x)), int(maxf(a.x, b.x)) - 1):
			var v := _lin(img, x, y)
			d += absf(_lin(img, x + 1, y) - v)
			m += v
			n += 1
	return d / maxf(m, 1e-6)

func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	vp.add_child(mi)

func _omni(pos: Vector3, range_: float, energy: float, restir: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.omni_range = range_
	l.light_energy = energy
	l.shadow_enabled = false
	l.light_restir = restir
	l.light_specular = 0.0 # Diffuse only: the comparison does not depend on the material's Fresnel.
	vp.add_child(l)
	return l

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.raytracing_scene_enabled = true
	vp.use_hdr_2d = true # Linear float read-back: no clipping at 1.0, no 8-bit steps.
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0, 0, 0)
	env.ambient_light_energy = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)
	cam = Camera3D.new()
	cam.position = Vector3(0, 14, 0)
	cam.rotation = Vector3(-PI / 2, 0, 0)
	cam.fov = 70
	vp.add_child(cam)

	white = StandardMaterial3D.new()
	white.albedo_color = Color(0.8, 0.8, 0.8)
	white.roughness = 1.0
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(24, 24)
	pm.material = white
	floor_mi.mesh = pm
	vp.add_child(floor_mi)
	_box(Vector3(1, 2, 1), Vector3(-1.5, 1, 0), white)

	light_a = _omni(Vector3(-3, 1, 0), 4.5, 1.5, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 150:
		_omni(Vector3(rng.randf_range(3.0, 9.0), 0.6, rng.randf_range(-8.0, 8.0)), 2.5, 0.25, true)
	_omni(Vector3(-6, 1, -6), 3.0, 1.0, false)
	spot = SpotLight3D.new() # Pointing down at (-6, 0, 5).
	spot.position = Vector3(-6, 3, 5)
	spot.rotation = Vector3(-PI / 2, 0, 0)
	spot.spot_range = 5.0
	spot.spot_angle = 30.0
	spot.light_energy = 2.0
	spot.light_specular = 0.0
	spot.light_restir = true
	vp.add_child(spot)
	_run.call_deferred()

func _run() -> void:
	await _frames(5)
	_check("light_restir" in light_a and "restir_enabled" in env, "properties")
	var p_open := Vector3(-3.0, 0.0, 2.2)
	var p_shadow := Vector3(0.0, 0.0, 0.0) # Behind the box from light A, out of reach of the other lights.
	var p_c := Vector3(-6.0, 0.0, -5.0)

	env.restir_enabled = false
	var ref := await _image(10)
	env.restir_enabled = true
	env.restir_denoise = true
	var img := await _image(60)
	env.restir_denoise = false
	var raw := await _image(20)
	env.restir_denoise = true

	var r_open := _mean_at(ref, p_open)
	var q_open := _mean_at(img, p_open)
	var r_sh := _mean_at(ref, p_shadow)
	var q_sh := _mean_at(img, p_shadow)
	var r_c := _mean_at(ref, p_c)
	var q_c := _mean_at(img, p_c)
	var r_many := _mean_rect(ref, 4.0, 8.0, -6.0, 6.0)
	var q_many := _mean_rect(img, 4.0, 8.0, -6.0, 6.0)
	var n_raw := _noise(raw, 4.0, 8.0, -6.0, 6.0)
	var n_den := _noise(img, 4.0, 8.0, -6.0, 6.0)
	print("  light A open floor: reference %.4f, ReSTIR %.4f" % [r_open, q_open])
	print("  behind the box: reference %.4f, ReSTIR %.4f" % [r_sh, q_sh])
	print("  light C (no flag): reference %.4f, ReSTIR %.4f" % [r_c, q_c])
	print("  150 lights, mean: reference %.4f, ReSTIR %.4f" % [r_many, q_many])
	print("  pixel noise: raw %.4f, denoised %.4f" % [n_raw, n_den])
	_check(r_open > 0.05 and absf(q_open / r_open - 1.0) < 0.1, "ReSTIR = rasterizer where unoccluded (%.3f / %.3f)" % [q_open, r_open])
	_check(r_sh > 0.03 and q_sh < r_sh * 0.15, "shadow of the box (%.4f / %.4f)" % [q_sh, r_sh])
	_check(r_c > 0.05 and absf(q_c / r_c - 1.0) < 0.03, "light without the flag unchanged")
	_check(r_many > 0.02 and absf(q_many / r_many - 1.0) < 0.12, "many lights: same mean (%.4f / %.4f)" % [q_many, r_many])
	_check(n_den < n_raw * 0.5, "denoiser removes the noise (%.4f -> %.4f)" % [n_raw, n_den])

	# Spot light: cone and attenuation as the rasterizer (center and inside the cone near its edge).
	var r_spot := _mean_at(ref, Vector3(-6, 0, 5))
	var q_spot := _mean_at(img, Vector3(-6, 0, 5))
	var r_rim := _mean_at(ref, Vector3(-6, 0, 6.4))
	var q_rim := _mean_at(img, Vector3(-6, 0, 6.4))
	print("  spot light: center reference %.4f, ReSTIR %.4f; near the rim %.4f / %.4f" % [r_spot, q_spot, r_rim, q_rim])
	_check(r_spot > 0.05 and absf(q_spot / r_spot - 1.0) < 0.06, "spot light center")
	_check(r_rim > 0.01 and absf(q_rim / r_rim - 1.0) < 0.12, "spot light rim")

	# Glossy floor (dielectric, then metal): specular light with the rasterizer's Fresnel.
	light_a.light_specular = 1.0
	white.roughness = 0.35
	for metal in [0.0, 1.0]:
		white.metallic = metal
		env.restir_enabled = false
		ref = await _image(6)
		env.restir_enabled = true
		img = await _image(40)
		var r_g := _mean_rect(ref, -5.5, -0.5, -2.5, 4.0)
		var q_g := _mean_rect(img, -5.5, -0.5, -2.5, 4.0)
		var r_hl := _mean_at(ref, Vector3(-2.6, 0, 0.0), 2)
		var q_hl := _mean_at(img, Vector3(-2.6, 0, 0.0), 2)
		print("  glossy floor, metallic %.0f: mean reference %.4f, ReSTIR %.4f; under the light %.4f / %.4f" % [metal, r_g, q_g, r_hl, q_hl])
		_check(absf(q_g / r_g - 1.0) < 0.1, "glossy floor mean, metallic %.0f" % metal)
		_check(absf(q_hl / r_hl - 1.0) < 0.15, "highlight, metallic %.0f" % metal)
	white.metallic = 0.0
	white.roughness = 1.0
	light_a.light_specular = 0.0

	# The camera moves: the history follows (no smearing, the light stays where it is).
	cam.position = Vector3(1.5, 14, 1.0)
	env.restir_enabled = false
	ref = await _image(6)
	env.restir_enabled = true
	img = await _image(3)
	var r_cm := _mean_rect(ref, 4.0, 8.0, -6.0, 6.0)
	var q_cm := _mean_rect(img, 4.0, 8.0, -6.0, 6.0)
	print("  3 frames after a camera move: 150 lights reference %.4f, ReSTIR %.4f" % [r_cm, q_cm])
	_check(absf(q_cm / r_cm - 1.0) < 0.12, "camera move")
	cam.position = Vector3(0, 14, 0)

	# The light moves 2 m: the new light is there within a few frames.
	light_a.position = Vector3(-3, 1, 4)
	env.restir_enabled = false
	ref = await _image(6)
	var p_new := Vector3(-3.0, 0.0, 4.5)
	var r_new := _mean_at(ref, p_new)
	env.restir_enabled = true
	img = await _image(12)
	var q_new := _mean_at(img, p_new)
	var q_old := _mean_at(img, p_open + Vector3(0, 0, -2.2))
	print("  light moved: new place reference %.4f, ReSTIR %.4f; old place now %.4f" % [r_new, q_new, q_old])
	_check(absf(q_new / r_new - 1.0) < 0.15, "moved light followed")
	_check(q_old < r_open * 0.3, "no light left behind")

	if fails.is_empty():
		print("restir_check ok")
	else:
		print("restir_check FAILED: ", ", ".join(fails))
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
