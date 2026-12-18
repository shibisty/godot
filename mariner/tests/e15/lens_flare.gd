extends SceneTree
# E15b: lens flare and lens dirt (CameraAttributes.lens_*).
#   godot --path . --rendering-driver vulkan -s lens_flare.gd     -> "lf_check ok"
# 1. A very bright lamp (emissive sphere, HDR) up and to the left on a black background: with the flare, ghosts light
#    the opposite side of the image (mirrored through the center); a white lens dirt texture brightens them.
# 2. The sun (a directional light) in the black sky: rays of the starburst along their axes, not between them; a wall
#    in front of the sun hides them.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var attrs: CameraAttributesPractical
var lamp: MeshInstance3D
var sun: DirectionalLight3D
var wall: MeshInstance3D

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 180)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.use_hdr_2d = true
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	attrs = CameraAttributesPractical.new()
	we.camera_attributes = attrs
	vp.add_child(we)
	lamp = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.15
	sm.height = 0.3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0, 0, 0) # Shaded (emission is ignored when unshaded), no lights: emission only.
	mat.emission_enabled = true
	mat.emission = Color(1, 0.9, 0.7)
	mat.emission_energy_multiplier = 400.0
	sm.material = mat
	lamp.mesh = sm
	lamp.position = Vector3(-2.2, 1.0, -6)
	vp.add_child(lamp)
	sun = DirectionalLight3D.new()
	sun.visible = false
	sun.light_energy = 4.0
	vp.add_child(sun)
	wall = MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(3, 3, 0.1)
	var wmat := StandardMaterial3D.new()
	wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wmat.albedo_color = Color(0, 0, 0)
	wm.material = wmat
	wall.mesh = wm
	wall.visible = false
	vp.add_child(wall)
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _lum(img: Image, px: Vector2, r: int) -> float:
	var s := 0.0
	var n := 0
	for y in range(int(px.y) - r, int(px.y) + r + 1):
		for x in range(int(px.x) - r, int(px.x) + r + 1):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				var c := img.get_pixel(x, y)
				s += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
				n += 1
	return s / max(n, 1)

# Mean luminance of the half of the image opposite the lamp (right, lower): where its ghosts go.
func _mirror_side(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(img.get_height() / 2, img.get_height()):
		for x in range(img.get_width() / 2, img.get_width()):
			var c := img.get_pixel(x, y)
			s += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			n += 1
	return s / n

func _dirt() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.fill(Color(1, 1, 1))
	return ImageTexture.create_from_image(img)

func _run() -> void:
	# 1. Ghosts of the lamp.
	attrs.lens_flare_enabled = false
	await _frames(3)
	var off := _mirror_side(_mshot(vp))
	attrs.lens_flare_enabled = true
	attrs.lens_flare_intensity = 0.05
	attrs.lens_flare_sun_streaks = 0.0
	await _frames(3)
	var on := _mirror_side(_mshot(vp))
	attrs.lens_dirt_texture = _dirt()
	attrs.lens_dirt_intensity = 3.0
	await _frames(3)
	var dirty := _mirror_side(_mshot(vp))
	attrs.lens_flare_threshold = 1e6 # Nothing bright enough.
	await _frames(3)
	var none := _mirror_side(_mshot(vp))
	print("  lamp ghosts (mirrored quarter): off %.5f, on %.5f, with dirt x3 %.5f, threshold above the lamp %.5f" % [off, on, dirty, none])
	_check(off < 0.0005, "no flare when off (%.5f)" % off)
	_check(on > off + 0.001, "ghosts on the mirrored side (%.5f)" % on)
	_check(dirty > on * 2.5, "white lens dirt x3 brightens them (%.5f vs %.5f)" % [dirty, on])
	_check(none < 0.0005, "nothing above the threshold: no ghosts (%.5f)" % none)

	# 2. The sun's starburst.
	lamp.visible = false
	attrs.lens_dirt_texture = null
	attrs.lens_flare_threshold = 4.0
	attrs.lens_flare_intensity = 0.0
	attrs.lens_flare_sun_streaks = 1.0
	attrs.lens_flare_streak_count = 6
	sun.visible = true
	# Ahead and 10 degrees up: the light shines along its -Z, so its +Z points to the sun.
	var to_sun := Vector3(0, sin(deg_to_rad(10.0)), -cos(deg_to_rad(10.0)))
	sun.transform.basis = Basis.looking_at(-to_sun, Vector3.UP)
	await _frames(3)
	var sun_px := cam.unproject_position(cam.global_position + sun.global_transform.basis.z * 1000.0)
	var img := _mshot(vp)
	# Rays at 0.35 rad + k * 60 degrees (pixels, y down); 30 px away along a ray and between rays.
	var a := 0.35
	var on_ray := sun_px + Vector2(cos(a), sin(a)) * 30.0
	var b := 0.35 + PI / 6.0
	var off_ray := sun_px + Vector2(cos(b), sin(b)) * 30.0
	var l_on := _lum(img, on_ray, 1)
	var l_off := _lum(img, off_ray, 1)
	wall.visible = true
	wall.position = cam.global_position + sun.global_transform.basis.z * 3.0
	await _frames(3)
	var img_hidden := _mshot(vp)
	var l_hidden := _lum(img_hidden, on_ray, 1)
	print("  sun at %s px: on a ray %.4f, between rays %.4f, sun behind a wall %.4f" % [sun_px, l_on, l_off, l_hidden])
	_check(l_on > 0.02 and l_on > l_off * 2.0, "starburst rays along their axes (%.4f vs %.4f)" % [l_on, l_off])
	_check(l_hidden < l_on * 0.1, "a wall in front of the sun hides them (%.4f)" % l_hidden)

	print("lf_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
