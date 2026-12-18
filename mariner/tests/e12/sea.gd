extends SceneTree
# E12 DG4: the endless sea plane in the DDGI probe rays (Environment.ddgi_sea_enabled / level / color).
#   godot --path . --rendering-driver vulkan -s sea.gd     -> "sea_check ok"
# A white hull side (a big box standing in the sea, no ocean mesh, no ground) seen from close up, sun from behind the
# hull. Without the sea plane the probe rays below the horizon see the sky, so the shaded side gets sky light from
# below; with it they see the dark, Fresnel-weighted water: the side gets darker, and brighter again with a light sea
# color (the sunlit water in front of the hull lights it, ray traced).

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env: Environment

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _box(size: Vector3, pos: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	b.material = mat
	m.mesh = b
	m.position = pos
	vp.add_child(m)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 180)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.raytracing_scene_enabled = true
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.65, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.36, 0.48)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ddgi_enabled = true
	env.ddgi_probe_count = Vector3i(16, 8, 16)
	env.ddgi_probe_spacing = 1.0
	env.ddgi_rays_per_probe = 64
	env.ddgi_hysteresis = 0.85
	we.environment = env
	vp.add_child(we)

	# The hull: 20 m wide, from 2 m under water to 4 m above it; its side faces +Z (towards the camera).
	_box(Vector3(20.0, 6.0, 4.0), Vector3(0, 1.0, -2.0), Color(0.85, 0.85, 0.85))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, 180.0, 0.0) # From behind the hull (-Z), down towards +Z: the side is in shade.
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	vp.add_child(sun)

	cam = Camera3D.new()
	cam.position = Vector3(0.0, 1.5, 3.0)
	cam.fov = 60.0
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

# Mean linear luminance of the hull side above the water (the upper 70% of the image: the side fills the view).
func _lum(frames: int) -> float:
	await _frames(frames)
	var img := _mshot(vp)
	var s := 0.0
	var n := 0
	for y in range(0, int(img.get_height() * 0.7), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y).srgb_to_linear()
			s += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			n += 1
	return s / n

func _run() -> void:
	cam.look_at(Vector3(0.0, 1.2, 0.0))
	_check("ddgi_sea_enabled" in env and not env.ddgi_sea_enabled and env.ddgi_sea_level == 0.0, "properties and defaults")
	var no_sea := await _lum(100)
	env.ddgi_sea_enabled = true
	var sea := await _lum(100)
	env.ddgi_sea_color = Color(0.5, 0.6, 0.6)
	var light_sea := await _lum(100)
	env.ddgi_sea_color = Color(0.02, 0.08, 0.1)
	var dark_again := await _lum(100)
	env.ddgi_sea_enabled = false
	var back := await _lum(100)
	print("  hull side luminance: no sea %.4f, sea %.4f, light sea color %.4f, dark again %.4f, sea off again %.4f" % [no_sea, sea, light_sea, dark_again, back])
	_check(sea < no_sea * 0.85, "the sea plane darkens the shaded side (%.4f vs %.4f)" % [sea, no_sea])
	_check(light_sea > sea * 1.1, "a light sea color lights it more (%.4f vs %.4f)" % [light_sea, sea])
	_check(absf(dark_again - sea) < 0.05 * sea, "dark sea color again = before (%.4f vs %.4f)" % [dark_again, sea])
	_check(absf(back - no_sea) < 0.1 * no_sea, "sea off again = before (%.4f vs %.4f)" % [back, no_sea])

	print("sea_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
