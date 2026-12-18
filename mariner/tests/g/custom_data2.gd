extends SceneTree
# E14c: a second vec4 of custom data per MultiMesh instance (use_custom_data2, INSTANCE_CUSTOM2).
#   godot --path . --rendering-driver vulkan -s custom_data2.gd [--rendering-method mobile | --rendering-driver opengl3]
#   -> "custom_data2_check ok"
# Three quads of one MultiMesh, unshaded: red from INSTANCE_CUSTOM.r, green and blue from INSTANCE_CUSTOM2.gb, each
# instance its own values - set per instance, then all at once by the buffer (20 floats per instance). Compatibility
# has no vertex attribute left for it: INSTANCE_CUSTOM2 reads 0 there, the first custom data still right.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var mm: MultiMesh

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(300, 100)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded;
varying vec3 c;
void vertex() { c = vec3(INSTANCE_CUSTOM.r, INSTANCE_CUSTOM2.g, INSTANCE_CUSTOM2.b); }
void fragment() { ALBEDO = c; }
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var quad := QuadMesh.new()
	quad.size = Vector2(0.8, 0.8)
	quad.material = mat
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_custom_data2 = true
	mm.mesh = quad
	mm.instance_count = 3
	for i in 3:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(i - 1.0, 0, 0)))
		mm.set_instance_custom_data(i, Color(0.25 * (i + 1), 0, 0, 0))
		mm.set_instance_custom_data2(i, Color(0, 0.2 * (i + 1), 0.9 - 0.3 * i, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	vp.add_child(mmi)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	vp.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 0, 2)
	_run.call_deferred()

func _image() -> Image:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	return _mshot(vp)

func _colors(img: Image) -> Array[Color]:
	# Compatibility writes an unshaded ALBEDO to the 8-bit viewport as it is (sRGB space): no conversion there.
	var raw := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var out: Array[Color] = []
	for i in 3:
		var c := img.get_pixelv(Vector2i(cam.unproject_position(Vector3(i - 1.0, 0, 0))))
		out.append(c if raw else c.srgb_to_linear())
	return out

func _expect(cs: Array[Color], red: Array, green: Array, blue: Array, what: String, compat: bool) -> void:
	for i in 3:
		var want := Color(red[i], 0.0 if compat else green[i], 0.0 if compat else blue[i])
		_check(absf(cs[i].r - want.r) < 0.02 and absf(cs[i].g - want.g) < 0.02 and absf(cs[i].b - want.b) < 0.02, "%s, instance %d: %s (expected %s)" % [what, i, cs[i], want])

func _run() -> void:
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_check(mm.get_instance_custom_data2(1).is_equal_approx(Color(0, 0.4, 0.6, 0)) or compat, "get_instance_custom_data2 back")
	var cs := _colors(await _image())
	print("  per instance: ", cs)
	_expect(cs, [0.25, 0.5, 0.75], [0.2, 0.4, 0.6], [0.9, 0.6, 0.3], "per instance", compat)

	# The whole buffer: 12 (transform) + 4 (custom) + 4 (custom 2) floats per instance.
	var buf := PackedFloat32Array()
	for i in 3:
		buf.append_array([1, 0, 0, i - 1.0, 0, 1, 0, 0, 0, 0, 1, 0])
		buf.append_array([0.1 * (i + 1), 0, 0, 0])
		buf.append_array([0, 0.3 * (i + 1), 0.1, 0])
	mm.buffer = buf
	cs = _colors(await _image())
	print("  by the buffer: ", cs)
	_expect(cs, [0.1, 0.2, 0.3], [0.3, 0.6, 0.9], [0.1, 0.1, 0.1], "by the buffer", compat)
	_check(mm.buffer.size() == 60, "the buffer's size back (%d)" % mm.buffer.size())

	if fails.is_empty():
		print("custom_data2_check ok")
	else:
		print("custom_data2_check FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)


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
