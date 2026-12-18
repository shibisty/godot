extends SceneTree
# Fix: a material whose Texture2DRD points to a freed RenderingDevice texture keeps drawing (default texture) instead
# of losing its uniform set ("Texture (binding: N) is not a valid texture" + "Uniforms were never supplied for set (3)"
# every frame, object invisible).
#   godot --path . --rendering-driver vulkan -s freed_rd_texture.gd   -> "freed_rd_texture_check ok"
var vp: SubViewport
var mat: ShaderMaterial
var fails := PackedStringArray()

func _check(c: bool, what: String) -> void:
	if not c:
		fails.append(what)
		print("  FAIL: ", what)

func _rd_tex(rd: RenderingDevice, col: Color) -> RID:
	var f := RDTextureFormat.new()
	f.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
	f.width = 4
	f.height = 4
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
	var data := PackedByteArray()
	for i in 16:
		data.append_array([int(col.r * 255), int(col.g * 255), int(col.b * 255), 255])
	return rd.texture_create(f, RDTextureView.new(), [data])

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(64, 64)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 2)
	vp.add_child(cam)
	var m := MeshInstance3D.new()
	m.mesh = QuadMesh.new()
	(m.mesh as QuadMesh).size = Vector2(4, 4)
	var sh := Shader.new()
	sh.code = "shader_type spatial; render_mode unshaded; uniform sampler2D a : hint_default_white; uniform sampler2D tex : hint_default_white;\nvoid fragment() { ALBEDO = texture(a, UV).rgb * texture(tex, UV).rgb; }"
	mat = ShaderMaterial.new()
	mat.shader = sh
	m.material_override = mat
	vp.add_child(m)
	_run.call_deferred()

func _center() -> Color:
	await RenderingServer.frame_post_draw
	return _mshot(vp).get_pixel(32, 32)

func _run() -> void:
	var rd := RenderingServer.get_rendering_device()
	var t2 := Texture2DRD.new()
	var red := _rd_tex(rd, Color(1, 0, 0))
	t2.texture_rd_rid = red
	mat.set_shader_parameter("tex", t2)
	for i in 4:
		await process_frame
	var c0: Color = await _center()
	print("  red texture: ", c0)
	_check(c0.r > 0.9 and c0.g < 0.1, "drawn with the RD texture")
	# Free the RD texture while Texture2DRD still points to it (as a script freeing a resized target too early).
	rd.free_rid(red)
	for i in 6:
		await process_frame
	var c1: Color = await _center()
	print("  after the RD texture was freed: ", c1)
	_check(c1.r > 0.9 and c1.g > 0.9 and c1.b > 0.9, "still drawn, with the default (white) texture")
	# Rebinding a new RD texture brings it back.
	var green := _rd_tex(rd, Color(0, 1, 0))
	t2.texture_rd_rid = green
	for i in 4:
		await process_frame
	var c2: Color = await _center()
	print("  rebound to green: ", c2)
	_check(c2.g > 0.9 and c2.r < 0.1, "rebound texture used")
	mat.set_shader_parameter("tex", null)
	t2.texture_rd_rid = RID()
	rd.free_rid(green)
	print("freed_rd_texture_check ", "ok" if fails.is_empty() else "FAILED")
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
