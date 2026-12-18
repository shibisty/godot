extends SceneTree
# G1c: GPU particles collide with the overhead map (GPUParticles3D.collision_overhead_map).
#   godot --path . --rendering-driver vulkan -s overhead_particles.gd     -> "overhead_particles_check ok"
# No GPUParticlesCollision3D nodes, no screen space collision.
# Rain emitters (rigid collision, no bounce):
#   A over a roof (6 x 6 m, top at 3.3 m) - rests on the roof;
#   B over open ground (top at 0) - rests on the ground;
#   C under the roof (at 2 m) - far below the top of the map there: not pushed up onto the roof, falls (the map has
#     nothing under the roof);
# Without the flag, or with the map off, all fall through. The particles' bounds (capture_aabb) tell where they stopped.

var fails := PackedStringArray()
var vp: SubViewport
var env: Environment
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
	p.draw_pass_1 = qm
	p.collision_base_size = 0.05
	p.position = pos
	vp.add_child(p)
	emitters[name] = p
	return p

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 200)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.4, 0.5)
	env.overhead_map_enabled = true
	env.overhead_map_size = 128.0
	env.overhead_map_height = 64.0
	env.overhead_map_resolution = 512
	we.environment = env
	vp.add_child(we)
	_box(Vector3(60, 0.2, 60), Vector3(0, -0.1, 0)) # Ground: top at 0.
	_box(Vector3(6, 0.3, 6), Vector3(0, 3.15, 0)) # Roof: top at 3.3.
	_emitter("A", Vector3(0, 6.0, 0))
	_emitter("B", Vector3(8, 4.0, 0))
	_emitter("C", Vector3(-1, 2.0, -1))
	var cam := Camera3D.new()
	# On screen (Godot simulates the particles a camera sees); screen space collision stays off.
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, -4, -16), Vector3.UP), Vector3(2, 6, 16))
	cam.fov = 70
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _restart(flag: bool) -> void:
	for e: GPUParticles3D in emitters.values():
		e.collision_overhead_map = flag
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
	_check("collision_overhead_map" in emitters["A"] and emitters["A"].collision_overhead_map == false, "property and default")
	await _frames(10) # Shaders compiled, the map drawn.
	_restart(false)
	var stock := await _fall()
	_restart(true)
	var with_map := await _fall()
	for k in ["A", "B", "C"]:
		print("  %s: lowest particle y = %.2f without, %.2f with the overhead map collision" % [k, stock[k], with_map[k]])
	_check(stock["A"] < -3.0 and stock["B"] < -3.0 and stock["C"] < -3.0, "without the flag all fall through")
	_check(with_map["A"] > 3.1 and with_map["A"] < 3.6, "A rests on the roof (%.2f)" % with_map["A"])
	_check(with_map["B"] > -0.2 and with_map["B"] < 0.3, "B rests on the ground (%.2f)" % with_map["B"])
	_check(with_map["C"] < -3.0, "C (under the roof) is not pushed onto the roof (%.2f)" % with_map["C"])
	# The map turned off with the flag on (its texture freed): no collision, nothing breaks.
	env.overhead_map_enabled = false
	await _frames(4)
	_restart(true)
	var map_off := await _fall()
	print("  map off, flag on: A %.2f, B %.2f" % [map_off["A"], map_off["B"]])
	_check(map_off["A"] < -3.0 and map_off["B"] < -3.0, "map off: they fall through")
	_mshot(vp) # The last frame, for the feature table (MARINER_SHOTS).
	print("overhead_particles_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
