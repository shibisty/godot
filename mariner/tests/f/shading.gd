extends SceneTree
# M1-M3: multiple-scattering diffuse, micro-shadowing and multi-bounce occlusion
# (rendering/shading/overrides/multiscatter_diffuse, micro_shadowing; M3 is 4.8's
# rendering/lights_and_shadows/multi_bounce_occlusion/enabled, on in this project; all read at start-up).
#   run_shading.sh: godot -s shading.gd twice, first with the overrides off (override.cfg), then with the defaults (on)
#   -> "shading_check ok" from the second run, which compares against the first.
# Scene: three tiles under a sun 70 deg from the zenith, ambient from a uniform white color.
#   A: rough (roughness 1) gray tile, no AO texture: M1 changes its direct light.
#   B: smooth (roughness 0.15) gray tile: M1 changes it little (Burley-like there).
#   C: rough tile with an AO texture of 0.5: M2 darkens its direct light, M3 brightens its ambient.
# A second sun-less view checks M3 alone.

var vp: SubViewport
var cam: Camera3D
var env := Environment.new()
var sun := DirectionalLight3D.new()
const OUT := "user://shading_off.json"

func _image(settle := 6) -> Image:
	for i in settle:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img

func _lum_at(img: Image, p: Vector3) -> float:
	var s := cam.unproject_position(p)
	var c := Color(0, 0, 0, 0)
	for y in range(-3, 3):
		for x in range(-3, 3):
			c += img.get_pixel(int(s.x) + x, int(s.y) + y)
	c /= 36.0
	return (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b)

func _tile(pos: Vector3, rough: float, ao: float) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.7, 0.7, 0.7)
	m.roughness = rough
	if ao < 1.0:
		var img := Image.create(4, 4, false, Image.FORMAT_RGB8)
		img.fill(Color(ao, ao, ao))
		m.ao_enabled = true
		m.ao_texture = ImageTexture.create_from_image(img)
		m.ao_light_affect = 0.0
	pm.material = m
	mi.mesh = pm
	mi.position = pos
	vp.add_child(mi)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 160)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.3
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	_tile(Vector3(-1.8, 0, 0), 1.0, 1.0)
	_tile(Vector3(0, 0, 0), 0.15, 1.0)
	_tile(Vector3(1.8, 0, 0), 1.0, 0.5)
	# Sun from behind the camera, low: grazing light, where the BRDFs differ most.
	sun.rotation = Vector3(deg_to_rad(-20), 0, 0)
	sun.light_energy = 2.0
	vp.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 50
	vp.add_child(cam)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, -0.6, -1), Vector3.UP), Vector3(0, 2.4, 3.6))
	_run.call_deferred()

func _run() -> void:
	var on := bool(ProjectSettings.get_setting("rendering/shading/overrides/multiscatter_diffuse"))
	var lit := await _image()
	sun.visible = false
	var ambient := await _image()
	var r := {
		"rough": _lum_at(lit, Vector3(-1.8, 0, 0)),
		"smooth": _lum_at(lit, Vector3(0, 0, 0)),
		"ao_lit": _lum_at(lit, Vector3(1.8, 0, 0)),
		"ao_ambient": _lum_at(ambient, Vector3(1.8, 0, 0)),
		"plain_ambient": _lum_at(ambient, Vector3(-1.8, 0, 0)),
	}
	print("  overrides %s: %s" % ["on" if on else "off", r])
	if OS.has_environment("F_SHOTS"):
		lit.save_png("/tmp/m_lit_%s.png" % ("on" if on else "off"))
	if not on:
		var f := FileAccess.open(OUT, FileAccess.WRITE)
		f.store_string(JSON.stringify(r))
		print("shading_off_saved")
		quit()
		return
	var fails := PackedStringArray()
	var off: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OUT))
	# Direct light only: lit minus ambient.
	var d_rough_on: float = r["rough"] - r["plain_ambient"]
	var d_rough_off: float = off["rough"] - off["plain_ambient"]
	var d_ao_on: float = r["ao_lit"] - r["ao_ambient"]
	var d_ao_off: float = off["ao_lit"] - off["ao_ambient"]
	var m1 := d_rough_on / d_rough_off
	var m1_smooth: float = r["smooth"] / off["smooth"]
	# The AO tile's direct light against the plain rough tile's, so M1 cancels out.
	var m2: float = (d_ao_on / d_rough_on) / (d_ao_off / d_rough_off)
	var m3: float = (r["ao_ambient"] / r["plain_ambient"]) / (off["ao_ambient"] / off["plain_ambient"])
	print("  M1 rough direct x%.3f, smooth tile x%.3f; M2 direct under AO 0.5 x%.3f; M3 ambient under AO 0.5 x%.3f" % [m1, m1_smooth, m2, m3])
	if not (m1 > 1.05):
		fails.append("M1: grazing light on a rough surface brighter than Burley (x%.3f)" % m1)
	if not (abs(m1_smooth - 1.0) < abs(m1 - 1.0)):
		fails.append("M1: a smooth surface changes less than a rough one")
	if not (m2 < 0.75):
		fails.append("M2: micro-shadowing darkens grazing sun in a cavity (x%.3f)" % m2)
	if not (m3 > 1.1):
		fails.append("M3: multi-bounce brightens the occlusion of a light surface (x%.3f)" % m3)
	for f in fails:
		print("  FAIL: ", f)
	print("shading_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
