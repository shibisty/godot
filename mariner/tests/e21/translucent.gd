extends SceneTree
# E21: translucent (coloured) shadows of the sun - GeometryInstance3D.shadow_translucent.
#   godot --path . --rendering-driver vulkan -s translucent.gd     -> "ts_check ok"
# A white floor under a high sun; above it a red glass pane (alpha 0.6), a sailcloth (opaque, backlight 0.3) and an
# opaque box; a pillar reaching through a blue pane. Seen from above.
# 1. With the flag: under the glass the light is red ((1, 0.4, 0.4) of the light), under the sail its backlight
#    colour (0.3 sRGB = 0.073 of the light); the box
#    still casts a full shadow; the top of the pillar (above the blue pane) is lit as the open floor.
# 2. Without the flag (stock): the sail casts an opaque shadow, the alpha-blended glass none.
# 3. The sun turns: the tinted patch moves with it (the map follows the light).

var fails := PackedStringArray()
var vp: SubViewport
var sun: DirectionalLight3D
var glass: MeshInstance3D
var sail: MeshInstance3D
var pane3: MeshInstance3D
var cam: Camera3D

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image() -> Image:
	await _frames(6)
	var img := _mshot(vp)
	img.convert(Image.FORMAT_RGBAF)
	return img

func _mean_at(img: Image, p: Vector3, half := 3) -> Color:
	var s := cam.unproject_position(p)
	var c := Color(0, 0, 0, 0)
	var n := 0
	for y in range(int(s.y) - half, int(s.y) + half):
		for x in range(int(s.x) - half, int(s.x) + half):
			c += img.get_pixel(x, y)
			n += 1
	return (c / n).srgb_to_linear() # Ratios of light are linear.

func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	vp.add_child(mi)
	return mi

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(400, 300)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.2, 0.2)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.05, 0.05, 0.05)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.light_energy = 1.0
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(20), 0)
	vp.add_child(sun)

	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.8, 0.8, 0.8)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(16, 16)
	pm.material = white
	floor_mi.mesh = pm
	vp.add_child(floor_mi)

	var red_glass := StandardMaterial3D.new()
	red_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	red_glass.albedo_color = Color(1.0, 0.0, 0.0, 0.6)
	glass = _box(Vector3(1.2, 0.05, 1.2), Vector3(-2.5, 1.5, 0), red_glass)

	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.9, 0.88, 0.8)
	cloth.backlight_enabled = true
	cloth.backlight = Color(0.3, 0.3, 0.3)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	sail = _box(Vector3(1.2, 0.02, 1.2), Vector3(2.5, 1.5, 0), cloth)

	_box(Vector3(1.0, 1.0, 1.0), Vector3(0, 1.0, 3.5), white) # Opaque box (floats, its shadow on the floor).
	# A third (blue) pane with a pillar through it: the top of the pillar is above the pane.
	var blue_glass := StandardMaterial3D.new()
	blue_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blue_glass.albedo_color = Color(0.0, 0.0, 1.0, 0.8)
	pane3 = _box(Vector3(1.2, 0.05, 1.2), Vector3(4.0, 1.5, -3.5), blue_glass)
	_box(Vector3(0.3, 2.2, 0.3), Vector3(4.0, 1.1, -3.5), white)

	cam = Camera3D.new()
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, -1, -0.001), Vector3(0, 0, -1)), Vector3(0, 12, 0))
	cam.fov = 60
	vp.add_child(cam)
	_run.call_deferred()

# Where the light through a point at height h above (x, z) lands on the floor.
func _floor_under(x: float, h: float, z: float) -> Vector3:
	var to_light := sun.global_transform.basis.z # The light shines along -Z.
	var p := Vector3(x, h, z)
	return p - to_light * (h / to_light.y)

func _run() -> void:
	_check("shadow_translucent" in glass and glass.shadow_translucent == false, "property and default")
	var open_p := Vector3(0, 0, -4)
	var under_glass := _floor_under(-2.5, 1.5, 0.0)
	var under_sail := _floor_under(2.5, 1.5, 0.0)
	var under_box := _floor_under(0, 1.0, 3.5)
	var pillar_top := Vector3(4.0, 2.2, -3.5)

	var stock := await _image()
	glass.shadow_translucent = true
	sail.shadow_translucent = true
	pane3.shadow_translucent = true
	var tinted := await _image()
	if OS.has_environment("TS_SHOTS"):
		stock.save_png("/tmp/ts_stock.png")
		tinted.save_png("/tmp/ts_tinted.png")

	var lit := _mean_at(tinted, open_p)
	var g := _mean_at(tinted, under_glass)
	var s := _mean_at(tinted, under_sail)
	var b := _mean_at(tinted, under_box)
	var top := _mean_at(tinted, pillar_top)
	var g0 := _mean_at(stock, under_glass)
	var s0 := _mean_at(stock, under_sail)
	print("  open floor (%.3f, %.3f, %.3f)" % [lit.r, lit.g, lit.b])
	print("  under the glass: stock (%.3f, %.3f, %.3f) -> translucent (%.3f, %.3f, %.3f)" % [g0.r, g0.g, g0.b, g.r, g.g, g.b])
	print("  under the sail:  stock (%.3f, %.3f, %.3f) -> translucent (%.3f, %.3f, %.3f)" % [s0.r, s0.g, s0.b, s.r, s.g, s.b])
	print("  under the box (%.3f, %.3f, %.3f), pillar top (%.3f, %.3f, %.3f)" % [b.r, b.g, b.b, top.r, top.g, top.b])
	var amb := b.g # Shadowed floor: only ambient.
	# Stock Godot: the sailcloth casts an opaque shadow, the alpha-blended glass none at all.
	_check(s0.r < lit.r * 0.35, "without the flag: the sail casts an opaque shadow")
	_check(g0.g > lit.g * 0.9, "without the flag: the alpha-blended glass casts no shadow (stock)")
	_check(g.r > lit.r * 0.85, "the glass lets the red through (%.3f of %.3f)" % [g.r, lit.r])
	var g_ratio: float = (g.g - amb) / max(lit.g - amb, 1e-4)
	_check(g_ratio > 0.3 and g_ratio < 0.5, "green and blue under the red glass about 40 %% of the light (%.2f)" % g_ratio)
	var s_ratio: float = (s.g - amb) / max(lit.g - amb, 1e-4)
	var expected := Color(0.3, 0.3, 0.3).srgb_to_linear().g # The backlight colour, in linear light.
	_check(absf(s_ratio - expected) < expected * 0.25, "the sail lets its backlight through (%.3f, expected %.3f)" % [s_ratio, expected])
	_check(b.r < lit.r * 0.35, "the opaque box still shadows fully")
	_check(absf(top.r - top.g) < 0.03 and top.g > lit.g * 0.85, "above the glass: not tinted")

	# The sun turns: the tinted patch moves the other way.
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(110), 0)
	var turned := await _image()
	var g_old := _mean_at(turned, under_glass)
	var g_new := _mean_at(turned, _floor_under(-2.5, 1.5, 0.0))
	print("  sun turned: old spot (%.3f, %.3f, %.3f), new spot (%.3f, %.3f, %.3f)" % [g_old.r, g_old.g, g_old.b, g_new.r, g_new.g, g_new.b])
	_check(g_new.r > g_new.g * 1.8 and g_old.r < g_old.g * 1.2, "the red patch follows the sun")

	print("ts_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
