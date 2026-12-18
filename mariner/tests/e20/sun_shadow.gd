extends SceneTree
# E20b: ray traced shadows of a directional light (DirectionalLight3D.light_restir with Environment.restir_enabled).
#   godot --path . --rendering-driver vulkan -s sun_shadow.gd     -> "sun_shadow_check ok"
# A white floor seen from above, a thin pole (0.2 m, 4 m tall), the sun at 45° with an angular size of 4°, black sky and
# ambient. The pole's shadow runs along +x; the occluder distance grows from 0 at the foot to 5.7 m at the tip.
# 1. Shadow maps (reference) and ray traced: the shadow at the foot is equally dark and as wide as the pole.
# 2. Ray traced and (G0a) shadow maps: contact hardening - sharp at the foot, soft (wider, lighter) near the tip, with
#    the same total darkness.
# 3. Beyond directional_shadow_max_distance the shadow maps fade out, the ray traced shadow stays.
# 4. Denoised: steady between frames, no salt-and-pepper noise in the penumbra.
# 5. E20c: a "water" plane drawn in the late opaque pass (render_mode opaque_late) gets the ray traced shadow too:
#    soft as the physics gives it, at any distance.
# 6. light_restir off -> the shadow maps again (no errors).
# 7. E20d: restir_shadow_mode = beyond shadow maps: a box left out of the raytracing scene (raytracing_mode disabled,
#    like GPU-driven foliage) keeps its shadow-map shadow and near shadows are the maps; beyond max_distance - traced.

var fails := PackedStringArray()
var vp: SubViewport
var env: Environment
var cam: Camera3D
var sun: DirectionalLight3D
var water: MeshInstance3D
var bush: MeshInstance3D
const W := 640
const H := 480

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image(frames := 30) -> Image:
	await _frames(frames)
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img

func _lin(img: Image, p: Vector2) -> float:
	return img.get_pixelv(Vector2i(p)).g

# Darkness profile across the shadow (along z) at floor x: 1 - light / lit light; returns [sum (m), sigma (m), max].
func _profile(img: Image, x: float, p_lit: float) -> Vector3:
	# the floor's own light in this section (z = +-1.3), not a single point: the floor shading varies along x (a few %)
	var lit := 0.5 * (_lin(img, cam.unproject_position(Vector3(x, 0, -1.3))) + _lin(img, cam.unproject_position(Vector3(x, 0, 1.3))))
	if lit <= 0.0:
		lit = p_lit
	var s := 0.0
	var m1 := 0.0
	var m2 := 0.0
	var mx := 0.0
	var dz := 0.01
	var z := -1.2
	while z <= 1.2:
		var d := clampf(1.0 - _lin(img, cam.unproject_position(Vector3(x, 0, z))) / lit, 0.0, 1.0)
		if d < 0.03:
			d = 0.0
		s += d * dz
		m1 += d * z * dz
		m2 += d * z * z * dz
		mx = maxf(mx, d)
		z += dz
	var mean := m1 / maxf(s, 1e-6)
	return Vector3(s, sqrt(maxf(m2 / maxf(s, 1e-6) - mean * mean, 0.0)), mx)

# As _profile, on a plane at height p_y.
func _profile_at(img: Image, x: float, p_y: float, lit: float) -> Vector3:
	var s := 0.0
	var m1 := 0.0
	var m2 := 0.0
	var mx := 0.0
	var dz := 0.01
	var z := -1.2
	while z <= 1.2:
		var d := clampf(1.0 - _lin(img, cam.unproject_position(Vector3(x, p_y, z))) / lit, 0.0, 1.0)
		if d < 0.03:
			d = 0.0
		s += d * dz
		m1 += d * z * dz
		m2 += d * z * z * dz
		mx = maxf(mx, d)
		z += dz
	var mean := m1 / maxf(s, 1e-6)
	return Vector3(s, sqrt(maxf(m2 / maxf(s, 1e-6) - mean * mean, 0.0)), mx)

func _lit(img: Image) -> float:
	return _lin(img, cam.unproject_position(Vector3(2.0, 0, 2.0)))

# Mean absolute difference between two images over the shadow region (relative to lit).
func _diff(a: Image, b: Image, lit: float) -> float:
	var d := 0.0
	var n := 0
	var x := 0.2
	while x < 4.0:
		var z := -0.8
		while z < 0.8:
			var p := cam.unproject_position(Vector3(x, 0, z))
			d += absf(_lin(a, p) - _lin(b, p))
			n += 1
			z += 0.02
		x += 0.05
	return d / maxf(n * lit, 1e-6)

