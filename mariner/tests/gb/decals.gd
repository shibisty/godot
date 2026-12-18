extends SceneTree
# GB2 / GB3: surface decals (render_mode surface_decal, Forward+) - the decal buffer and the opaque pass.
#   godot --path . --rendering-driver vulkan -s decals.gd [--rendering-method mobile] [-- msaa]   -> "decals_check ok"
# A camera looks straight down at a floor of two halves: left surface_class 3 ("mud"), right 9 ("metal"), both gray.
# A sun from +z, low (25 degrees). A decal box across both halves (x -3..3, z -1..1) makes a groove along x:
#   on mud: DECAL_HEIGHT -0.15 * dip, DECAL_WETNESS dip, ALBEDO dark brown by ALPHA 0.6 * dip;
#   on metal: DECAL_ROUGHNESS -0.6 * dip only.
# A second, smaller decal adds a constant -0.02 m in the middle (overlapping heights add up).
# Checks (a compositor effect reads the decal buffer after the opaque pass):
# 1. the buffer: mud center height -0.17 (both decals), wetness 1; metal center height 0 and roughness -0.6; outside 0;
# 2. the picture: the groove on mud is darker than the same place without decals (albedo, wetness);
# 3. the slopes turn the light: the groove's side facing the sun is brighter than the side away from it (equal without);
# 4. Mobile / Compatibility: the boxes are not drawn (the picture is the same as without them).

var fails := PackedStringArray()
var vp: SubViewport
var probe: DecalProbe
var decals: Array[MeshInstance3D] = []

class DecalProbe extends CompositorEffect:
	var buf0 := RID()
	var size := Vector2i()
	func _init() -> void:
		effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_OPAQUE
	func _render_callback(_type: int, render_data: RenderData) -> void:
		var rb: RenderSceneBuffersRD = render_data.get_render_scene_buffers()
		buf0 = rb.get_texture("forward_clustered", "surface_decals_0") if rb.has_texture("forward_clustered", "surface_decals_0") else RID()
		size = rb.get_internal_size()

func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		fails.append(what)
		print("  FAIL ", what)

func _floor(x: float, cls: int) -> void:
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4, 8)
	m.mesh = pm
	m.position = Vector3(x, 0, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.5, 0.5)
	mat.roughness = 0.8
	mat.surface_class = cls
	m.material_override = mat
	vp.add_child(m)

func _decal(code: String, pos: Vector3, scl: Vector3) -> void:
	var d := MeshInstance3D.new()
	var bm := BoxMesh.new()
	d.mesh = bm
	d.position = pos
	d.scale = scl
	var sh := Shader.new()
	sh.code = code
	var mat := ShaderMaterial.new()
	mat.shader = sh
	d.material_override = mat
	vp.add_child(d)
	decals.append(d)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(160, 90)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if "msaa" in OS.get_cmdline_user_args():
		vp.msaa_3d = Viewport.MSAA_4X # The decal buffer reads the resolved depth and G-buffer.
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 6, 0)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	cam.fov = 70
	vp.add_child(cam)
	cam.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.15, 0.15, 0.15)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-25, 0, 0) # Shines towards -z: comes from +z.
	sun.light_energy = 2.0
	vp.add_child(sun)
	_floor(-2.0, 3)
	_floor(2.0, 9)
	_decal("""shader_type spatial;
render_mode surface_decal;
void fragment() {
	float dip = 1.0 - smoothstep(0.0, 1.0, abs(DECAL_POSITION.z * 2.0));
	if (DECAL_SURFACE_CLASS == 3) {
		DECAL_HEIGHT = -0.15 * dip;
		DECAL_WETNESS = dip;
		ALBEDO = vec3(0.12, 0.08, 0.05);
		ALPHA = 0.6 * dip;
	} else if (DECAL_SURFACE_CLASS == 9) {
		DECAL_ROUGHNESS = -0.6 * dip;
		ALPHA = 0.0;
	}
}
""", Vector3(0, 0, 0), Vector3(6, 1, 2))
	_decal("""shader_type spatial;
render_mode surface_decal;
void fragment() {
	DECAL_HEIGHT = DECAL_SURFACE_CLASS == 3 ? -0.02 : 0.0;
	ALPHA = 0.0;
}
""", Vector3(-2, 0, 0), Vector3(0.5, 1, 0.5))
	probe = DecalProbe.new()
	var comp := Compositor.new()
	comp.compositor_effects = [probe]
	cam.compositor = comp
	_run.call_deferred()

