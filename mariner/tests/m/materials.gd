extends SceneTree
# M6, F5, F6: sheen, thin-film iridescence and physical refraction of BaseMaterial3D (Forward+).
#   godot --path . --rendering-driver vulkan -s materials.gd     -> "materials_check ok"
# 1. Sheen: a dark rough sphere lit from behind the camera. With sheen the silhouette brightens (the Charlie lobe peaks
#    at grazing angles) and the centre loses a little (energy taken from the base layer).
# 2. Iridescence: a grey metal sphere under white light. Without it the reflection is grey; with a 400 nm film the
#    centre and the rim get different hues; a thickness of 0 gives back the grey sphere.
# 3. Physical refraction: a glass slab in front of a black and white stripe wall. An index of 1.0 shows the wall where
#    it is; 1.5 with a 0.3 m slab tilted 35 deg shifts the stripes; a red absorption colour tints the light through it.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env := Environment.new()

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _image(settle := 4) -> Image:
	for i in settle:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img

func _at(img: Image, p: Vector3, half := 2) -> Color:
	var s := cam.unproject_position(p)
	var c := Color(0, 0, 0, 0)
	var n := 0
	for y in range(-half, half + 1):
		for x in range(-half, half + 1):
			c += img.get_pixel(clampi(int(s.x) + x, 0, vp.size.x - 1), clampi(int(s.y) + y, 0, vp.size.y - 1))
			n += 1
	return c / float(n)

func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func _setup() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(256, 256)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.use_hdr_2d = true
	root.add_child(vp)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	cam = Camera3D.new()
	cam.fov = 40
	vp.add_child(cam)
	cam.position = Vector3(0, 0, 4)

func _sphere(m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radial_segments = 96
	sm.rings = 48
	sm.material = m
	mi.mesh = sm
	vp.add_child(mi)
	return mi

func _sheen() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(0, 0, 0) # Shines along -Z: from behind the camera.
	sun.light_energy = 2.0
	vp.add_child(sun)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.02, 0.02)
	m.roughness = 1.0
	var s := _sphere(m)
	# SphereMesh: radius 0.5.
	var centre := Vector3(0, 0, 0.5)
	var rim := Vector3(0.0, 0.485, 0.12) # Near the top silhouette, still lit.
	var off := await _image()
	m.set("sheen_enabled", true)
	m.set("sheen_color", Color(0.9, 0.9, 0.9))
	m.set("sheen_roughness", 0.3)
	var on := await _image()
	var lc := [_lum(_at(off, centre)), _lum(_at(on, centre))]
	var lr := [_lum(_at(off, rim)), _lum(_at(on, rim))]
	print("  sheen: centre %.4f -> %.4f, rim %.4f -> %.4f" % [lc[0], lc[1], lr[0], lr[1]])
	_check(lr[1] > lr[0] * 1.5, "sheen brightens the silhouette")
	_check(lr[1] / max(lc[1], 1e-4) > lr[0] / max(lc[0], 1e-4) * 1.3, "sheen weighs the silhouette more than the centre")
	_check(lc[1] < lc[0] * 1.6, "sheen does not flood the centre")
	s.queue_free()
	sun.queue_free()

