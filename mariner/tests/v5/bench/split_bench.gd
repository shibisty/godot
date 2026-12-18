extends SceneTree
# V5-T3 bench: the frame time of many small stones on the ground, drawn by the GPU (meshes) and split between the GPU
# and the software raster (MultiMesh.software_raster with camera culling).
#   godot --path engine/tests/v5 --resolution 1920x1080 -s bench/split_bench.gd [-- count=100000 tris=200 frames=300 shadow_cull=1]
# Prints per mode the mean GPU and CPU time of the viewport (ms) over the frames after a warm-up, and the software
# raster's triangles and pixels. Modes: gpu (software_raster off), split (on), then gpu again (drift check).
# V5a: shadow_cull=1 - the stones are culled per shadow pass (indirect_shadow_culling), so that in split mode the
# instances at most 32 texels across in a cascade go to the software raster there too (else all shadows by the GPU).

var count := 100000
var tris := 200 # About this many triangles per stone (a low poly sphere).
var frames := 300
var radius := 120.0 # Metres around the camera.
var shadow_cull := 0

func _arg(name: String, default: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return int(a.get_slice("=", 1))
	return default

const SHADER := """
shader_type spatial;
render_mode visibility_resolve;
void fragment() {
	// A stone material as Terra would write it: triplanar-like noise from the world position (no varyings).
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float g = fract(sin(dot(floor(wp * 40.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	ALBEDO = COLOR.rgb * mix(0.35, 0.6, g) * mix(0.9, 1.0, n.y);
	ROUGHNESS = 0.8;
}
"""

func _stone_mesh() -> ArrayMesh:
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 0.7
	# radial * rings * 2 triangles.
	var rings := maxi(2, int(round(sqrt(float(tris) / 4.0))))
	s.rings = rings
	s.radial_segments = maxi(3, tris / (2 * rings))
	var arrays := s.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	for v in verts:
		colors.append(Color(0.75 + v.x * 0.2, 0.72 + v.y * 0.2, 0.68 + v.z * 0.2))
	arrays[Mesh.ARRAY_COLOR] = colors
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var sh := Shader.new()
	sh.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	am.surface_set_material(0, m)
	return am

func _initialize() -> void:
	count = _arg("count", count)
	tris = _arg("tris", tris)
	frames = _arg("frames", frames)
	shadow_cull = _arg("shadow_cull", shadow_cull)
	_run.call_deferred()

func _measure(vp: RID, n: int) -> Vector2:
	var gpu := 0.0
	var cpu := 0.0
	var warm := mini(60, n / 3)
	for i in n:
		await process_frame
		if i >= warm:
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	return Vector2(gpu, cpu) / float(n - warm)

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.65, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.42, 0.48)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	var comp := Compositor.new()
	var rb = load("res://bench/stats.gd").new()
	comp.compositor_effects = [rb]
	we.compositor = comp
	root.add_child(we)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.5, radius * 2.5)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.37, 0.28)
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.05
	cam.far = 500.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.7, 0), Vector3(0, 0.6, -20))
	cam.current = true

	# Stones 2-30 cm, denser near the camera (as a ground cover), all around it.
	var mesh := _stone_mesh()
	var mm := RenderingServer.multimesh_create()
	RenderingServer.multimesh_allocate_data(mm, count, RenderingServer.MULTIMESH_TRANSFORM_3D, true, false, true)
	RenderingServer.multimesh_set_mesh(mm, mesh.get_rid())
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var buf := PackedFloat32Array()
	buf.resize(count * 16)
	for i in count:
		var r := radius * sqrt(rng.randf())
		var a := rng.randf() * TAU
		var size := lerpf(0.02, 0.3, pow(rng.randf(), 3.0)) / 0.5
		var b := Basis.from_euler(Vector3(rng.randf() * 0.6, rng.randf() * TAU, rng.randf() * 0.6)).scaled(Vector3(size, size * rng.randf_range(0.5, 0.9), size * rng.randf_range(0.7, 1.2)))
		var p := Vector3(cos(a) * r, size * 0.15, sin(a) * r)
		var o := i * 16
		var vals := [b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z]
		for k in 12:
			buf[o + k] = vals[k]
		var c := Color.from_hsv(0.08 + rng.randf() * 0.05, rng.randf_range(0.05, 0.25), rng.randf_range(0.8, 1.0))
		buf[o + 12] = c.r
		buf[o + 13] = c.g
		buf[o + 14] = c.b
		buf[o + 15] = 1.0
	RenderingServer.multimesh_set_buffer(mm, buf)
	RenderingServer.multimesh_set_visible_instances(mm, count)
	RenderingServer.multimesh_set_indirect_view_culling(mm, true)
	RenderingServer.multimesh_set_indirect_shadow_culling(mm, shadow_cull != 0)
	var inst := RenderingServer.instance_create2(mm, root.find_world_3d().scenario)
	RenderingServer.instance_set_extra_visibility_margin(inst, 1.0)

	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	print("split_bench: %d stones, %d triangles each, %s, %d frames per mode, shadow culling %s" % [count, mesh.get_faces().size() / 3, str(root.get_visible_rect().size), frames, "on" if shadow_cull != 0 else "off"])
	var results := {}
	for mode in ["gpu", "split", "gpu"]:
		RenderingServer.multimesh_set_software_raster(mm, mode == "split")
		var t: Vector2 = await _measure(vp, frames)
		rb.want = true
		rb.stats = PackedByteArray()
		rb.shadow_stats = PackedByteArray()
		for i in 3:
			await process_frame
		var line := "  %-6s GPU %.3f ms, CPU %.3f ms" % [mode, t.x, t.y]
		if mode == "split" and rb.stats.size() >= 16:
			line += "; software raster: %d triangles, %d pixels, %d too large" % [rb.stats.decode_u32(0), rb.stats.decode_u32(4), rb.stats.decode_u32(8)]
			if rb.shadow_stats.size() >= 16:
				line += "; in shadows: %d triangles, %d texels" % [rb.shadow_stats.decode_u32(0), rb.shadow_stats.decode_u32(4)]
		print(line)
		results[mode] = t
	if OS.get_cmdline_user_args().has("shot"):
		root.get_texture().get_image().save_png("user://split_bench.png")
	print("split_bench done: GPU %.3f ms -> %.3f ms" % [results["gpu"].x, results["split"].x])
	RenderingServer.free_rid(inst)
	RenderingServer.free_rid(mm)
	quit()
