extends SceneTree
# DIAGNOSTICS (V5-B, not an e2e scene): a copy of ../sw_resolve.gd counting the debug colours of mariner-4.8-diagB.
# V5-T2: render_mode visibility_resolve - the software rasterized stones shaded by their ordinary material.
#   godot --path . --rendering-driver vulkan -s sw_resolve.gd     -> "sw_resolve_check ok"
# The same stones (low poly spheres with vertex colours, instance colours, partly sunk into a ground plane) drawn by
# the GPU and by the software raster + resolve, with the same shader (the resolve one adds the render mode), in each
# of FRAMES consecutive frames:
#   attrs - unshaded, the attributes as colour (normal, tangent, UV, COLOR): the resolve gives what the vertex stage did;
#   lit   - a sun with shadows, ambient light, fog, two multimeshes: the final picture matches (the ground plane is drawn by the GPU in
#           both: the depth test between the two paths; the stones' shadows are the hardware passes in both).

const W := 256
const H := 160
const COUNT := 300

var fails := PackedStringArray()

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

const SHADER := """
shader_type spatial;
render_mode %s;
uniform int mode = 0;
void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 t = normalize(TANGENT);
	vec2 cell = floor(UV * vec2(8.0, 4.0));
	float k = mod(cell.x + cell.y, 2.0);
	if (mode == 0) {
		ALBEDO = n * 0.5 + 0.5;
	} else if (mode == 1) {
		ALBEDO = t * 0.5 + 0.5;
	} else if (mode == 2) {
		ALBEDO = vec3(fract(UV * vec2(2.0, 1.0)), 0.0);
	} else if (mode == 3) {
		ALBEDO = COLOR.rgb;
	} else {
		ALBEDO = COLOR.rgb * mix(0.35, 0.9, k);
		ROUGHNESS = 0.6;
	}
}
"""

func _material(resolve: bool, mode: int) -> ShaderMaterial:
	var sh := Shader.new()
	var modes := "unshaded" if mode < 4 else "cull_back"
	if resolve:
		modes += ", visibility_resolve"
	sh.code = SHADER % modes
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("mode", mode)
	return m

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
	return am

func _stones(software: bool, material: Material, seed: int, x_range: Vector2) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var mesh := _stone_mesh()
	mesh.surface_set_material(0, material)
	mm.mesh = mesh
	mm.instance_count = COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in COUNT:
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3(rng.randf_range(0.6, 2.0), rng.randf_range(0.4, 1.2), rng.randf_range(0.6, 2.0)))
		var p := Vector3(rng.randf_range(x_range.x, x_range.y), rng.randf_range(-0.05, 0.1), rng.randf_range(-12.0, -2.5))
		mm.set_instance_transform(i, Transform3D(b, p))
		mm.set_instance_color(i, Color.from_hsv(rng.randf(), 0.4, 1.0))
	mm.software_raster = software
	return mm

func _viewport(software: bool, mode: int) -> SubViewport:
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
	if mode == 4:
		env.fog_enabled = true
		env.fog_density = 0.02
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	# The lit view: two multimeshes (left and right; objects 1 and 2 of the software raster).
	var parts := [Vector2(-4.0, 4.0)] if mode < 4 else [Vector2(-4.0, 0.0), Vector2(0.0, 4.0)]
	for k in parts.size():
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = _stones(software, _material(software, mode), 11 + k, parts[k])
		mmi.extra_cull_margin = 1.0
		vp.add_child(mmi)
	if mode == 4:
		var ground := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(40, 40)
		ground.mesh = pm
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.45, 0.4, 0.3)
		ground.material_override = gm
		vp.add_child(ground)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-35, 40, 0)
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 30.0
		vp.add_child(sun)
	if mode < 4:
		# A red cube drawn by the GPU in every view: does the whole view go missing in a bad frame, or only the resolve?
		var cube := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.25, 0.25, 0.25)
		cube.mesh = bm
		var cm := StandardMaterial3D.new()
		cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cm.albedo_color = Color(1, 0, 0)
		cube.material_override = cm
		cube.position = Vector3(-0.55, 1.15, -1.6)
		vp.add_child(cube)
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.1
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.3, 1.6, 0.8), Vector3(0, 0, -6))
	cam.current = true
	return vp

