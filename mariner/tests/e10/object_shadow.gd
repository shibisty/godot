extends SceneTree
# E10b: directional object shadow (own map for selected layers, e.g. the own ship).
#   godot --path . --rendering-driver vulkan -s object_shadow.gd     -> "os_check ok"

var fails := PackedStringArray()
var vp: SubViewport
var sun: DirectionalLight3D
var ship := Node3D.new()
var parts: Array[MeshInstance3D] = []
var cam: Camera3D

const SHIP_LAYER := 1 << 1 # render layer 2

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(480, 270)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.4, 0.5, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.2, 0.2, 0.2)
	vp.add_child(env)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 1000.0
	sun.rotation_degrees = Vector3(-60, 20, 0)
	vp.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1000, 1000)
	ground.mesh = pm
	vp.add_child(ground)
	# "Ship": a hull and 40 superstructure blocks on layer 2, 10 m above the ground.
	vp.add_child(ship)
	ship.position = Vector3(0, 10, -40)
	var hull := BoxMesh.new()
	hull.size = Vector3(12, 4, 80)
	var block := BoxMesh.new()
	block.size = Vector3(2, 3, 2)
	var m := MeshInstance3D.new()
	m.mesh = hull
	parts.append(m)
	for i in 40:
		var b := MeshInstance3D.new()
		b.mesh = block
		b.position = Vector3(-4 + (i % 5) * 2.0, 3.5, -30 + (i / 5) * 8.0)
		parts.append(b)
	for p in parts:
		p.layers = SHIP_LAYER
		ship.add_child(p)
	cam = Camera3D.new()
	cam.position = Vector3(30, 50, 40)
	cam.far = 2000.0
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image() -> Image:
	await _frames(4)
	return _mshot(vp)

func _diff(a: Image, b: Image) -> float:
	var da := a.get_data()
	var db := b.get_data()
	var s := 0.0
	for i in range(0, da.size(), 5):
		s += abs(int(da[i]) - int(db[i]))
	return s / (da.size() / 5.0) / 255.0

func _shadow_draws() -> int:
	return int(vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))

func _run() -> void:
	cam.look_at(Vector3(0, 0, -40))
	var probe := DirectionalLight3D.new()
	_check("object_shadow_layers" in probe, "property")
	probe.free()
	_check(sun.object_shadow_size == 2048 and sun.object_shadow_from_cascade == 1, "defaults")

	# A: cascades only (reference).
	var a := await _image()
	var draws_a := _shadow_draws()
	# C: the ship casts no shadow at all.
	sun.shadow_caster_mask = 0xFFFFF & ~SHIP_LAYER
	var c := await _image()
	sun.shadow_caster_mask = 0xFFFFF
	var dac := _diff(a, c)
	print("  ship shadow present (A vs C): %.4f" % dac)
	_check(dac > 0.001, "the scene has a visible ship shadow (%.4f)" % dac)

	# B: object shadow, ship out of every cascade.
	sun.object_shadow_layers = SHIP_LAYER
	sun.object_shadow_from_cascade = 0
	var b := await _image()
	if OS.has_environment("OS_SHOTS"):
		a.save_png("/tmp/os_a_cascades.png")
		b.save_png("/tmp/os_b_object.png")
		c.save_png("/tmp/os_c_none.png")
	var dab := _diff(a, b)
	var dbc := _diff(b, c)
	print("  object shadow only vs cascades (A vs B): %.4f, vs no ship shadow (B vs C): %.4f" % [dab, dbc])
	_check(dab < dac * 0.35, "object shadow looks like the cascade shadow (%.4f vs %.4f)" % [dab, dac])
	_check(dbc > dac * 0.65, "object shadow is there (%.4f)" % dbc)

	# From cascade 1: fewer shadow draws (ship in cascade 0 only + one object pass).
	sun.object_shadow_from_cascade = 1
	var b1 := await _image()
	var draws_b1 := _shadow_draws()
	print("  shadow primitives: cascades %d, object shadow from cascade 1: %d" % [draws_a, draws_b1])
	_check(draws_b1 < draws_a, "fewer shadow primitives (%d < %d)" % [draws_b1, draws_a])
	_check(_diff(a, b1) < dac * 0.35, "from cascade 1 looks the same (%.4f)" % _diff(a, b1))

	# Beyond the shadow distance: cascades lose the ship shadow, the object shadow keeps it.
	sun.directional_shadow_max_distance = 20.0
	sun.object_shadow_layers = 0
	var d := await _image()
	sun.object_shadow_layers = SHIP_LAYER
	var e := await _image()
	sun.shadow_caster_mask = 0xFFFFF & ~SHIP_LAYER
	var ec := await _image()
	if OS.has_environment("OS_SHOTS"):
		d.save_png("/tmp/os_d_far_cascades.png")
		e.save_png("/tmp/os_e_far_object.png")
	sun.shadow_caster_mask = 0xFFFFF
	print("  far: cascades only vs no ship shadow %.4f, object shadow vs no ship shadow %.4f" % [_diff(d, ec), _diff(e, ec)])
	_check(_diff(d, ec) < 0.004, "far ship: no cascade shadow (%.4f)" % _diff(d, ec))
	_check(_diff(e, ec) > dac * 0.5, "far ship: object shadow (%.4f)" % _diff(e, ec))
	sun.directional_shadow_max_distance = 1000.0

	# The ship moves: the shadow follows (same picture as cascades after the move).
	ship.position.x += 15.0
	sun.object_shadow_layers = 0
	var m_ref := await _image()
	sun.object_shadow_layers = SHIP_LAYER
	var m_obj := await _image()
	_check(_diff(m_ref, m_obj) < dac * 0.35, "moved ship: object shadow follows (%.4f)" % _diff(m_ref, m_obj))

	# With the shadow cache (E10): the ship is out of cascades 1-3, they hit while the ship moves.
	if ClassDB.class_has_method("RenderingServer", "directional_shadow_cache_set_enabled"):
		RenderingServer.directional_shadow_cache_set_enabled(true)
		await _frames(40)
		var h0 := int(RenderingServer.directional_shadow_cache_get_stats().get("total_hits", 0))
		var r0 := int(RenderingServer.directional_shadow_cache_get_stats().get("total_refreshes", 0))
		for i in 10:
			ship.position.z += 0.5
			await _frames(1)
		var st := RenderingServer.directional_shadow_cache_get_stats()
		var hits := int(st.get("total_hits", 0)) - h0
		var refr := int(st.get("total_refreshes", 0)) - r0
		print("  cache while the ship moves: hits %d, refreshes %d" % [hits, refr])
		_check(hits >= 30, "cascades hit while the ship moves (%d)" % hits)
		RenderingServer.directional_shadow_cache_set_enabled(false)

	print("os_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
