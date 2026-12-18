extends SceneTree
# E14a: instance uniforms of shaders take only the slots they use (were always 16: at most 4096 instances with the
# default rendering/limits/global_shader_variables/buffer_size = 65536), and a failed allocation no longer breaks the
# instance for good.
#   godot --path . --rendering-driver vulkan -s instance_uniforms.gd     -> "iu_check ok"
# 12 000 instances with two instance uniforms each (24 000 slots, 192 000 before), three of them in front of the camera
# with their own colors: the first, one in the middle and the last must show their own color. Then three of them
# switch to a material with four instance uniforms (more slots): still their own colors. The runner checks the log
# for "Too many instances" / "instance_buffer_pos".

const COUNT := 12000

var fails := PackedStringArray()
var vp: SubViewport
var nodes: Array[MeshInstance3D] = []

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _material(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(240, 80)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.0
	cam.position = Vector3(0, 0, 5)
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

# Color in the middle of the third of the image at x_third (0, 1, 2).
func _color(img: Image, x_third: int) -> Color:
	return img.get_pixel(int((x_third + 0.5) * img.get_width() / 3.0), img.get_height() / 2).srgb_to_linear()

func _run() -> void:
	var two := _material("shader_type spatial;\nrender_mode unshaded;\ninstance uniform vec4 tint = vec4(1.0);\ninstance uniform float boost = 1.0;\nvoid fragment() { ALBEDO = tint.rgb * boost; }\n")
	var four := _material("shader_type spatial;\nrender_mode unshaded;\ninstance uniform vec4 tint = vec4(1.0);\ninstance uniform float boost = 1.0;\ninstance uniform float unused_a = 0.0;\ninstance uniform vec4 extra = vec4(0.0);\nvoid fragment() { ALBEDO = tint.rgb * boost + extra.rgb * 0.0; }\n")
	var quad := QuadMesh.new()
	quad.size = Vector2(0.6, 0.6)
	var t0 := Time.get_ticks_usec()
	for i in COUNT:
		var m := MeshInstance3D.new()
		m.mesh = quad
		m.material_override = two
		m.position = Vector3(0, 0, -50 - i * 0.001) # Out of view (behind the near ones, culled by depth).
		vp.add_child(m)
		m.set_instance_shader_parameter("tint", Color(0.2, 0.2, 0.2))
		nodes.append(m)
	var add_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var picks := [0, COUNT / 2, COUNT - 1]
	var colors := [Color(1, 0, 0), Color(0, 1, 0), Color(0, 0, 1)]
	for k in 3:
		var n: MeshInstance3D = nodes[picks[k]]
		n.position = Vector3(-2.0 + k * 2.0, 0, 0) # Middles of the thirds of the view (6 x 2 m).
		n.set_instance_shader_parameter("tint", colors[k])
		n.set_instance_shader_parameter("boost", 0.8)
	await _frames(4)
	var img := _mshot(vp)
	print("  %d instances added in %.0f ms" % [COUNT, add_ms])
	for k in 3:
		var c := _color(img, k)
		print("  instance %d: %s" % [picks[k], c])
		_check(c.is_equal_approx(colors[k] * 0.8) or (absf(c.r - colors[k].r * 0.8) < 0.02 and absf(c.g - colors[k].g * 0.8) < 0.02 and absf(c.b - colors[k].b * 0.8) < 0.02), "instance %d shows its own color" % picks[k])

	# More slots: the three switch to a material with four instance uniforms (reallocated), values kept.
	for k in 3:
		var n: MeshInstance3D = nodes[picks[k]]
		n.material_override = four
		n.set_instance_shader_parameter("extra", Color(1, 1, 1))
	await _frames(4)
	img = _mshot(vp)
	for k in 3:
		var c := _color(img, k)
		_check(absf(c.r - colors[k].r * 0.8) < 0.02 and absf(c.g - colors[k].g * 0.8) < 0.02 and absf(c.b - colors[k].b * 0.8) < 0.02, "instance %d keeps its color after growing to 4 slots (%s)" % [picks[k], c])

	# Free half and add again (Terra rebuilds batches this way): no errors, colors right.
	for i in range(1, COUNT / 2):
		nodes[i].queue_free()
	await _frames(2)
	for i in range(1, COUNT / 2):
		var m := MeshInstance3D.new()
		m.mesh = quad
		m.material_override = two
		m.position = Vector3(0, 0, -60)
		vp.add_child(m)
		m.set_instance_shader_parameter("tint", Color(0.3, 0.3, 0.3))
	await _frames(4)
	img = _mshot(vp)
	for k in 3:
		var c := _color(img, k)
		_check(absf(c.r - colors[k].r * 0.8) < 0.02 and absf(c.g - colors[k].g * 0.8) < 0.02 and absf(c.b - colors[k].b * 0.8) < 0.02, "instance %d keeps its color after rebuilding half (%s)" % [picks[k], c])

	print("iu_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
