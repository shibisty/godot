extends SceneTree
# E22: screen space collision of GPU particles (GPUParticles3D.collision_screen_space).
#   godot --path . --rendering-driver vulkan -s particles_depth.gd     -> "pd_check ok"
# No GPUParticlesCollision3D nodes at all. Three rain emitters (rigid collision, no bounce):
#   A over the deck (a floor box, top at y = 0), B over a crate (top at y = 1), C over open water (nothing under it)
#   and hidden from the camera behind a wall 3 m nearer (screen space must not stop it there).
# The particles' bounds (capture_aabb) tell where they stopped:
# 1. Without the flag: all three fall through (stock: only collision nodes stop particles).
# 2. With it: A rests on the deck, B on the crate, C keeps falling.
# The rain is drawn transparent: opaque particles would be in the depth buffer and collide with themselves.

var fails := PackedStringArray()
var vp: SubViewport
var emitters := {}

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _seconds(s: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000.0:
		await _frames(1)

func _box(size: Vector3, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	vp.add_child(mi)

func _emitter(name: String, pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 64
	p.lifetime = 30.0
	p.preprocess = 0.0
	p.fixed_fps = 30
	p.visibility_aabb = AABB(Vector3(-50, -200, -50), Vector3(100, 400, 100))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(0.3, 0.05, 0.3)
	m.direction = Vector3(0, -1, 0)
	m.spread = 0.0
	m.initial_velocity_min = 0.5
	m.initial_velocity_max = 0.5
	m.gravity = Vector3(0, -9.8, 0)
	m.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	m.collision_bounce = 0.0
	m.collision_friction = 1.0
	p.process_material = m
	var qm := QuadMesh.new()
	qm.size = Vector2(0.05, 0.05)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Rain drawn transparent: it stays out of the depth buffer it collides with.
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_color = Color(0.8, 0.9, 1.0, 0.6)
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.material = dm
	p.draw_pass_1 = qm
	p.collision_base_size = 0.05
	p.position = pos
	vp.add_child(p)
	emitters[name] = p
	return p

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(480, 320)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.4, 0.5)
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.0, 0.4, 0)
	vp.add_child(sun)
	_box(Vector3(6, 0.2, 6), Vector3(0, -0.1, 0)) # Deck: x, z in [-3, 3], top at 0.
	_box(Vector3(1.2, 1.0, 1.2), Vector3(1.5, 0.5, 0.5)) # Crate: top at 1.
	_box(Vector3(4, 18, 0.2), Vector3(4, -1, -1)) # Wall in front of C, 3 m nearer the camera.
	_emitter("A", Vector3(-1.2, 4.0, 0.5))
	_emitter("B", Vector3(1.5, 4.0, 0.5))
	_emitter("C", Vector3(4.5, 4.0, -4.0))
	var cam := Camera3D.new()
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, -4, -8), Vector3.UP), Vector3(0, 4, 8))
	cam.fov = 70
	vp.add_child(cam)
	_run.call_deferred()

func _restart(screen: bool) -> void:
	for e: GPUParticles3D in emitters.values():
		e.collision_screen_space = screen
		e.restart()

func _bottoms() -> Dictionary:
	var r := {}
	for k: String in emitters:
		var e: GPUParticles3D = emitters[k]
		var aabb := e.capture_aabb()
		r[k] = e.position.y + aabb.position.y # capture_aabb is in the emitter's space.
	return r

# Runs until the free-falling C is far down (simulated time follows the frames, not the clock).
func _fall() -> Dictionary:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < 30000:
		await _seconds(0.5)
		var b := _bottoms()
		if b["C"] < -8.0:
			return b
	return _bottoms()

func _run() -> void:
	_check("collision_screen_space" in emitters["A"] and emitters["A"].collision_screen_space == false, "property and default")
	await _frames(10) # Shaders compiled.
	_restart(false)
	var stock := await _fall()
	_restart(true)
	var screen := await _fall()
	for k in ["A", "B", "C"]:
		print("  %s: lowest particle y = %.2f without, %.2f with screen space collision" % [k, stock[k], screen[k]])
	_check(stock["A"] < -3.0 and stock["B"] < -3.0 and stock["C"] < -3.0, "without the flag all fall through")
	_check(screen["A"] > -0.2 and screen["A"] < 0.3, "A rests on the deck (%.2f)" % screen["A"])
	_check(screen["B"] > 0.8 and screen["B"] < 1.3, "B rests on the crate (%.2f)" % screen["B"])
	_check(screen["C"] < -8.0, "C (behind a nearer wall) keeps falling (%.2f)" % screen["C"])
	_mshot(vp) # The last frame, for the feature table (MARINER_SHOTS).
	print("pd_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
