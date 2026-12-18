extends SceneTree
# G5b: box impostors (BoxImpostorBaker, BaseMaterial3D.heightmap_impostor).
#   godot --path . --rendering-driver vulkan -s box_impostor.gd [--rendering-method mobile]   -> "box_impostor_check ok"
# A building: a block 10 x 8 x 6 m (red), a porch 4 x 3 m standing out 1 m in front (blue), a pole on the roof
# (0.5 x 3 m), a glass pane on the right side. Baked into a box impostor (24 texels per meter), then the model and its
# impostor are photographed from the same cameras:
# 1. The bake: one surface of 5 faces (20 vertices) with CUSTOM0, the material in impostor mode, a window mask (the
#    glass found).
# 2. From the front at 30 degrees, from above at 45 degrees, from the left side: the silhouettes match (IoU), and so do
#    the colors (mean difference over the model) - the porch stands out where it should, the pole stands on the roof.
#    The edges may differ by a texel; a thin pole off the box's faces leaves a trail in the side faces' reliefs (a
#    height field goes on below every surface it sees) - a few percent of the impostor's silhouette.
# 3. The sun's shadow of the building on the ground: the same shadowed area (the impostor's relief writes its depth into
#    the shadow map along the light).

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var building: Node3D
var impostor: MeshInstance3D
var ground: MeshInstance3D
var sun: DirectionalLight3D
# On llvmpipe the Mobile renderer drops the directional light at random between runs and pipelines (stock Godot 4.7.2
# too), so there only the silhouettes are compared; colors and the sun's shadow in Forward+.
var mobile := false

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	mi.material_override = m
	parent.add_child(mi)
	return mi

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
	env.ambient_light_color = Color(0.3, 0.3, 0.3)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)

	building = Node3D.new()
	building.position = Vector3(0, 0, 0)
	vp.add_child(building)
	_box(building, Vector3(10, 8, 6), Vector3(0, 4, 0), Color(0.6, 0.2, 0.15))
	_box(building, Vector3(4, 3, 1), Vector3(0, 1.5, 3.5), Color(0.15, 0.25, 0.7))
	_box(building, Vector3(0.5, 3, 0.5), Vector3(2, 9.5, 0), Color(0.8, 0.8, 0.8))
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(3, 2)
	glass.mesh = q
	glass.position = Vector3(5.05, 5, 0)
	glass.rotation_degrees = Vector3(0, 90, 0)
	var gm := StandardMaterial3D.new()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(0.2, 0.3, 0.4, 0.5)
	glass.material_override = null
	glass.set_surface_override_material(0, gm)
	building.add_child(glass)

	ground = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	var grm := StandardMaterial3D.new()
	grm.albedo_color = Color(0.5, 0.5, 0.5)
	ground.material_override = grm
	ground.visible = false
	vp.add_child(ground)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	vp.add_child(sun)
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _image() -> Image:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	return _mshot(vp)

func _show(model: bool) -> void:
	building.visible = model
	impostor.visible = not model

