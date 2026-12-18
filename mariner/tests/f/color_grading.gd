extends SceneTree
# F3: color grading (Environment.color_grading_*), Forward+.
#   godot --path . --rendering-driver vulkan -s color_grading.gd     -> "color_grading_check ok"
# Unshaded patches of known linear colors fill the view (linear tone mapper, so the output is the graded input):
# a dark grey, a mid grey, a light grey and an over-bright saturated orange.
# 1. Enabled with defaults: no change.
# 2. White balance: 3200 K turns grey blue, 10000 K warm, a positive tint magenta; grey keeps its luminance.
# 3. Shadows / midtones / highlights: a shadow tint reaches the dark patch, hardly the light one; a highlight tint
#    the reverse.
# 4. ASC CDL: offset brightens, power darkens mid grey, saturation 0 makes the orange grey.
# 6. F3b night vision: below color_grading_night_vision_start (scene luminance) colors fade toward a blue-tinted
#    scotopic luminance; the light patch above it keeps its color, a grey keeps its luminance.
# 7. F3c: the channel mixer swaps red and blue (the orange turns blue); contrast 1.5 keeps mid grey, darkens the dark
#    patch, brightens the light one; vibrance 2 scales the chroma by 2 - saturation: the tinted grey (white balance 4500 K)
#    more than the vivid orange (saturation 2 doubles both); curves: shadow gamma 1.5 darkens the dark patch only,
#    highlight scale 0.5 darkens the light patch only (mid grey, the pivot, stays), a red-only gamma tints dark grey cyan.
# 5. Gamut mapping: the over-bright orange keeps its hue in an 8-bit output (scaled down, not clipped to yellow).

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env := Environment.new()
const PATCHES := [Color(0.03, 0.03, 0.03), Color(0.18, 0.18, 0.18), Color(0.8, 0.8, 0.8), Color(3.0, 0.9, 0.12)]

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _shot() -> Array:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	var out := []
	for i in PATCHES.size():
		var s := Color(0, 0, 0, 0)
		var x0 := 40 * i + 12
		for y in range(12, 28):
			for x in range(x0, x0 + 16):
				s += img.get_pixel(x, y)
		var mean := s / 256.0
		out.append(mean if vp.use_hdr_2d else mean.srgb_to_linear())
	return out

func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(160, 40)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.use_hdr_2d = true # Linear float output: no sRGB encoding, no 8-bit rounding.
	root.add_child(vp)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.0 # Vertical: 1 m over 40 px; 4 m wide.
	cam.position = Vector3(0, 0, 2)
	vp.add_child(cam)
	for i in PATCHES.size():
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var c: Color = PATCHES[i]
		# Unshaded albedo is in sRGB; over 1.0 goes through the emission-free path, so encode each channel.
		m.albedo_color = Color(c.r, c.g, c.b).linear_to_srgb() if c.r <= 1.0 else Color(1, 1, 1)
		if c.r > 1.0:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			m.albedo_color = Color(0, 0, 0)
			m.emission_enabled = true
			m.emission = Color(1, c.g / c.r, c.b / c.r).linear_to_srgb()
			m.emission_energy_multiplier = c.r
		q.material = m
		mi.mesh = q
		mi.position = Vector3(-1.5 + i, 0, 0)
		vp.add_child(mi)
	_run.call_deferred()

func _p(name: String, v: Array) -> void:
	var s := PackedStringArray()
	for c in v:
		s.append("(%.3f %.3f %.3f)" % [c.r, c.g, c.b])
	print("  %s: %s" % [name, " ".join(s)])

