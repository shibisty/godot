extends SceneTree
# G7: tessellation and displacement (BaseMaterial3D.displacement_*, MeshTessellator).
#   godot --path . --rendering-driver vulkan -s displacement.gd [--rendering-method mobile | --rendering-driver opengl3]
#   -> "displacement_check ok"
# A 4 x 4 m plane, tessellated to 5 cm edges, with a round bump of 1 m in its height map (scale 1, midlevel 0).
# 1. Seen edge-on: nothing above the plane without the displacement; the bump's silhouette with it.
# 2. Lit from the side (an omni light at +X, 2.5 m up): the bump's slope facing the light brighter than the one turned away -
#    from the relief's normal; the same with a plane of two triangles (the geometry flat, the shading per pixel); without
#    displacement_normal the two flat-shaded slopes alike.
# 3. The LODs: at a coarse mesh_lod_threshold the plane tessellated with the material keeps the bump (its LODs are made
#    on the displaced shape); tessellated without it, its LODs fold the flat plane and the bump goes with it.
# 4. G7b: the same with a VisualShader (Displace in the vertex shader, HeightNormal in the fragment shader): the
#    bump's silhouette, the slope toward the light brighter.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var mi: MeshInstance3D
var mat: StandardMaterial3D

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _bump_texture(size: int) -> ImageTexture:
	var img := Image.create_empty(size, size, false, Image.FORMAT_RF)
	for y in size:
		for x in size:
			var d := (Vector2(x, y) + Vector2(0.5, 0.5)) / size - Vector2(0.5, 0.5)
			img.set_pixel(x, y, Color(exp(-d.length_squared() / (2.0 * 0.08 * 0.08)), 0, 0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(400, 300)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.02, 0.02, 0.02)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)

	var light := OmniLight3D.new()
	light.position = Vector3(3, 2.5, 0)
	light.omni_range = 12.0
	light.omni_attenuation = 0.0
	light.light_energy = 1.0
	vp.add_child(light)

	mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.5, 0.5)
	mat.roughness = 1.0
	mat.displacement_enabled = true
	mat.displacement_texture = _bump_texture(128)
	mat.displacement_scale = 1.0
	mat.displacement_midlevel = 0.0

	mi = MeshInstance3D.new()
	mi.material_override = mat
	vp.add_child(mi)

	cam = Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _plane(subdivided: bool, lod_material: Material) -> Mesh:
	var pm := PlaneMesh.new()
	pm.size = Vector2(4, 4)
	if not subdivided:
		return pm
	var t := MeshTessellator.new()
	t.target_edge_length = 0.05
	return t.tessellate(pm, lod_material)

func _image() -> Image:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	return _mshot(vp)

func _at(img: Image, p: Vector3) -> float:
	var px := Vector2i(cam.unproject_position(p))
	var s := 0.0
	for y in range(-1, 2):
		for x in range(-1, 2):
			s += img.get_pixelv(px + Vector2i(x, y)).srgb_to_linear().r
	return s / 9.0

# The share of the bump's silhouette rows that are covered (seen edge-on).
func _silhouette(img: Image) -> float:
	var covered := 0
	var total := 0
	for h in [0.3, 0.45, 0.6, 0.75]:
		total += 1
		if _at(img, Vector3(0, h, 0)) > 0.01:
			covered += 1
	return float(covered) / total