func _frames() -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw

func _px(img: Image, x: int, y: int) -> float:
	var c := img.get_pixel(x, y)
	return (c.r + c.g + c.b) / 3.0

func _world_to_px(p: Vector3) -> Vector2i:
	var cam: Camera3D = vp.get_camera_3d()
	var s := cam.unproject_position(p)
	return Vector2i(int(s.x), int(s.y))

func _run() -> void:
	var method := RenderingServer.get_current_rendering_method()
	print("decals: renderer ", method, ", msaa ", vp.msaa_3d != Viewport.MSAA_DISABLED)
	await _frames()
	var with_img := _mshot(vp)
	for d in decals:
		d.visible = false
	await _frames()
	var without_img := _mshot(vp)
	for d in decals:
		d.visible = true
	await _frames()

	var mud_c := _world_to_px(Vector3(-2, 0, 0))
	var metal_c := _world_to_px(Vector3(2, 0, 0))
	var mud_far := _world_to_px(Vector3(-2, 0, -0.45)) # The groove's side facing +z: away from... (see below)
	var mud_near := _world_to_px(Vector3(-2, 0, 0.45))
	var outside := _world_to_px(Vector3(-2, 0, 2.5))
	if method != "forward_plus":
		var diff := 0.0
		for y in with_img.get_height():
			for x in with_img.get_width():
				diff = maxf(diff, absf(_px(with_img, x, y) - _px(without_img, x, y)))
		print("decals: the largest difference with and without the boxes %.4f" % diff)
		_check(diff < 0.002, "%s: the decal boxes are not drawn" % method)
		_finish()
		return

	# 1. The decal buffer.
	_check(probe.buf0.is_valid(), "the decal buffer")
	if probe.buf0.is_valid():
		var rd := RenderingServer.get_rendering_device()
		var bytes := rd.texture_get_data(probe.buf0, 0)
		var w := probe.size.x
		var at := func(p: Vector2i) -> Vector4:
			var i := (p.y * w + p.x) * 8
			return Vector4(bytes.decode_half(i), bytes.decode_half(i + 2), bytes.decode_half(i + 4), bytes.decode_half(i + 6))
		var mud: Vector4 = at.call(mud_c)
		var metal: Vector4 = at.call(metal_c)
		var out: Vector4 = at.call(outside)
		print("decals: buffer mud %s, metal %s, outside %s" % [mud, metal, out])
		_check(absf(mud.x + 0.17) < 0.01, "mud: the heights of both decals add up (-0.17 m)")
		_check(absf(mud.y - 1.0) < 0.02, "mud: wet")
		_check(absf(metal.x) < 0.001 and absf(metal.z + 0.6) < 0.02, "metal: no height, roughness -0.6")
		_check(out == Vector4.ZERO, "outside the boxes: nothing")
	# 2. Darker groove on mud.
	var g_with := _px(with_img, mud_c.x, mud_c.y)
	var g_without := _px(without_img, mud_c.x, mud_c.y)
	print("decals: mud center with %.3f without %.3f; metal center with %.3f without %.3f" % [g_with, g_without, _px(with_img, metal_c.x, metal_c.y), _px(without_img, metal_c.x, metal_c.y)])
	_check(g_with < g_without * 0.75, "mud: the groove is darker (albedo, wetness; sRGB values)")
	# 3. The slopes: the sun comes from +z; the groove's side at z < 0 rises towards +z... its normal tilts to +z (to the
	# sun) - brighter; the side at z > 0 tilts to -z - darker. Without decals both are the same.
	var a_with := _px(with_img, mud_far.x, mud_far.y)
	var b_with := _px(with_img, mud_near.x, mud_near.y)
	var a_without := _px(without_img, mud_far.x, mud_far.y)
	var b_without := _px(without_img, mud_near.x, mud_near.y)
	print("decals: the groove's sides z -0.45 / +0.45: with %.3f / %.3f, without %.3f / %.3f" % [a_with, b_with, a_without, b_without])
	_check(absf(a_without - b_without) < 0.01, "without decals the two sides are equal")
	_check(a_with > b_with * 1.15, "the side facing the sun is brighter (the height turns the normal)")
	_finish()

func _finish() -> void:
	print("decals_check ", "ok" if fails.is_empty() else "FAIL " + ", ".join(fails))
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
