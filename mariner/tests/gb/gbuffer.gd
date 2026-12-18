extends SceneTree
# GB1: the thin G-buffer from the depth prepass (CompositorEffect.needs_gbuffer, Forward+).
#   godot --path . --rendering-driver vulkan -s gbuffer.gd [--rendering-method mobile] [-- msaa]   -> "gbuffer_check ok"
# Two boxes fill the left and the right of the view, the sky the middle:
#   left  - StandardMaterial3D, albedo (0.8, 0.25, 0.1), surface_class 7;
#   right - a shader material, ALBEDO (0.1, 0.5, 0.9), SURFACE_CLASS = 200.
# A compositor effect after the prepass reads forward_clustered/gbuffer:
# 1. no effect asks for it - no texture (nothing is written);
# 2. asked for: rgb * rgb is the albedo, a * 255 the surface class; the sky is 0;
# 3. with 3D MSAA (-- msaa) the same inside the boxes (resolved by averaging).
# Mobile / Compatibility: no thin G-buffer - the scene reports it and passes.

var fails := PackedStringArray()
var vp: SubViewport
var probe: GBufferProbe
var msaa := false

class GBufferProbe extends CompositorEffect:
	var has_gbuffer := false
	var gbuffer := RID()
	var size := Vector2i()
	func _init() -> void:
		effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_OPAQUE
	func _render_callback(_type: int, render_data: RenderData) -> void:
		var rb: RenderSceneBuffersRD = render_data.get_render_scene_buffers()
		has_gbuffer = rb.has_texture("forward_clustered", "gbuffer")
		gbuffer = rb.get_texture("forward_clustered", "gbuffer") if has_gbuffer else RID()
		size = rb.get_internal_size()

func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		fails.append(what)
		print("  FAIL ", what)

func _initialize() -> void:
	msaa = "msaa" in OS.get_cmdline_user_args()
	vp = SubViewport.new()
	vp.size = Vector2i(120, 60)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if msaa:
		vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	var left := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3, 6, 1)
	left.mesh = bm
	left.position = Vector3(-3.4, 0, -4)
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.8, 0.25, 0.1).linear_to_srgb()
	lm.surface_class = 7
	left.material_override = lm
	vp.add_child(left)
	var right := MeshInstance3D.new()
	right.mesh = bm
	right.position = Vector3(3.4, 0, -4)
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nvoid fragment() {\n\tALBEDO = vec3(0.1, 0.5, 0.9);\n\tSURFACE_CLASS = 200;\n}\n"
	var rm := ShaderMaterial.new()
	rm.shader = sh
	right.material_override = rm
	vp.add_child(right)
	probe = GBufferProbe.new()
	probe.needs_gbuffer = false
	var comp := Compositor.new()
	comp.compositor_effects = [probe]
	cam.compositor = comp
	_run.call_deferred()

func _texel(bytes: PackedByteArray, w: int, x: int, y: int) -> Color:
	var i := (y * w + x) * 4
	return Color(bytes[i] / 255.0, bytes[i + 1] / 255.0, bytes[i + 2] / 255.0, bytes[i + 3] / 255.0)

func _albedo(c: Color) -> Vector3:
	return Vector3(c.r * c.r, c.g * c.g, c.b * c.b)

func _run() -> void:
	var method := RenderingServer.get_current_rendering_method()
	print("gbuffer: renderer ", method, ", msaa ", msaa)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	if method != "forward_plus":
		_check(not probe.has_gbuffer, "%s: no thin G-buffer" % method)
		_finish()
		return
	_check(not probe.has_gbuffer, "nobody asks: no G-buffer texture")
	probe.needs_gbuffer = true
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	_check(probe.has_gbuffer and probe.gbuffer.is_valid(), "asked for: the G-buffer texture")
	if not probe.gbuffer.is_valid():
		_finish()
		return
	var rd := RenderingServer.get_rendering_device()
	var fmt := rd.texture_get_format(probe.gbuffer)
	_check(fmt.format == RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, "RGBA8")
	var bytes := rd.texture_get_data(probe.gbuffer, 0)
	var w := probe.size.x
	var h := probe.size.y
	var lc := _texel(bytes, w, w / 8, h / 2)
	var mc := _texel(bytes, w, w / 2, h / 2)
	var rc := _texel(bytes, w, w - w / 8, h / 2)
	print("gbuffer: left %s, sky %s, right %s" % [lc, mc, rc])
	var la := _albedo(lc)
	var ra := _albedo(rc)
	print("gbuffer: albedo left %s right %s; class left %d right %d" % [la, ra, roundi(lc.a * 255.0), roundi(rc.a * 255.0)])
	_check(la.distance_to(Vector3(0.8, 0.25, 0.1)) < 0.03, "left: the albedo (StandardMaterial3D)")
	_check(roundi(lc.a * 255.0) == 7, "left: surface_class 7")
	_check(ra.distance_to(Vector3(0.1, 0.5, 0.9)) < 0.03, "right: the albedo (shader)")
	_check(roundi(rc.a * 255.0) == 200, "right: SURFACE_CLASS 200")
	_check(mc == Color(0, 0, 0, 0), "the sky: cleared")
	# Every texel of a box has its class (the edges too, without MSAA).
	var wrong := 0
	var covered := 0
	for y in h:
		for x in w:
			var c := _texel(bytes, w, x, y)
			if c.a == 0.0:
				continue
			covered += 1
			var k := roundi(c.a * 255.0)
			if k != 7 and k != 200:
				wrong += 1
	print("gbuffer: %d texels with a class, %d not 7 or 200" % [covered, wrong])
	_check(covered > w * h / 3, "the boxes cover the sides")
	if msaa:
		_check(wrong < covered / 10, "MSAA: the classes are exact away from the edges")
	else:
		_check(wrong == 0, "every covered texel has its class")
	_finish()

func _finish() -> void:
	_mshot(vp) # The last frame, for the feature table (MARINER_SHOTS).
	print("gbuffer_check ", "ok" if fails.is_empty() else "FAIL " + ", ".join(fails))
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
