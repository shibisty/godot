extends SceneTree
# Diagnostics of v5/sw_resolve on the PC (4.8 trial): drawn pixels of every view (hardware / software) and the pipeline
#   compilations for 40 frames. From mariner\tests\v5:  ..\..\..\bin\godot.windows.editor.x86_64.console.exe --path . -s bench/sw_resolve_diag.gd
# The same stones (low poly spheres with vertex colours, instance colours, partly sunk into a ground plane) drawn by
# the GPU and by the software raster + resolve, with the same shader (the resolve one adds the render mode):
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
	var modes := "unshaded" if mode < 4 and not shaded else "cull_back"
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
	if probe and software:
		var effect: CompositorEffect = load("res://bench/sw_probe_effect.gd").new()
		effect.set("tag", ["normal", "tangent", "uv", "color", "lit"][mode])
		var comp := Compositor.new()
		comp.compositor_effects = [effect]
		we.compositor = comp
	vp.add_child(we)
	# The lit view: two multimeshes (left and right; objects 1 and 2 of the software raster).
	var parts := [Vector2(-4.0, 4.0)] if mode < 4 and not two else [Vector2(-4.0, 0.0), Vector2(0.0, 4.0)]
	for k in parts.size():
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = _stones(software, _material(software, mode), 11 + k, parts[k])
		mmi.extra_cull_margin = 1.0
		vp.add_child(mmi)
	if mode == 4 or ground_on:
		var ground := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(40, 40)
		ground.mesh = pm
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.45, 0.4, 0.3)
		ground.material_override = gm
		vp.add_child(ground)
	if mode == 4 or sun_on:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-35, 40, 0)
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 30.0
		vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.1
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.3, 1.6, 0.8), Vector3(0, 0, -6))
	cam.current = true
	return vp

func _compare(a: Image, b: Image, what: String, max_differ: float) -> void:
	# Pixels where either picture is not the background; the share of them that differ (> 0.035 in a channel).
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
	var frac := float(differ) / maxi(drawn, 1)
	print("  %s: %d of %d drawn pixels differ (%.4f)" % [what, differ, drawn, frac])
	_check(drawn > W * H / 20, "%s: the stones are on screen (%d pixels)" % [what, drawn])
	_check(frac <= max_differ, "%s: %.4f of the drawn pixels differ (at most %.3f)" % [what, frac, max_differ])

func _initialize() -> void:
	_run.call_deferred()

func _drawn(img: Image) -> int:
	var bg := img.get_pixel(0, 0)
	var n := 0
	for y in range(0, H, 2):
		for x in range(0, W, 2):
			var c := img.get_pixel(x, y)
			if absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b) > 0.05:
				n += 1
	return n

var shaded := false # Diagnostics: every view with a shaded (not unshaded) material.
var two := false # Diagnostics: every view with two multimeshes (left and right), as the lit view.
var ground_on := false # Diagnostics: a ground plane in every view.
var sun_on := false # Diagnostics: a sun with shadows in every view.
var probe := false # Diagnostics: bench/sw_probe_effect.gd on the software views (their visibility buffer, per frame).

func _empty_viewport() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.current = true

func _run() -> void:
	# Args after --: only=<normal|tangent|uv|color|lit>[,...] - just these views; sw - software views only (no hardware twin).
	var names := ["normal", "tangent", "uv", "color", "lit"]
	var modes := [0, 1, 2, 3, 4]
	var with_hw := true
	var hw_after := false
	var empty_after := false
	var empty_before := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("only="):
			modes = []
			for nm in arg.substr(5).split(","):
				if names.has(nm):
					modes.append(names.find(nm))
		elif arg == "sw":
			with_hw = false
		elif arg == "hw_after":
			hw_after = true # The hardware twins are created (and rendered) after the software views.
		elif arg == "shaded":
			shaded = true
		elif arg == "probe":
			probe = true
		elif arg == "two":
			two = true
		elif arg == "ground":
			ground_on = true
		elif arg == "sun":
			sun_on = true
		elif arg == "empty_before":
			empty_before = true # One viewport before them: background, camera, nothing else.
		elif arg == "empty_after":
			empty_after = true # One more viewport after them: background, camera, nothing else.
	print("diag: views %s, hardware twins %s%s%s, shaded %s, two %s, ground %s, sun %s, depth prepass %s, MARINER_SW_DEBUG=%s" % [modes.map(func(m): return names[m]), with_hw, " (after)" if hw_after else "", (", empty viewport after" if empty_after else "") + (", empty viewport before" if empty_before else ""), shaded, two, ground_on, sun_on, ProjectSettings.get_setting("rendering/driver/depth_prepass/enable"), OS.get_environment("MARINER_SW_DEBUG")])
	var pairs := {}
	for mode in modes:
		pairs[mode] = [null, null]
	if empty_before:
		_empty_viewport()
	for mode in modes:
		if with_hw and not hw_after:
			pairs[mode][0] = _viewport(false, mode)
		pairs[mode][1] = _viewport(true, mode)
	if with_hw and hw_after:
		for mode in modes:
			pairs[mode][0] = _viewport(false, mode)
	if empty_after:
		_empty_viewport()
	for f in 40:
		await RenderingServer.frame_post_draw
		var line := "frame %2d (drawn %d) pipe(c/s/d)=%d/%d/%d:" % [f, Engine.get_frames_drawn(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)]
		for mode in modes:
			var hw: int = _drawn(pairs[mode][0].get_texture().get_image()) if pairs[mode][0] else -1
			line += " %s %d/%d" % [names[mode], hw, _drawn(pairs[mode][1].get_texture().get_image())]
		print(line)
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