# Pixel noise: mean absolute difference of horizontal neighbours in the penumbra region, relative to lit.
func _noise(img: Image, lit: float) -> float:
	var d := 0.0
	var n := 0
	var a := cam.unproject_position(Vector3(2.6, 0, -0.5))
	var b := cam.unproject_position(Vector3(3.8, 0, 0.5))
	for y in range(int(minf(a.y, b.y)), int(maxf(a.y, b.y))):
		for x in range(int(minf(a.x, b.x)), int(maxf(a.x, b.x)) - 1):
			d += absf(img.get_pixel(x + 1, y).g - img.get_pixel(x, y).g)
			n += 1
	return d / maxf(n * lit, 1e-6)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.raytracing_scene_enabled = true
	vp.use_hdr_2d = true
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
	env.restir_enabled = true
	we.environment = env
	vp.add_child(we)
	cam = Camera3D.new()
	cam.position = Vector3(2, 8, 0)
	cam.rotation = Vector3(-PI / 2, 0, 0)
	cam.fov = 60
	vp.add_child(cam)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.8, 0.8, 0.8)
	white.roughness = 1.0
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	pm.material = white
	floor_mi.mesh = pm
	vp.add_child(floor_mi)
	var pole := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.2, 4.0, 0.2)
	bm.material = white
	pole.mesh = bm
	pole.position = Vector3(0, 2, 0)
	vp.add_child(pole)
	# "Water": a raised plane over x > 2 m drawn in the late opaque pass.
	water = MeshInstance3D.new()
	var wm := PlaneMesh.new()
	wm.size = Vector2(6, 6)
	var ws := Shader.new()
	ws.code = "shader_type spatial;\nrender_mode opaque_late;\nvoid fragment() { ALBEDO = vec3(0.8); ROUGHNESS = 1.0; SPECULAR = 0.0; }"
	var wmat := ShaderMaterial.new()
	wmat.shader = ws
	wm.material = wmat
	water.mesh = wm
	water.position = Vector3(5.0, 0.3, 0)
	water.visible = false
	vp.add_child(water)
	# "Foliage": a box out of the raytracing scene (E12 raytracing_mode disabled), shadow along +x at z = -2.
	bush = MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.5, 0.5, 0.5)
	bb.material = white
	bush.mesh = bb
	bush.position = Vector3(1.0, 0.25, -2.0)
	bush.set("raytracing_mode", 2)
	vp.add_child(bush)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.light_angular_distance = 4.0
	sun.directional_shadow_max_distance = 40.0
	vp.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(1, -1, 0), Vector3.UP) # Light travels along +x, 45° down.
	_run.call_deferred()

