extends SceneTree
# E20e: alpha test and raytracing_opacity in the ray traced sun shadows (E20b, Replace mode).
#   godot --path . --rendering-driver vulkan -s alpha_shadow.gd     -> "alpha_shadow_check ok"
# The sun tilted 0.5 rad from the vertical (angular size 0.5 deg), the objects 3 m up so their shadows land beside them, a white floor seen from above, black sky and ambient.
# 1. A leaf card: a quad 1 m above the floor with an alpha-scissor texture, half of it holes (stripes). The ray traced
#    shadow on the floor has the stripes (about half of the area lit), as the shadow maps do; before E20e the whole
#    quad was solid.
# 2. A box with raytracing_opacity 0.5 (a stand-in canopy): the opacity is per surface crossed (as in the path tracer),
#    a ray crosses the top and the bottom, so a quarter of the light passes on average (denoised).
# 3. An opaque box: full shadow, as before.

var fails := PackedStringArray()
var vp: SubViewport
var env: Environment
var cam: Camera3D
var sun: DirectionalLight3D
const W := 320
const H := 240
const TILT := 0.5
const UP := 3.0

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _image(frames := 40) -> Image:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img

# Mean light on the floor over a square of half size `h` metres at (x, z), and the share of lit pixels.
func _floor(img: Image, x: float, z: float, h: float, lit: float) -> Vector2:
	var a := cam.unproject_position(Vector3(x - h, 0, z - h))
	var b := cam.unproject_position(Vector3(x + h, 0, z + h))
	var s := 0.0
	var n := 0
	var lit_n := 0
	for py in range(int(minf(a.y, b.y)) + 1, int(maxf(a.y, b.y))):
		for px in range(int(minf(a.x, b.x)) + 1, int(maxf(a.x, b.x))):
			var v := img.get_pixel(px, py).g / lit
			s += v
			n += 1
			if v > 0.5:
				lit_n += 1
	return Vector2(s / maxf(n, 1), float(lit_n) / maxf(n, 1))

func _box(size: Vector3, pos: Vector3, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	if mat:
		bm.material = mat
	mi.mesh = bm
	mi.position = pos
	vp.add_child(mi)
	return mi

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.raytracing_scene_enabled = true
	vp.use_hdr_2d = true
	root.add_child(vp)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.restir_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	cam = Camera3D.new()
	# Perspective: with an orthographic camera the cascades of the shadow maps lose the thin stripes (and with a short
	# max distance all shadows), which is not what this test is about.
	cam.fov = 33.4
	cam.position = Vector3(0, 10, 0)
	cam.rotation = Vector3(-PI / 2, 0, 0)
	vp.add_child(cam)
	sun = DirectionalLight3D.new()
	sun.rotation = Vector3(-PI / 2 + TILT, 0, 0)
	sun.shadow_enabled = true
	sun.light_angular_distance = 0.5
	sun.set("light_restir", true)
	vp.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_mi.mesh = pm
	vp.add_child(floor_mi)
	# 1. Leaf card with stripes of holes: 8 stripes over 1.6 m.
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			img.set_pixel(x, y, Color(0.2, 0.6, 0.2, 1.0 if (x / 4) % 2 == 0 else 0.0))
	var leaf := StandardMaterial3D.new()
	leaf.albedo_texture = ImageTexture.create_from_image(img)
	leaf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf.alpha_scissor_threshold = 0.5
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var card := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.6, 1.6)
	qm.material = leaf
	card.mesh = qm
	card.position = Vector3(-1.8, UP, 0)
	card.rotation = Vector3(-PI / 2, 0, 0)
	vp.add_child(card)
	# 2. Partly transparent stand-in.
	var half := _box(Vector3(1.4, 0.2, 1.4), Vector3(0.2, UP, 0))
	half.set("raytracing_opacity", 0.5)
	# 3. Opaque box.
	_box(Vector3(1.0, 0.2, 1.0), Vector3(2.0, UP, 0))
	_run.call_deferred()

func _run() -> void:
	# Reference light: open floor.
	sun.set("light_restir", false)
	var maps := await _image()
	sun.set("light_restir", true)
	var traced := await _image(80)
	# Where the shadows fall: the light goes along -Z of the sun basis.
	var d := -sun.global_transform.basis.z
	var sz := UP * d.z / -d.y
	var lit_maps := maxf(_floor(maps, 0, 2.2, 0.3, 1.0).x, 1e-4)
	var lit_rt := maxf(_floor(traced, 0, 2.2, 0.3, 1.0).x, 1e-4)
	var card_maps := _floor(maps, -1.8, sz, 0.5, lit_maps)
	var card_rt := _floor(traced, -1.8, sz, 0.5, lit_rt)
	var half_rt := _floor(traced, 0.2, sz, 0.4, lit_rt)
	var box_rt := _floor(traced, 2.0, sz, 0.3, lit_rt)
	print("  shadows at z %.2f" % sz)
	print("  open floor: maps %.4f, traced %.4f" % [lit_maps, lit_rt])
	print("  leaf card: maps mean %.3f lit share %.3f; traced mean %.3f lit share %.3f" % [card_maps.x, card_maps.y, card_rt.x, card_rt.y])
	print("  opacity 0.5 box: traced mean %.3f; opaque box: traced mean %.3f" % [half_rt.x, box_rt.x])
	if OS.has_environment("E20E_SHOTS"):
		maps.save_png("/tmp/e20e_maps.png")
		traced.save_png("/tmp/e20e_traced.png")
	_check(card_maps.y > 0.3 and card_maps.y < 0.7, "test setup: shadow maps show the stripes (%.3f)" % card_maps.y)
	_check(card_rt.y > 0.3 and card_rt.y < 0.7, "traced shadow of the leaf card has the holes (lit share %.3f)" % card_rt.y)
	_check(absf(card_rt.x - card_maps.x) < 0.15, "traced leaf shadow as dark as the maps' (%.3f vs %.3f)" % [card_rt.x, card_maps.x])
	_check(half_rt.x > 0.15 and half_rt.x < 0.35, "raytracing_opacity 0.5 box (two surfaces) lets about a quarter through (%.3f)" % half_rt.x)
	_check(box_rt.x < 0.1, "opaque box: full shadow (%.3f)" % box_rt.x)
	print("alpha_shadow_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