# Silhouette IoU, the mean color difference (linear) over the union of the two silhouettes, and the shares of either
# silhouette farther than a pixel from the other (the edges may differ by a texel).
func _compare(a: Image, b: Image) -> Vector4:
	var w := a.get_width()
	var h := a.get_height()
	var ma := PackedByteArray()
	var mb := PackedByteArray()
	ma.resize(w * h)
	mb.resize(w * h)
	var uni := 0
	var inter := 0
	var diff := 0.0
	for y in h:
		for x in w:
			var ca := a.get_pixel(x, y).srgb_to_linear()
			var cb := b.get_pixel(x, y).srgb_to_linear()
			var ia := ca.r + ca.g + ca.b > 0.003
			var ib := cb.r + cb.g + cb.b > 0.003
			ma[y * w + x] = 1 if ia else 0
			mb[y * w + x] = 1 if ib else 0
			if ia or ib:
				uni += 1
				diff += (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0
			if ia and ib:
				inter += 1
	var lost := 0
	var extra := 0
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var i := y * w + x
			if ma[i] == mb[i]:
				continue
			var other := mb if ma[i] == 1 else ma
			var near := false
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if other[i + dy * w + dx] == 1:
						near = true
			if not near:
				if ma[i] == 1:
					lost += 1
				else:
					extra += 1
	var u := maxf(uni, 1)
	return Vector4(inter / u, diff / u, lost / u, extra / u)

func _view(name: String, pos: Vector3, target: Vector3) -> void:
	cam.look_at_from_position(pos, target)
	_show(true)
	var a := await _image()
	_show(false)
	var b := await _image()
	if OS.get_environment("IMPOSTOR_DEBUG") != "":
		a.save_png("/tmp/imp_%s_model.png" % name.replace(" ", "_"))
		b.save_png("/tmp/imp_%s_impostor.png" % name.replace(" ", "_"))
	var r := _compare(a, b)
	print("  %s: silhouette IoU %.3f, beyond a pixel: model %.3f, impostor %.3f; mean color difference %.3f" % [name, r.x, r.z, r.w, r.y])
	_check(r.x > 0.94, "%s: silhouette IoU %.3f" % [name, r.x])
	_check(r.z < 0.01, "%s: the model's silhouette beyond a pixel of the impostor's %.3f" % [name, r.z])
	_check(r.w < 0.04, "%s: the impostor's silhouette beyond a pixel of the model's %.3f" % [name, r.w])
	if not mobile:
		_check(r.y < 0.04, "%s: color difference %.3f" % [name, r.y])

func _run() -> void:
	mobile = RenderingServer.get_current_rendering_method() != "forward_plus"
	var baker := BoxImpostorBaker.new()
	baker.texels_per_meter = 24.0
	var mesh := baker.bake(building)
	_check(mesh != null, "the bake returns a mesh")
	if mesh == null:
		print("box_impostor_check FAILED: ", fails)
		quit(1)
		return
	var arrays := mesh.surface_get_arrays(0)
	var mat := mesh.surface_get_material(0) as StandardMaterial3D
	print("  bake: %d faces, atlas %d px (%.1f m), relief depth %.1f m, heightmap scale %.2f" % [
		(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 4, baker.get_albedo_image().get_width(),
		baker.get_atlas_meters(), baker.get_relief_depth(), mat.heightmap_scale])
	_check(mesh.get_surface_count() == 1, "one surface")
	_check((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == 20, "five faces (no bottom)")
	_check(arrays[Mesh.ARRAY_CUSTOM0] != null, "the faces' rectangles in CUSTOM0")
	_check(mat != null and mat.heightmap_impostor and mat.heightmap_deep_parallax and mat.heightmap_depth_offset, "impostor mode")
	_check(baker.get_window_image() != null, "the glass found: a window mask")
	_check(absf(baker.get_relief_depth() - 11.02 * 1.02) < 0.05, "relief depth: the box's largest side (11 m high with the pole) and 2 percent (%.2f)" % baker.get_relief_depth())

	impostor = MeshInstance3D.new()
	impostor.mesh = mesh
	vp.add_child(impostor)

	# 2. Views at 30 m: the model about half the frame.
	await _view("front 30 deg", Vector3(15, 5, 26), Vector3(0, 4, 0))
	await _view("above 45 deg", Vector3(-12, 26, 18), Vector3(0, 4, 0))
	await _view("left side", Vector3(-30, 6, -4), Vector3(0, 4, 0))

	# 3. The sun's shadow on the ground, seen from above: the shadowed fraction of a patch beside the building.
	if mobile:
		await _l_shape()
		_finish()
		return
	ground.visible = true
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	cam.look_at_from_position(Vector3(0, 60, 0.01), Vector3(0, 0, 0))
	var frac := []
	for model in [true, false]:
		_show(model)
		var img := await _image()
		if OS.get_environment("IMPOSTOR_DEBUG") != "":
			img.save_png("/tmp/imp_shadow_%s.png" % str(model))
		var dark := 0
		var n := 0
		var lo := cam.unproject_position(Vector3(-40, 0, -40))
		var hi := cam.unproject_position(Vector3(40, 0, 40))
		for y in range(int(minf(lo.y, hi.y)) + 2, int(maxf(lo.y, hi.y)) - 2):
			for x in range(int(minf(lo.x, hi.x)) + 2, int(maxf(lo.x, hi.x)) - 2):
				var c := img.get_pixel(x, y).srgb_to_linear()
				if absf(c.r - c.b) > 0.03:
					continue # The building's red roof or blue porch.
				n += 1
				if c.r < 0.05: # The ground in the shadow (the ambient light hardly reaches it here).
					dark += 1
		frac.append(float(dark) / maxf(n, 1))
	print("  sun shadow on the ground: model %.4f, impostor %.4f of the ground" % [frac[0], frac[1]])
	_check(frac[0] > 0.01, "the model casts a shadow (%.4f)" % frac[0])
	_check(absf(frac[1] - frac[0]) < 0.15 * frac[0], "the impostor's shadow is as large (%.4f vs %.4f)" % [frac[1], frac[0]])
	ground.visible = false
	sun.shadow_enabled = false
	await _l_shape()
	_finish()

# 4. The L-shaped building, hull against faces.
func _l_shape() -> void:
	building.visible = false
	impostor.visible = false
	var l := Node3D.new()
	vp.add_child(l)
	_box(l, Vector3(12, 6, 4), Vector3(0, 3, -4), Color(0.6, 0.2, 0.15)) # The long wing (red), x -6 .. 6, z -6 .. -2.
	_box(l, Vector3(4, 6, 8), Vector3(-4, 3, 2), Color(0.15, 0.5, 0.2)) # The short wing (green), x -6 .. -2, z -2 .. 6.
	var results := {}
	for hull in [false, true]:
		var baker := BoxImpostorBaker.new()
		baker.texels_per_meter = 24.0
		baker.hull = hull
		l.visible = true # The baker takes the visible geometry.
		var mesh := baker.bake(l)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		vp.add_child(mi)
		var worst := 0.0
		var worst_iou := 1.0
		for v in [Vector3(14, 8, 20), Vector3(22, 5, 10)]:
			cam.look_at_from_position(v, Vector3(-1, 3, 0))
			l.visible = true
			mi.visible = false
			var a := await _image()
			l.visible = false
			mi.visible = true
			var b := await _image()
			if OS.get_environment("IMPOSTOR_DEBUG") != "":
				a.save_png("/tmp/imp_l_model_%d.png" % int(v.x))
				b.save_png("/tmp/imp_l_%s_%d.png" % ["hull" if hull else "faces", int(v.x)])
			var r := _compare(a, b)
			worst = maxf(worst, r.y)
			worst_iou = minf(worst_iou, r.x)
		mi.queue_free()
		results[hull] = Vector2(worst_iou, worst)
		print("  L-shape, %s: worst silhouette IoU %.3f, worst color difference %.3f" % ["hull" if hull else "faces", worst_iou, worst])
	_check(results[true].x > 0.95, "L-shape, hull: silhouette IoU %.3f" % results[true].x)
	if not mobile:
		_check(results[true].y < 0.04, "L-shape, hull: color difference %.3f" % results[true].y)
		_check(results[true].y < results[false].y * 0.7, "L-shape: the hull better than the faces (%.3f vs %.3f)" % [results[true].y, results[false].y])

func _finish() -> void:
	if fails.is_empty():
		print("box_impostor_check ok")
	else:
		print("box_impostor_check FAILED: ", fails)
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