func _run() -> void:
	var tessellated := _plane(true, mat)
	print("  tessellated: %d triangles, custom AABB %s" % [tessellated.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3, tessellated.custom_aabb])
	mi.mesh = tessellated

	# 1. Edge-on, unshaded (a clear silhouette).
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 1, 1)
	cam.look_at_from_position(Vector3(0, 0.5, 7), Vector3(0, 0.5, 0))
	mat.displacement_enabled = false
	var off := _silhouette(await _image())
	mat.displacement_enabled = true
	var on := _silhouette(await _image())
	print("  edge-on: bump rows covered without displacement %.2f, with %.2f" % [off, on])
	_check(off == 0.0, "no relief without the displacement")
	_check(on == 1.0, "the bump's silhouette with the displacement")

	# 2. Lit from +X: the slopes.
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.albedo_color = Color(0.5, 0.5, 0.5)
	cam.look_at_from_position(Vector3(0, 4, 3), Vector3(0, 0, 0))
	var slope_lit := Vector3(0.12, 0.0, 0.0)
	var slope_dark := Vector3(-0.12, 0.0, 0.0)
	for case in ["tessellated", "two triangles", "no relief normal"]:
		if case == "two triangles":
			mi.mesh = _plane(false, null)
		elif case == "no relief normal":
			mi.mesh = tessellated
			mat.displacement_normal = false
		var img := await _image()
		# The slopes' points where they are drawn (the displaced height there).
		var h := exp(-0.12 * 0.12 / (2.0 * 0.32 * 0.32)) if case != "two triangles" else 0.0
		var lit := _at(img, slope_lit + Vector3(0, h, 0))
		var dark := _at(img, slope_dark + Vector3(0, h, 0))
		print("  %s: the slope toward the light %.3f, away from it %.3f" % [case, lit, dark])
		if case == "no relief normal":
			_check(lit < dark * 1.6, "without displacement_normal: the slopes shaded alike (flat normal)")
		else:
			_check(lit > dark * 2.0, "%s: the slope toward the light brighter (the relief's normal)" % case)
	mat.displacement_normal = true

	# 3. The LODs at a coarse threshold, edge-on.
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 1, 1)
	cam.look_at_from_position(Vector3(0, 0.5, 7), Vector3(0, 0.5, 0))
	vp.mesh_lod_threshold = 40.0
	mi.mesh = tessellated
	var displaced_lods := _silhouette(await _image())
	mi.mesh = _plane(true, null)
	var flat_lods := _silhouette(await _image())
	vp.mesh_lod_threshold = 1.0
	print("  coarse LODs: bump rows covered with the displaced-shape LODs %.2f, with the flat LODs %.2f" % [displaced_lods, flat_lods])
	_check(displaced_lods >= 0.75, "the LODs made on the displaced shape keep the bump")
	_check(flat_lods < displaced_lods, "the flat plane's LODs lose it")

	# 4. A VisualShader: Displace and HeightNormal.
	var vs := VisualShader.new()
	var vtex := VisualShaderNodeTexture2DParameter.new()
	vtex.parameter_name = "height_v"
	var displace := VisualShaderNodeDisplace.new()
	displace.set_input_port_default_value(2, 1.0)
	vs.add_node(VisualShader.TYPE_VERTEX, vtex, Vector2(), 2)
	vs.add_node(VisualShader.TYPE_VERTEX, displace, Vector2(), 3)
	vs.connect_nodes(VisualShader.TYPE_VERTEX, 2, 0, 3, 0)
	vs.connect_nodes(VisualShader.TYPE_VERTEX, 3, 0, VisualShader.NODE_ID_OUTPUT, 0) # Vertex.
	var ftex := VisualShaderNodeTexture2DParameter.new()
	ftex.parameter_name = "height_f"
	var hn := VisualShaderNodeHeightNormal.new()
	hn.set_input_port_default_value(2, 1.0)
	vs.add_node(VisualShader.TYPE_FRAGMENT, ftex, Vector2(), 2)
	vs.add_node(VisualShader.TYPE_FRAGMENT, hn, Vector2(), 3)
	vs.connect_nodes(VisualShader.TYPE_FRAGMENT, 2, 0, 3, 0)
	var normal_port := -1
	var albedo := VisualShaderNodeColorConstant.new()
	albedo.constant = Color(0.5, 0.5, 0.5)
	vs.add_node(VisualShader.TYPE_FRAGMENT, albedo, Vector2(), 4)
	vs.connect_nodes(VisualShader.TYPE_FRAGMENT, 4, 0, VisualShader.NODE_ID_OUTPUT, 0) # Albedo.
	var rough := VisualShaderNodeFloatConstant.new()
	rough.constant = 1.0
	vs.add_node(VisualShader.TYPE_FRAGMENT, rough, Vector2(), 5)
	vs.connect_nodes(VisualShader.TYPE_FRAGMENT, 5, 0, VisualShader.NODE_ID_OUTPUT, 3) # Roughness.
	normal_port = 8 # Normal (the spatial fragment outputs' order).
	vs.connect_nodes(VisualShader.TYPE_FRAGMENT, 3, 0, VisualShader.NODE_ID_OUTPUT, normal_port)
	var sm := ShaderMaterial.new()
	sm.shader = vs
	sm.set_shader_parameter("height_v", mat.displacement_texture)
	sm.set_shader_parameter("height_f", mat.displacement_texture)
	mi.material_override = sm
	mi.mesh = tessellated
	cam.look_at_from_position(Vector3(0, 4, 3), Vector3(0, 0, 0))
	var img := await _image()
	var h := exp(-0.12 * 0.12 / (2.0 * 0.32 * 0.32))
	var vs_lit := _at(img, slope_lit + Vector3(0, h, 0))
	var vs_dark := _at(img, slope_dark + Vector3(0, h, 0))
	cam.look_at_from_position(Vector3(0, 0.5, 7), Vector3(0, 0.5, 0))
	var vs_on := _silhouette(await _image())
	print("  VisualShader: bump rows covered %.2f; the slope toward the light %.3f, away from it %.3f" % [vs_on, vs_lit, vs_dark])
	_check(vs_on == 1.0, "VisualShader Displace: the bump's silhouette")
	_check(vs_lit > vs_dark * 2.0, "VisualShader HeightNormal: the slope toward the light brighter")

	if fails.is_empty():
		print("displacement_check ok")
	else:
		print("displacement_check FAILED: ", fails)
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