func _run() -> void:
	_check("light_restir" in sun, "property")
	# Reference: shadow maps.
	sun.light_restir = false
	var ref := await _image(20)
	var lit := _lit(ref)
	print("  lit floor %.4f" % lit)
	_check(lit > 0.1, "floor lit by the sun")
	var ref_near := _profile(ref, 0.6, lit)
	var ref_far := _profile(ref, 3.6, lit)

	sun.light_restir = true
	var rt := await _image(40)
	var rt_near := _profile(rt, 0.6, lit)
	var rt_far := _profile(rt, 3.6, lit)
	if OS.has_environment("SUN_SHADOW_SHOTS"):
		ref.save_png("/tmp/sun_shadow_maps.png")
		rt.save_png("/tmp/sun_shadow_traced.png")
	print("  shadow at x 0.6 (sum m, sigma m, max): maps %.3f %.3f %.2f, ray traced %.3f %.3f %.2f" % [ref_near.x, ref_near.y, ref_near.z, rt_near.x, rt_near.y, rt_near.z])
	print("  shadow at x 3.6: maps %.3f %.3f %.2f, ray traced %.3f %.3f %.2f" % [ref_far.x, ref_far.y, ref_far.z, rt_far.x, rt_far.y, rt_far.z])
	_check(rt_near.z > 0.85, "foot: dark umbra (%.2f)" % rt_near.z)
	_check(absf(rt_near.x - 0.2) < 0.07, "foot: as wide as the pole (%.3f m of darkness)" % rt_near.x)
	_check(rt_near.y < 0.09, "foot: sharp (sigma %.3f m)" % rt_near.y)
	# Expected across the shadow (along z): the pole (box 0.2 m) convolved with the penumbra (box 2 t tan(2°), t the
	# distance to the occluder along the light, x √2): sigma = sqrt(0.2² + w²) / √12, darkest = min(1, 0.2 / w).
	var w_near := 2.0 * 0.6 * sqrt(2.0) * tan(deg_to_rad(2.0))
	var w_far := 2.0 * 3.6 * sqrt(2.0) * tan(deg_to_rad(2.0))
	var s_near := sqrt(0.04 + w_near * w_near) / sqrt(12.0)
	var s_far := sqrt(0.04 + w_far * w_far) / sqrt(12.0)
	print("  expected sigma: foot %.3f, tip %.3f; darkest at the tip %.2f" % [s_near, s_far, minf(1.0, 0.2 / w_far)])
	_check(absf(rt_near.y - s_near) < 0.15 * s_near, "foot: penumbra as expected (sigma %.3f vs %.3f)" % [rt_near.y, s_near])
	_check(absf(rt_far.y - s_far) < 0.15 * s_far, "tip: soft penumbra as expected (sigma %.3f vs %.3f)" % [rt_far.y, s_far])
	_check(absf(rt_far.z - minf(1.0, 0.2 / w_far)) < 0.1, "tip: lighter as expected (%.2f vs %.2f)" % [rt_far.z, minf(1.0, 0.2 / w_far)])
	_check(absf(rt_far.x - rt_near.x) < 0.3 * rt_near.x + 0.03, "same total darkness along the shadow (%.3f vs %.3f)" % [rt_far.x, rt_near.x])
	# Mariner G0a: the shadow maps (PCSS) as wide as the traced shadow at the foot - stock Godot had a dithered halo
	# (~0.35 m of darkness against the pole's 0.2 m) - and contact hardening: softer at the tip, same total darkness
	# (stock: as sharp as at the foot, the blocker search never found the pole from the outer penumbra).
	_check(ref_near.z > 0.85 and absf(ref_near.x - rt_near.x) < 0.03, "foot: shadow maps as dark and wide as traced (%.3f vs %.3f)" % [ref_near.x, rt_near.x])
	_check(ref_far.y > 1.3 * ref_near.y, "shadow maps: softer at the tip (sigma %.3f vs %.3f at the foot)" % [ref_far.y, ref_near.y])
	_check(absf(ref_far.x - ref_near.x) < 0.25 * ref_near.x, "shadow maps: same total darkness along the shadow (%.3f vs %.3f)" % [ref_far.x, ref_near.x])

	# Noise and stability.
	var rt2 := await _image(3)
	var noise := _noise(rt2, lit)
	var change := _diff(rt, rt2, lit)
	print("  penumbra noise %.4f, change between frames %.4f" % [noise, change])
	_check(noise < 0.03, "denoised penumbra (%.4f)" % noise)
	_check(change < 0.02, "steady between frames (%.4f)" % change)

	# Beyond the shadow distance: maps fade out, ray traced stays.
	sun.directional_shadow_max_distance = 3.0
	sun.light_restir = false
	var ref_short := await _image(20)
	sun.light_restir = true
	var rt_short := await _image(40)
	var a := _profile(ref_short, 0.6, lit)
	var b := _profile(rt_short, 0.6, lit)
	print("  max distance 3 m (camera 8 m up): maps %.3f m, ray traced %.3f m of darkness" % [a.x, b.x])
	_check(a.x < 0.05, "shadow maps faded out beyond max distance (%.3f)" % a.x)
	_check(b.x > 0.15, "ray traced shadow at any distance (%.3f)" % b.x)
	sun.directional_shadow_max_distance = 40.0

	# E20c: the late opaque "water" (x > 2 m, 0.3 m up), shadow distance 3 m: shadow maps nothing, ray traced as expected.
	water.visible = true
	sun.directional_shadow_max_distance = 3.0
	sun.light_restir = false
	var w_ref := await _image(20)
	sun.light_restir = true
	var w_rt := await _image(40)
	var w_lit := _lin(w_rt, cam.unproject_position(Vector3(4.5, 0.3, 2.0)))
	var wa := _profile_at(w_ref, 3.0, 0.3, w_lit)
	var wb := _profile_at(w_rt, 3.0, 0.3, w_lit)
	# On the plane at height 0.3, x = 3 m: the occluder is the pole at 3.3 m, 3 √2 m away along the light.
	var w_w := 2.0 * 3.0 * sqrt(2.0) * tan(deg_to_rad(2.0))
	var w_s := sqrt(0.04 + w_w * w_w) / sqrt(12.0)
	print("  late opaque plane at x 3: maps %.3f m, ray traced %.3f m of darkness, sigma %.3f (expected %.3f), darkest %.2f (%.2f)" % [wa.x, wb.x, wb.y, w_s, wb.z, minf(1.0, 0.2 / w_w)])
	_check(wa.x < 0.05, "late plane: shadow maps faded out beyond max distance (%.3f)" % wa.x)
	_check(absf(wb.x - 0.2) < 0.06, "late plane: ray traced shadow with the pole's darkness (%.3f m)" % wb.x)
	_check(absf(wb.y - w_s) < 0.15 * w_s, "late plane: soft penumbra as expected (sigma %.3f vs %.3f)" % [wb.y, w_s])
	water.visible = false
	sun.directional_shadow_max_distance = 40.0
	if OS.has_environment("SUN_SHOTS"):
		w_rt.save_png("/tmp/sun_water_rt.png")
		w_ref.save_png("/tmp/sun_water_maps.png")

	# The sun moves: the shadow follows.
	sun.look_at_from_position(Vector3.ZERO, Vector3(0, -1, 1), Vector3.UP) # Now along +z.
	var moved := await _image(20)
	var old_place := _profile(moved, 0.6, lit)
	var new_place := 1.0 - _lin(moved, cam.unproject_position(Vector3(0, 0, 0.8))) / lit
	print("  sun turned: old place %.3f m of darkness, new place darkness %.2f" % [old_place.x, new_place])
	_check(old_place.x < 0.03, "old shadow gone (%.3f)" % old_place.x)
	_check(new_place > 0.8, "new shadow there (%.2f)" % new_place)

	# Off again: shadow maps (no errors, same as the reference).
	sun.look_at_from_position(Vector3.ZERO, Vector3(1, -1, 0), Vector3.UP)
	sun.light_restir = false
	var off := await _image(20)
	_check(_diff(ref, off, lit) < 0.01, "off: shadow maps as before")

	# E20d: traced shadow only beyond the shadow maps.
	_check("restir_shadow_mode" in sun, "restir_shadow_mode property")
	var bush_p := cam.unproject_position(Vector3(1.5, 0, -2.0))
	var bush_maps := 1.0 - _lin(off, bush_p) / lit
	sun.light_restir = true
	var rep := await _image(40)
	var bush_rep := 1.0 - _lin(rep, bush_p) / lit
	sun.restir_shadow_mode = DirectionalLight3D.RESTIR_SHADOW_BEYOND_SHADOW_MAPS
	var bey := await _image(40)
	var bush_bey := 1.0 - _lin(bey, bush_p) / lit
	var d_maps := _diff(ref, bey, lit)
	print("  E20d: box out of the raytracing scene - darkness maps %.2f, replace %.2f, beyond maps %.2f; near shadows vs maps %.4f" % [bush_maps, bush_rep, bush_bey, d_maps])
	_check(bush_maps > 0.8, "E20d: box casts a shadow-map shadow (%.2f)" % bush_maps)
	_check(bush_rep < 0.2, "E20d: replace mode - a caster outside the raytracing scene has no shadow (%.2f)" % bush_rep)
	_check(absf(bush_bey - bush_maps) < 0.05, "E20d: beyond mode - it keeps its shadow-map shadow (%.2f)" % bush_bey)
	_check(d_maps < 0.01, "E20d: beyond mode - near shadows are the shadow maps (%.4f)" % d_maps)
	sun.directional_shadow_max_distance = 3.0
	var bey_far := await _image(40)
	var bf := _profile(bey_far, 0.6, lit)
	var bush_far := 1.0 - _lin(bey_far, bush_p) / lit
	print("  E20d: max distance 3 m - pole %.3f m of darkness (ray traced %.3f), box %.2f" % [bf.x, b.x, bush_far])
	_check(absf(bf.x - b.x) < 0.03, "E20d: beyond the maps the traced shadow (%.3f vs %.3f)" % [bf.x, b.x])
	_check(bush_far < 0.2, "E20d: beyond the maps a caster outside the raytracing scene has none (%.2f)" % bush_far)
	sun.directional_shadow_max_distance = 40.0
	sun.restir_shadow_mode = DirectionalLight3D.RESTIR_SHADOW_REPLACE
	sun.light_restir = false
	if OS.has_environment("SUN_SHOTS"):
		ref.save_png("/tmp/sun_maps.png")
		rt.save_png("/tmp/sun_rt.png")
	print("sun_shadow_check ", "ok" if fails.is_empty() else "FAILED")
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