func _measure(a: Image, b: Image) -> Vector2i:
	# Pixels where either picture is not the background (y) and the ones of them that differ (> 0.035 in a channel, x).
	var differ := 0
	var drawn := 0
	var bg := a.get_pixel(0, 0) # The top left corner is the background in every view.
	for y in H:
		for x in W:
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var fa := absf(ca.r - bg.r) + absf(ca.g - bg.g) + absf(ca.b - bg.b) > 0.05
			var fb := absf(cb.r - bg.r) + absf(cb.g - bg.g) + absf(cb.b - bg.b) > 0.05
			if not (fa or fb):
				continue
			drawn += 1
			if maxf(maxf(absf(ca.r - cb.r), absf(ca.g - cb.g)), absf(ca.b - cb.b)) > 0.035:
				differ += 1
	return Vector2i(differ, drawn)

func _initialize() -> void:
	_run.call_deferred()

# Mariner diagnostics V5-B (build of the branch mariner-4.8-diagB): the resolve draw paints why a pixel is not drawn.
#   magenta - the instance has no resolve flag; yellow - its rectangle is empty; cyan - no payload in the 2x2 quad;
#   green (red = the id) - another object's payload. MARINER_VR_DEBUG=1: the resolve draws paint the whole view blue
#   (both passes), =2: only in the colour pass (the prepass draws nothing). Each frame: per view, the pixels of each colour and the shaded ones.
const FRAMES := 40

func _count(img: Image) -> Dictionary:
	var c := {magenta = 0, yellow = 0, cyan = 0, green = 0, blue = 0, red = 0, shaded = 0}
	var bg := img.get_pixel(0, 0)
	for y in H:
		for x in W:
			var p := img.get_pixel(x, y)
			if p.r > 0.98 and p.g < 0.02 and p.b < 0.02:
				c.red += 1 # The GPU's cube.
				continue
			if p.r < 0.02 and p.g < 0.02 and p.b > 0.98:
				c.blue += 1 # Before the background test: with MARINER_VR_DEBUG the corner is blue too.
				continue
			var drawn := absf(p.r - bg.r) + absf(p.g - bg.g) + absf(p.b - bg.b) > 0.05
			if not drawn:
				continue
			if p.r > 0.98 and p.g < 0.02 and p.b > 0.98:
				c.magenta += 1
			elif p.r > 0.98 and p.g > 0.98 and p.b < 0.02:
				c.yellow += 1
			elif p.r < 0.02 and p.g > 0.98 and p.b > 0.98:
				c.cyan += 1
			elif p.g > 0.98 and p.b < 0.02 and p.r < 0.6:
				c.green += 1
			else:
				c.shaded += 1
	return c

func _run() -> void:
	var names := ["normal", "tangent", "uv", "color", "lit"]
	var pairs := []
	for mode in 5:
		pairs.append([_viewport(false, mode), _viewport(true, mode)])
	for i in 8:
		await process_frame
	var bad_frames := 0
	var debug_mode := OS.get_environment("MARINER_VR_DEBUG").to_int()
	print("MARINER_VR_DEBUG=", debug_mode)
	for f in FRAMES:
		await RenderingServer.frame_post_draw
		var line := "frame %02d:" % f
		var bad := false
		for mode in 4:
			var hw := (pairs[mode][0] as SubViewport).get_texture().get_image()
			var sw := (pairs[mode][1] as SubViewport).get_texture().get_image()
			var c := _count(sw)
			var h := _count(hw)
			# Shaded pixels of the software view against the drawn ones of the hardware view; with MARINER_VR_DEBUG=1 or 2
			# the resolve draws are full screen blue: a frame is bad when the blue does not cover the view.
			if (c.shaded < h.shaded * 9 / 10) if debug_mode == 0 else (c.blue < W * H * 9 / 10):
				bad = true
			line += " %s s%d/%d r%d/%d m%d y%d c%d g%d b%d |" % [names[mode], c.shaded, h.shaded, c.red, h.red, c.magenta, c.yellow, c.cyan, c.green, c.blue]
		if bad:
			bad_frames += 1
		print(line, " BAD" if bad else "")
		await process_frame
	print("sw_resolve_colors: %d of %d frames bad" % [bad_frames, FRAMES])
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
