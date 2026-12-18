extends SceneTree
# Mariner AA2: the path tracer's alpha test reads BaseMaterial3D.alpha_mask_texture (a distance field) - photo mode
# close-ups of leaves with the contour of a vector mask. An unlit white serrated leaf on black, ~4x magnified past a
# 256 texture, accumulated: the reference (alpha 4096), the game alpha (256) and an MSDF of 128 baked by
# BaseMaterial3D.bake_alpha_mask() from the 4096 mask. The contour deviation (pixels) against the reference:
# the MSDF is at least as close as the alpha 256 (and an MSDF ignored by the path tracer would be a full quad).
#   godot --path . -s pt_mask.gd  -> "pt_mask_check ok"

var fails := PackedStringArray()
var vp: SubViewport
var leaf: MeshInstance3D

func _check(cond: bool, what: String) -> void:
	print("pt_mask: ", "ok   " if cond else "FAIL ", what)
	if not cond:
		fails.append(what)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(480, 270)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.raytracing_scene_enabled = true
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.pathtracing_enabled = true
	we.environment = env
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0.045, 0.03, 0.12) # Close to the teeth on the right side of the leaf.
	vp.add_child(cam)
	cam.current = true
	leaf = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.2, 0.2)
	leaf.mesh = q
	vp.add_child(leaf)
	_run.call_deferred()

func _la8(path: String, mipmaps: bool) -> Texture2D:
	var l := Image.load_from_file(ProjectSettings.globalize_path(path))
	l.convert(Image.FORMAT_L8)
	var img := Image.create_empty(l.get_width(), l.get_height(), false, Image.FORMAT_LA8)
	var data := PackedByteArray()
	data.resize(l.get_width() * l.get_height() * 2)
	var src := l.get_data()
	for i in src.size():
		data[i * 2] = 255
		data[i * 2 + 1] = src[i]
	img.set_data(l.get_width(), l.get_height(), false, Image.FORMAT_LA8, data)
	if mipmaps:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	return m

# Accumulated image (linear values of the red channel).
func _render(m: Material) -> PackedFloat32Array:
	leaf.material_override = m
	for i in 96:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _mshot(vp)
	var out := PackedFloat32Array()
	out.resize(img.get_width() * img.get_height())
	for y in img.get_height():
		for x in img.get_width():
			var v := img.get_pixel(x, y).r
			out[y * img.get_width() + x] = v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return out

func _run() -> void:
	var ref_m := _material()
	ref_m.albedo_texture = _la8("res://tex/serrated_ref4096.png", false)
	ref_m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var alpha_m := _material()
	alpha_m.albedo_texture = _la8("res://tex/serrated_alpha256.png", true)
	var src := Image.load_from_file(ProjectSettings.globalize_path("res://tex/serrated_ref4096.png"))
	var mask := BaseMaterial3D.bake_alpha_mask(src, Vector2i(128, 128), BaseMaterial3D.ALPHA_MASK_MSDF, 4.0)
	_check(mask != null and mask.get_format() == Image.FORMAT_RGB8, "bake_alpha_mask: an RGB8 MSDF")
	mask.generate_mipmaps()
	var msdf_m := _material()
	msdf_m.alpha_mask_mode = BaseMaterial3D.ALPHA_MASK_MSDF
	msdf_m.alpha_mask_texture = ImageTexture.create_from_image(mask)

	var ref := await _render(ref_m)
	var alpha := await _render(alpha_m)
	var msdf := await _render(msdf_m)
	var edge := 0
	var area := 0.0
	var d_alpha := 0.0
	var d_msdf := 0.0
	for i in ref.size():
		area += ref[i]
		if ref[i] > 0.05 and ref[i] < 0.95:
			edge += 1
		d_alpha += absf(alpha[i] - ref[i])
		d_msdf += absf(msdf[i] - ref[i])
	var dev_alpha: float = d_alpha / maxf(edge, 1.0)
	var dev_msdf: float = d_msdf / maxf(edge, 1.0)
	print("pt_mask: leaf %.0f px, edge %d px; contour deviation alpha 256 %.3f px, MSDF 128 %.3f px" % [area, edge, dev_alpha, dev_msdf])
	_check(area > 20000.0 and edge > 200, "the reference has a leaf edge in view")
	_check(dev_msdf < 1.0, "the path tracer reads the MSDF mask (%.3f px)" % dev_msdf)
	_check(dev_msdf <= dev_alpha * 1.05, "MSDF 128 at least as close as alpha 256")
	print("pt_mask_check ", "ok" if fails.is_empty() else "FAIL " + "; ".join(fails))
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
