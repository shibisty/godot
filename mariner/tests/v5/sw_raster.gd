extends SceneTree
# V5-T1: the software rasterizer (MultiMesh.software_raster) against the GPU's rasterizer.
#   godot --path . --rendering-driver vulkan -s sw_raster.gd     -> "sw_raster_check ok"
# The same multimesh of small stones (low poly spheres, random sizes and rotations, overlapping) in two viewports:
# drawn by the GPU with each instance's id as its color, and by the software rasterizer into the visibility buffer.
# Per pixel, the instance seen must be the same (coverage and the depth test); the software rasterized multimesh is
# not drawn by the GPU; the stats count the triangles.

const W := 256
const H := 160
var COUNT := 400

var fails := PackedStringArray()

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _stones(software: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var s := SphereMesh.new()
	s.radius = 0.12
	s.height = 0.2
	s.radial_segments = 8
	s.rings = 4
	mm.mesh = s
	mm.instance_count = COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in COUNT:
		var spread := 1.0 if COUNT <= 400 else 6.0
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3.ONE * rng.randf_range(0.5, 2.0))
		var p := Vector3(rng.randf_range(-4.0, 4.0) * spread, rng.randf_range(0.0, 0.3), rng.randf_range(-14.0, -3.0) * spread)
		mm.set_instance_transform(i, Transform3D(b, p))
	mm.software_raster = software
	return mm

func _viewport(software: bool) -> Array:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	var rb: CompositorEffect = null
	if software:
		var comp := Compositor.new()
		rb = load("res://lib/readback.gd").new()
		comp.compositor_effects = [rb]
		we.compositor = comp
	vp.add_child(we)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _stones(software)
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	# The instance id + 1 in three base-8 digits, as an sRGB color that survives the output conversion.
	sh.code = """shader_type spatial;
render_mode unshaded;
float to_linear(float c) { return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4); }
varying flat int id;
void vertex() { id = INSTANCE_ID + 1; }
void fragment() {
	ALBEDO = vec3(to_linear(float(id % 8) / 7.0), to_linear(float((id / 8) % 8) / 7.0), to_linear(float((id / 64) % 8) / 7.0));
}"""
	mat.shader = sh
	mmi.material_override = mat
	vp.add_child(mmi)
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.look_at_from_position(Vector3(0, 1.6, 1.0), Vector3(0, 0, -8))
	vp.add_child(cam)
	cam.current = true
	return [vp, rb]

func _initialize() -> void:
	if OS.get_cmdline_user_args().has("100k"):
		COUNT = 100000 # The color code holds the id modulo 512: ids are compared modulo 512.
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _run() -> void:
	var hw: Array = _viewport(false)
	var sw: Array = _viewport(true)
	await _frames(8)
	var hw_img: Image = _mshot((hw[0] as SubViewport))
	var sw_img: Image = _mshot((sw[0] as SubViewport))
	var rb = sw[1]
	_check(rb.depth.size() == W * H * 4 and rb.payload.size() == W * H * 16, "visibility buffer read back (%d, %d bytes)" % [rb.depth.size(), rb.payload.size()])
	if fails.is_empty():
		var covered_hw := 0
		var covered_sw := 0
		var same := 0
		var union := 0
		var drawn_by_gpu := 0
		for y in H:
			for x in W:
				var c := hw_img.get_pixel(x, y)
				var hid := int(round(c.r * 7.0)) + int(round(c.g * 7.0)) * 8 + int(round(c.b * 7.0)) * 64 - 1
				var o := (y * W + x)
				var d: int = rb.depth.decode_u32(o * 4)
				var sid: int = (rb.payload.decode_u32(o * 16) & 0xFFFFFF) if d != 0 else -1
				if hid >= 0:
					covered_hw += 1
				if sid >= 0:
					covered_sw += 1
				if hid >= 0 or sid >= 0:
					union += 1
					if hid == sid or (COUNT > 511 and hid >= 0 and sid >= 0 and hid == (sid + 1) % 512 - 1):
						same += 1
				var s := sw_img.get_pixel(x, y)
				if s.r + s.g + s.b > 0.02:
					drawn_by_gpu += 1
		var match_ratio: float = float(same) / max(1, union)
		var tri: int = rb.stats.decode_u32(0)
		var px: int = rb.stats.decode_u32(4)
		var large: int = rb.stats.decode_u32(8)
		var near: int = rb.stats.decode_u32(12)
		print("  covered: GPU %d px, software %d px; same instance %d of %d (%.4f)" % [covered_hw, covered_sw, same, union, match_ratio])
		print("  stats: %d triangles, %d pixels, %d too large, %d crossing the near plane; GPU-drawn pixels in the software viewport: %d" % [tri, px, large, near, drawn_by_gpu])
		_check(covered_hw > 1500, "the stones cover the view (%d px)" % covered_hw)
		_check(abs(covered_sw - covered_hw) < covered_hw * 0.05, "the same coverage (%d vs %d)" % [covered_sw, covered_hw])
		_check(match_ratio > 0.95, "the same instance per pixel (%.4f)" % match_ratio)
		_check(drawn_by_gpu == 0, "the software rasterized multimesh is not drawn by the GPU (%d px)" % drawn_by_gpu)
		_check(tri > 0 and large == 0 and near == 0, "stats (%d triangles, %d too large, %d near)" % [tri, large, near])
	print("sw_raster_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
