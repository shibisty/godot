extends SceneTree
# Runtime toggling of DDGI in the root viewport (as the bench does it in the game): no crash, no errors.
var env: Environment
func _initialize() -> void:
	root.raytracing_scene_enabled = true
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ssao_enabled = true
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	for i in 30:
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		var mat := StandardMaterial3D.new()
		var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color(randf(), randf(), randf()))
		mat.albedo_texture = ImageTexture.create_from_image(img)
		m.material_override = mat
		m.position = Vector3(i % 6 - 3, (i / 6) * 0.2, -i / 6)
		root.add_child(m)
	var cam := Camera3D.new()
	cam.look_at_from_position(Vector3(0, 3, 6), Vector3.ZERO) # Not in the tree yet in _initialize().
	root.add_child(cam)
	_run.call_deferred()
func _run() -> void:
	for k in 4:
		for i in 20:
			await process_frame
		env.ddgi_enabled = not env.ddgi_enabled
		print("ddgi ", env.ddgi_enabled)
	for i in 20:
		await process_frame
	print("ddgi_toggle_check ok")
	quit()
