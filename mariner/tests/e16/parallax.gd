extends SceneTree
# E16: parallax mapping with self-shadowing and depth offset (BaseMaterial3D.heightmap_self_shadow / _depth_offset), on
# the fragment built-ins MAIN_LIGHT_DIRECTION / MAIN_LIGHT_SHADOW.
#   godot --path . --rendering-driver vulkan -s parallax.gd     -> "px_check ok"
# 1. A brick wall pattern (bricks up, deep mortar grooves) on a floor, a low sun: with self-shadowing the grooves on the
#    side away from the sun are shadowed (darker floor); strength 0: as without.
# 2. A red post standing through the floor (relief flipped: mostly deep): without depth offset the floor hides the post
#    at the mesh surface; with it the floor's depth is that of the relief, so the post shows down into it (more red).
# 3. A custom shader writing MAIN_LIGHT_SHADOW = 0: lit as if the sun were hidden (only ambient light).

var fails := PackedStringArray()
var vp: SubViewport
var floor_mi: MeshInstance3D
var post: MeshInstance3D
var sun: DirectionalLight3D
var mat := StandardMaterial3D.new()

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _bricks() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_L8)
	for y in 256:
		for x in 256:
			var row := y / 32
			var xx := (x + (row % 2) * 32) % 64
			var yy := y % 32
			var mortar := xx < 6 or yy < 6
			img.set_pixel(x, y, Color(0, 0, 0) if mortar else Color(1, 1, 1))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 180)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.4, 0.5, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.15, 0.15, 0.15)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)
	sun = DirectionalLight3D.new()
	# Low sun from the left (+X side towards the light): grooves cast shadows towards +X... away from it.
	var to_sun := Vector3(-1.0, 0.25, 0.0).normalized()
	sun.transform.basis = Basis.looking_at(-to_sun, Vector3.UP)
	sun.light_energy = 2.0
	vp.add_child(sun)
	mat.albedo_color = Color(0.8, 0.8, 0.8)
	mat.heightmap_enabled = true
	mat.heightmap_texture = _bricks()
	mat.heightmap_scale = 8.0
	mat.heightmap_deep_parallax = true
	mat.heightmap_min_layers = 16
	mat.heightmap_max_layers = 48
	mat.uv1_scale = Vector3(2, 2, 2)
	floor_mi = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4, 4)
	pm.material = mat
	floor_mi.mesh = pm
	vp.add_child(floor_mi)
	post = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 1.2, 0.12)
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.albedo_color = Color(1, 0, 0)
	bm.material = pmat
	post.mesh = bm
	post.position = Vector3(0.125, 0.0, 0.0625) # Half of it below the floor's surface; in the middle of a brick.
	post.visible = false
	vp.add_child(post)
	var cam := Camera3D.new()
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, -1.6, -2.2)), Vector3(0, 1.6, 2.2))
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _mean_lum() -> float:
	var img := _mshot(vp)
	var s := 0.0
	var n := 0
	for y in range(img.get_height() / 3, img.get_height()):
		for x in range(img.get_width() / 6, img.get_width() * 5 / 6):
			var c := img.get_pixel(x, y)
			s += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			n += 1
	return s / n

func _red() -> int:
	var img := _mshot(vp)
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.r > 0.8 and c.g < 0.2 and c.b < 0.2:
				n += 1
	return n

func _run() -> void:
	# 1. Self-shadowing.
	await _frames(4)
	var plain := _mean_lum()
	mat.heightmap_self_shadow = true
	await _frames(4)
	var shadowed := _mean_lum()
	mat.heightmap_self_shadow_strength = 0.0
	await _frames(3)
	var strength0 := _mean_lum()
	mat.heightmap_self_shadow_strength = 1.0
	sun.visible = false
	await _frames(3)
	var no_sun := _mean_lum()
	sun.visible = true
	print("  floor luminance: plain %.4f, self-shadowed %.4f, strength 0 %.4f, no sun %.4f" % [plain, shadowed, strength0, no_sun])
	_check(shadowed < plain - 0.01, "self-shadowing darkens the relief (%.4f vs %.4f)" % [shadowed, plain])
	_check(shadowed > no_sun + 0.01, "but less than without the sun (%.4f vs %.4f)" % [shadowed, no_sun])
	_check(absf(strength0 - plain) < 0.002, "strength 0 = without (%.4f vs %.4f)" % [strength0, plain])

	# 2. Depth offset.
	mat.heightmap_self_shadow = false
	mat.heightmap_flip_texture = true # Bricks deep, mortar up: most of the floor is 32 cm below the mesh surface.
	mat.heightmap_scale = 16.0
	post.visible = true
	await _frames(4)
	var red_flat := _red()
	mat.heightmap_depth_offset = true
	await _frames(4)
	var red_relief := _red()
	print("  red post pixels: flat depth %d, relief depth %d" % [red_flat, red_relief])
	_check(red_relief > red_flat + 10, "with depth offset the post shows down into the relief (%d vs %d)" % [red_relief, red_flat])
	mat.heightmap_depth_offset = false
	post.visible = false

	# 3. MAIN_LIGHT_SHADOW from a custom shader.
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(0.8); MAIN_LIGHT_SHADOW = 0.0; }\n"
	var custom := ShaderMaterial.new()
	custom.shader = sh
	var sh_lit := Shader.new()
	sh_lit.code = "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(0.8); }\n"
	var flat := ShaderMaterial.new()
	flat.shader = sh_lit
	(floor_mi.mesh as PlaneMesh).material = flat
	await _frames(3)
	var lit := _mean_lum()
	(floor_mi.mesh as PlaneMesh).material = custom
	await _frames(3)
	var custom_dark := _mean_lum()
	sun.visible = false
	(floor_mi.mesh as PlaneMesh).material = flat
	await _frames(3)
	var unlit := _mean_lum()
	print("  flat floor: lit %.4f, MAIN_LIGHT_SHADOW = 0 %.4f, no sun %.4f" % [lit, custom_dark, unlit])
	_check(lit > unlit + 0.02, "the sun lights the flat floor (%.4f vs %.4f)" % [lit, unlit])
	_check(absf(custom_dark - unlit) < 0.003, "MAIN_LIGHT_SHADOW = 0 removes the sun only (%.4f vs %.4f)" % [custom_dark, unlit])

	print("px_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
