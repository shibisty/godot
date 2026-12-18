extends SceneTree
# V5-T3: an indirect multimesh culled for the camera (multimesh_set_indirect_view_culling) with software_raster splits
# by size on screen: instances at most 32 pixels across go to the software raster (+ visibility_resolve), the others
# are drawn by the GPU.
#   godot --path . --rendering-driver vulkan -s sw_split.gd     -> "sw_split_check ok"
# Stones from 1.5 m to 60 m from the camera, three viewports with the same lit scene:
#   gpu   - software_raster off (the reference);
#   split - software_raster on, view culling on: the picture matches the reference, the software raster drew fewer
#           triangles than with all instances (the near ones went to the GPU) and some;
#   all   - software_raster on, view culling off: every instance in the software raster (T2): the big near stones
#           lose their triangles larger than 32 pixels.

const W := 256
const H := 160
const COUNT := 600

var fails := PackedStringArray()

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

const SHADER := """
shader_type spatial;
render_mode visibility_resolve;
void fragment() {
	vec2 cell = floor(UV * vec2(8.0, 4.0));
	float k = mod(cell.x + cell.y, 2.0);
	ALBEDO = COLOR.rgb * mix(0.35, 0.9, k);
	ROUGHNESS = 0.6;
}
"""

func _stone_mesh() -> ArrayMesh:
	var s := SphereMesh.new()
	s.radius = 0.12
	s.height = 0.2
	s.radial_segments = 10
	s.rings = 5
	var arrays := s.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	for v in verts:
		colors.append(Color(0.6 + v.x * 2.0, 0.6 + v.y * 2.0, 0.6 + v.z * 2.0))
	arrays[Mesh.ARRAY_COLOR] = colors
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var sh := Shader.new()
	sh.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	am.surface_set_material(0, m)
	return am

var mesh: ArrayMesh
const FRAMES := 24

func _viewport(software: bool, culling: bool) -> Array:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.4, 0.6)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.38, 0.45)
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
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.4, 0.3)
	ground.material_override = gm
	vp.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 40, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.05
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.2, 1.0), Vector3(0, 0, -10))
	cam.current = true

	# The indirect multimesh (instances written by the CPU here; a GPU generator in Terra).
	var mm := RenderingServer.multimesh_create()
	RenderingServer.multimesh_allocate_data(mm, COUNT, RenderingServer.MULTIMESH_TRANSFORM_3D, true, false, true)
	RenderingServer.multimesh_set_mesh(mm, mesh.get_rid())
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var buf := PackedFloat32Array()
	for i in COUNT:
		var near := i < 8 # Big stones near the camera: triangles larger than the software raster draws.
		var dist := rng.randf_range(3.0, 6.0) if near else lerpf(1.5, 60.0, pow(rng.randf(), 1.5))
		var x := rng.randf_range(-0.6, 0.6) * dist
		if near: # To the sides, the far field stays in view.
			x = (1.0 if i % 2 == 0 else -1.0) * rng.randf_range(0.45, 0.8) * dist
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3.ONE * (rng.randf_range(12.0, 18.0) if near else rng.randf_range(0.6, 2.5)))
		var p := Vector3(x, rng.randf_range(-0.05, 0.1), -dist)
		buf.append_array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z])
		var c := Color.from_hsv(rng.randf(), 0.4, 1.0)
		buf.append_array([c.r, c.g, c.b, 1.0])
	RenderingServer.multimesh_set_buffer(mm, buf)
	RenderingServer.multimesh_set_visible_instances(mm, COUNT)
	RenderingServer.multimesh_set_indirect_view_culling(mm, culling)
	RenderingServer.multimesh_set_software_raster(mm, software)
	var inst := RenderingServer.instance_create2(mm, vp.find_world_3d().scenario)
	RenderingServer.instance_set_extra_visibility_margin(inst, 2.0)
	return [vp, rb, mm, inst]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	mesh = _stone_mesh()
	var gpu: Array = _viewport(false, true)
	var split: Array = _viewport(true, true)
	var all: Array = _viewport(true, false)
	for i in 10:
		await process_frame
	# Every one of FRAMES consecutive frames is checked: a fault that shows only in some frames (V5-B) fails the
	# scene every run, not now and then. The worst frame is reported.
	var differ := 0
	var differ_all := W * H
	var bad := 0
	var first_bad := -1
	for f in FRAMES:
		await RenderingServer.frame_post_draw
		var ref: Image
		var img: Image
		var img_all: Image
		if f == 0:
			ref = _mshot((gpu[0] as SubViewport))
			img = _mshot((split[0] as SubViewport))
			img_all = _mshot((all[0] as SubViewport))
			if OS.get_cmdline_user_args().has("save"):
				ref.save_png("user://split_gpu.png")
				img.save_png("user://split_split.png")
				img_all.save_png("user://split_all.png")
		else:
			ref = (gpu[0] as SubViewport).get_texture().get_image()
			img = (split[0] as SubViewport).get_texture().get_image()
			img_all = (all[0] as SubViewport).get_texture().get_image()
		var d := 0
		var d_all := 0
		for y in H:
			for x in W:
				var a := ref.get_pixel(x, y)
				var b := img.get_pixel(x, y)
				var c := img_all.get_pixel(x, y)
				if maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), absf(a.b - b.b)) > 0.035:
					d += 1
				if maxf(maxf(absf(a.r - c.r), absf(a.g - c.g)), absf(a.b - c.b)) > 0.035:
					d_all += 1
		differ = maxi(differ, d)
		differ_all = mini(differ_all, d_all)
		if float(d) / (W * H) > 0.01:
			bad += 1
			if first_bad < 0:
				first_bad = f
		await process_frame
	print("  frames: %d, split differs from the GPU in %d (first %d)" % [FRAMES, bad, first_bad])
	var tri_split: int = split[1].stats.decode_u32(0) if split[1].stats.size() >= 16 else -1
	var tri_all: int = all[1].stats.decode_u32(0) if all[1].stats.size() >= 16 else -1
	var large_all: int = all[1].stats.decode_u32(8) if all[1].stats.size() >= 16 else -1
	print("  split vs GPU: at most %d of %d pixels differ; all-software vs GPU: at least %d" % [differ, W * H, differ_all])
	print("  software raster triangles: split %d, all %d (too large there: %d)" % [tri_split, tri_all, large_all])
	_check(bad == 0, "split: the picture matches the GPU's in every frame (%d of %d frames differ, worst %d pixels)" % [bad, FRAMES, differ])
	_check(tri_split > 0, "split: the software raster drew the far stones")
	_check(tri_split < tri_all, "split: the near stones went to the GPU (%d < %d triangles)" % [tri_split, tri_all])
	_check(large_all > 0 and differ_all > differ * 4, "all software: the big near stones are lost (%d too large, %d pixels differ)" % [large_all, differ_all])
	var large_split: int = split[1].stats.decode_u32(8) if split[1].stats.size() >= 16 else -1
	_check(large_split == 0, "split: no triangle too large for the software raster (%d)" % large_split)
	for v in [gpu, split, all]:
		RenderingServer.free_rid(v[3])
		RenderingServer.free_rid(v[2])
	if fails.is_empty():
		print("sw_split_check ok")
	else:
		print("sw_split_check FAILED: ", ", ".join(fails))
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