func _run() -> void:
	_check("color_grading_enabled" in env and not env.color_grading_enabled, "properties and defaults")
	var base := await _shot()
	_p("off", base)
	_check(abs(base[1].r - 0.18) < 0.01, "test setup: mid grey reads 0.18 (%.3f)" % base[1].r)

	env.color_grading_enabled = true
	env.color_grading_gamut_mapping = false
	var same := await _shot()
	_p("on, defaults, no gamut mapping", same)
	for i in 4:
		_check(abs(same[i].r - base[i].r) + abs(same[i].g - base[i].g) + abs(same[i].b - base[i].b) < 0.01 * max(1.0, _lum(base[i])), "defaults change nothing (patch %d)" % i)

	env.color_grading_temperature = 3200.0
	var cold := await _shot()
	env.color_grading_temperature = 10000.0
	var warm := await _shot()
	env.color_grading_temperature = 6500.0
	env.color_grading_tint = 0.6
	var magenta := await _shot()
	env.color_grading_tint = 0.0
	_p("3200 K", cold)
	_p("10000 K", warm)
	_p("tint +0.6", magenta)
	_check(cold[1].b > cold[1].r * 1.3, "3200 K turns grey blue")
	_check(warm[1].r > warm[1].b * 1.1, "10000 K turns grey warm")
	_check(magenta[1].g < magenta[1].r and magenta[1].g < magenta[1].b, "positive tint turns grey magenta")
	_check(abs(_lum(cold[1]) - 0.18) < 0.02, "white balance keeps the luminance (%.3f)" % _lum(cold[1]))

	env.color_grading_shadows = Color(0.6, 0.8, 1.4)
	var sh := await _shot()
	env.color_grading_shadows = Color(1, 1, 1)
	env.color_grading_highlights = Color(1.4, 1.0, 0.6)
	var hi := await _shot()
	env.color_grading_highlights = Color(1, 1, 1)
	_p("shadows tinted blue", sh)
	_p("highlights tinted warm", hi)
	_check(sh[0].b / sh[0].r > 1.5 and sh[2].b / sh[2].r < 1.1, "shadow tint on the dark patch, not on the light one")
	_check(hi[2].r / hi[2].b > 1.5 and hi[0].r / hi[0].b < 1.1, "highlight tint on the light patch, not on the dark one")

	env.color_grading_offset = Vector3(0.05, 0.05, 0.05)
	var off := await _shot()
	env.color_grading_offset = Vector3()
	env.color_grading_power = Vector3(1.2, 1.2, 1.2)
	var pw := await _shot()
	env.color_grading_power = Vector3(1, 1, 1)
	env.color_grading_saturation = 0.0
	var gray := await _shot()
	env.color_grading_saturation = 1.0
	_p("offset +0.05", off)
	_p("power 1.2", pw)
	_p("saturation 0", gray)
	_check(off[1].r > 0.18 * 1.5, "CDL offset (in ACEScct) brightens mid grey (%.3f)" % off[1].r)
	_check(pw[1].r < 0.18 * 0.8, "CDL power darkens mid grey (%.3f)" % pw[1].r)
	_check(abs(gray[3].r - gray[3].b) < 0.02 * gray[3].r, "saturation 0 makes the orange grey")

	# F3b night vision (start 0.5, end 0.01: the dark patch mostly scotopic, the light one untouched).
	_check("color_grading_night_vision" in env, "F3b properties")
	env.color_grading_night_vision_start = 0.5
	env.color_grading_night_vision_end = 0.01
	var nv_off := await _shot()
	env.color_grading_night_vision = 1.0
	var nv := await _shot()
	env.color_grading_night_vision = 0.0
	env.color_grading_night_vision_start = 0.05
	env.color_grading_night_vision_end = 0.0005
	_p("night vision 0", nv_off)
	_p("night vision 1", nv)
	_check(absf(nv_off[0].b - base[0].b) < 0.002, "night vision 0 changes nothing")
	_check(nv[0].b > nv[0].r * 1.3, "night vision: the dark patch turns blue (%.4f / %.4f)" % [nv[0].b, nv[0].r])
	_check(nv[1].b > nv[1].r * 1.03 and nv[1].b / nv[1].r < nv[0].b / nv[0].r, "night vision: mid grey less than the dark patch")
	_check(absf(nv[2].b - base[2].b) + absf(nv[2].r - base[2].r) < 0.01, "night vision: the light patch untouched")
	_check(absf(_lum(nv[0]) - _lum(base[0])) < 0.15 * _lum(base[0]), "night vision keeps the luminance of grey (%.4f vs %.4f)" % [_lum(nv[0]), _lum(base[0])])
	var orange_sat_nv: float = (nv[3].r - nv[3].b) / max(nv[3].r, 1e-4)
	print("  orange saturation with night vision %.3f" % orange_sat_nv)

	# F3c: channel mixer, contrast, vibrance, curves.
	_check("color_grading_contrast" in env and env.color_grading_contrast == 1.0 and env.color_grading_mixer_red == Vector3(1, 0, 0)
		and env.color_grading_curves_mid_point.is_equal_approx(Vector3(0.18, 0.18, 0.18)), "F3c properties and defaults")
	var dflt := await _shot()
	for i in 4:
		_check(absf(dflt[i].r - base[i].r) + absf(dflt[i].g - base[i].g) + absf(dflt[i].b - base[i].b) < 0.004 * (1.0 + base[i].r), "F3c defaults change nothing (%d)" % i)
	env.color_grading_mixer_red = Vector3(0, 0, 1)
	env.color_grading_mixer_blue = Vector3(1, 0, 0)
	var swapped := await _shot()
	env.color_grading_mixer_red = Vector3(1, 0, 0)
	env.color_grading_mixer_blue = Vector3(0, 0, 1)
	_p("mixer red <-> blue", swapped)
	_check(swapped[3].b > swapped[3].r * 5.0 and absf(swapped[3].g - base[3].g) < 0.02, "mixer: red and blue swapped (the orange turns blue)")

	env.color_grading_contrast = 1.5
	var con := await _shot()
	env.color_grading_contrast = 1.0
	_p("contrast 1.5", con)
	_check(absf(con[1].r - base[1].r) < 0.006, "contrast keeps mid grey (%.4f vs %.4f)" % [con[1].r, base[1].r])
	_check(con[0].r < base[0].r * 0.8 and con[2].r > base[2].r * 1.2, "contrast: dark darker, light brighter")

	env.color_grading_temperature = 4500.0
	var tinted := await _shot()
	env.color_grading_vibrance = 2.0
	var vib := await _shot()
	env.color_grading_vibrance = 1.0
	env.color_grading_saturation = 2.0
	var sat2 := await _shot()
	env.color_grading_saturation = 1.0
	env.color_grading_temperature = 6500.0
	var chroma := func(c: Color) -> float:
		return maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
	var kv_grey: float = chroma.call(vib[1]) / maxf(chroma.call(tinted[1]), 1e-5)
	var kv_orange: float = chroma.call(vib[3]) / maxf(chroma.call(tinted[3]), 1e-5)
	var ks_grey: float = chroma.call(sat2[1]) / maxf(chroma.call(tinted[1]), 1e-5)
	var ks_orange: float = chroma.call(sat2[3]) / maxf(chroma.call(tinted[3]), 1e-5)
	print("  chroma x: vibrance 2 — tinted grey %.2f, orange %.2f; saturation 2 — %.2f, %.2f" % [kv_grey, kv_orange, ks_grey, ks_orange])
	# vibrance v scales the chroma by 1 + (v - 1)(1 - saturation): tinted grey more, the vivid orange little
	var sat_of := func(c: Color) -> float:
		var top := maxf(c.r, maxf(c.g, c.b))
		return (top - minf(c.r, minf(c.g, c.b))) / maxf(top, 1e-5)
	var want_grey: float = 2.0 - sat_of.call(tinted[1])
	var want_orange: float = 2.0 - sat_of.call(tinted[3])
	print("  vibrance expected: grey %.2f, orange %.2f" % [want_grey, want_orange])
	_check(absf(kv_grey - want_grey) < 0.05 and absf(kv_orange - want_orange) < 0.05 and kv_grey > kv_orange + 0.25,
		"vibrance boosts the slight tint more than the vivid orange (%.2f / %.2f)" % [kv_grey, kv_orange])
	_check(ks_grey > 1.7 and ks_orange > 1.3, "test: saturation 2 boosts both")

	env.color_grading_curves_shadow_gamma = Vector3(1.5, 1.5, 1.5)
	var cv_sh := await _shot()
	env.color_grading_curves_shadow_gamma = Vector3(1, 1, 1)
	env.color_grading_curves_highlight_scale = Vector3(0.5, 0.5, 0.5)
	var cv_hl := await _shot()
	env.color_grading_curves_highlight_scale = Vector3(1, 1, 1)
	env.color_grading_curves_shadow_gamma = Vector3(1.5, 1, 1)
	var red_gamma := await _shot()
	env.color_grading_curves_shadow_gamma = Vector3(1, 1, 1)
	_p("curves shadow gamma 1.5", cv_sh)
	_p("curves highlight scale 0.5", cv_hl)
	# expected: dark 0.03 -> 0.18 (0.03 / 0.18)^1.5 = 0.0122; light 0.8 -> 0.18 + 0.62 * 0.5 = 0.49
	_check(absf(cv_sh[0].r - 0.18 * pow(base[0].r / 0.18, 1.5)) < 0.003 and absf(cv_sh[1].r - base[1].r) < 0.004 and absf(cv_sh[2].r - base[2].r) < 0.006,
		"shadow gamma: only the dark patch, as m (x/m)^g (%.4f)" % cv_sh[0].r)
	_check(absf(cv_hl[2].r - (0.18 + (base[2].r - 0.18) * 0.5)) < 0.01 and absf(cv_hl[1].r - base[1].r) < 0.004 and absf(cv_hl[0].r - base[0].r) < 0.003,
		"highlight scale: only the light patch, as m + (x - m) s (%.4f)" % cv_hl[2].r)
	_check(red_gamma[0].r < red_gamma[0].g * 0.8 and absf(red_gamma[0].g - base[0].g) < 0.003, "a red-only curve tints dark grey cyan")


	vp.use_hdr_2d = false
	env.color_grading_gamut_mapping = false
	var clipped := await _shot()
	env.color_grading_gamut_mapping = true
	var mapped := await _shot()
	_p("SDR, no gamut mapping", clipped)
	_p("SDR, gamut mapping", mapped)
	var o: Color = mapped[3]
	var c: Color = clipped[3]
	# Clipped: (1.0, 0.9, 0.12), nearly yellow; mapped: (1.0, 0.3, 0.04), the hue of the input.
	var hue_in := (0.9 - 0.12) / (3.0 - 0.12) # (g - b) / (r - b) of the input.
	var hue_mapped: float = (o.g - o.b) / max(o.r - o.b, 1e-4)
	var hue_clipped: float = (c.g - c.b) / max(c.r - c.b, 1e-4)
	print("  hue (g-b)/(r-b): input %.3f, clipped %.3f, mapped %.3f" % [hue_in, hue_clipped, hue_mapped])
	_check(abs(hue_mapped - hue_in) < 0.05 and abs(hue_clipped - hue_in) > 0.4, "gamut mapping keeps the hue of the over-bright orange")
	_check(o.r <= 1.001 and o.g <= 1.001 and o.b >= -0.001, "mapped color in gamut")

	print("color_grading_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