func _iridescence() -> void:
	var sun := DirectionalLight3D.new()
	sun.light_energy = 2.0
	vp.add_child(sun)
	env.ambient_light_energy = 0.0
	env.background_color = Color(1, 1, 1) # White surroundings for the reflection.
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.8, 0.8, 0.8)
	m.metallic = 1.0
	m.roughness = 0.35
	var s := _sphere(m)
	# Away from the sun's highlight (centre): the sky reflection only.
	var centre := Vector3(0.25, 0.25, 0.35)
	var mid := Vector3(0.0, 0.45, 0.2)
	var off := await _image(6)
	m.set("iridescence_enabled", true)
	m.set("iridescence_thickness_min", 400.0)
	m.set("iridescence_thickness_max", 400.0)
	var on := await _image(6)
	m.set("iridescence_thickness_min", 0.0)
	m.set("iridescence_thickness_max", 0.0)
	var zero := await _image(6)
	var hue := func(c: Color) -> float: return c.h
	var sat := func(c: Color) -> float: return c.s
	var oc: Color = _at(off, centre)
	var nc: Color = _at(on, centre)
	var nm: Color = _at(on, mid)
	var zc: Color = _at(zero, centre)
	print("  iridescence: off %s, on centre %s mid %s, thickness 0 %s" % [oc, nc, nm, zc])
	_check(sat.call(oc) < 0.05, "metal without film is grey")
	_check(sat.call(nc) > 0.1, "a 400 nm film colours the reflection")
	var dh: float = absf(hue.call(nc) - hue.call(nm))
	dh = minf(dh, 1.0 - dh)
	_check(dh > 0.05 or absf(sat.call(nc) - sat.call(nm)) > 0.1, "the colour changes with the angle (hue %.3f vs %.3f)" % [hue.call(nc), hue.call(nm)])
	_check(sat.call(zc) < 0.05 and absf(_lum(zc) - _lum(oc)) < 0.1 * _lum(oc), "a film of 0 nm gives back the plain metal")
	s.queue_free()
	sun.queue_free()
	env.background_color = Color(0, 0, 0)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED

func _refraction() -> void:
	env.ambient_light_energy = 0.0
	# Stripe wall: unshaded, 8 stripes per metre, at z = -2.
	var wall := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(8, 8)
	var wm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { ALBEDO = vec3(step(0.5, fract(UV.x * 64.0))); }\n"
	wm.shader = sh
	q.material = wm
	wall.mesh = q
	wall.position = Vector3(0, 0, -2)
	vp.add_child(wall)
	var slab := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.6, 1.6, 0.3)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, 0.0) # Fully transmitting.
	m.roughness = 0.0
	m.refraction_enabled = true
	m.set("refraction_physical", true)
	m.set("refraction_thickness", 0.3)
	m.set("refraction_ior", 1.0)
	bm.material = m
	slab.mesh = bm
	slab.rotation = Vector3(0, deg_to_rad(35), 0)
	vp.add_child(slab)
	var bare := await _image()
	slab.visible = false
	var wall_only := await _image()
	slab.visible = true
	m.set("refraction_ior", 1.5)
	var glass := await _image()
	m.set("refraction_absorption_color", Color(1.0, 0.3, 0.3))
	m.set("refraction_absorption_distance", 0.3)
	var red := await _image()
	# Compare a row through the slab centre.
	var y := vp.size.y / 2
	var diff_1 := 0.0
	var diff_15 := 0.0
	var n := 0
	for x in range(96, 160):
		var w := wall_only.get_pixel(x, y).r
		diff_1 += absf(bare.get_pixel(x, y).r - w)
		diff_15 += absf(glass.get_pixel(x, y).r - w)
		n += 1
	diff_1 /= n
	diff_15 /= n
	var cg: Color = _at(glass, Vector3(0, 0, 0.2), 6)
	var cr: Color = _at(red, Vector3(0, 0, 0.2), 6)
	print("  refraction: |slab - wall| IOR 1.0 %.3f, IOR 1.5 %.3f; colour clear %s, red %s" % [diff_1, diff_15, cg, cr])
	_check(diff_1 < 0.12, "IOR 1.0 shows the wall where it is")
	_check(diff_15 > diff_1 + 0.15, "IOR 1.5 shifts the stripes")
	_check(cr.g < cg.g * 0.6 and cr.r > cg.r * 0.8, "red absorption tints the light through the slab")
	wall.queue_free()
	slab.queue_free()

func _initialize() -> void:
	_setup()
	_run.call_deferred()

func _run() -> void:
	await _sheen()
	await _iridescence()
	await _refraction()
	print("materials_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
