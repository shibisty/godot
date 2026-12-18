extends SceneTree
# G5e: octahedral impostors with depth (OctahedralImpostorBaker).
#   godot --path . --rendering-driver vulkan -s octahedral_impostor.gd [--rendering-method mobile]
#   -> "octahedral_impostor_check ok"
# A harbour crane: a base, a mast, a jib with a cable and a hook block, a counterweight - a shape no box holds. Baked into
# an octahedral impostor (12 x 12 frames of 256 px over the whole sphere), then the model and its impostor are
# photographed from the same cameras:
# 1. The bake: a quad with the impostor's ShaderMaterial, the atlas 1536 px, the bounding sphere.
# 2. Views at 60 m (800 x 600, the frames finer than the screen) from a baked direction and from between the frames (the blend of 3 parallax-traced frames), from above and
#    from below: the silhouettes match (IoU) and so do the colors (mean difference over the model; Forward+).
# 3. The depth: a quay slab cutting the crane's base hides the same part of it (the impostor writes the depth of the
#    traced relief, not of its quad).
# 4. The sun's shadow on the ground: the same shadowed area (the impostor faces the light in the shadow pass).

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var crane: Node3D
var impostor: MeshInstance3D
var ground: MeshInstance3D
var sun: DirectionalLight3D
var mobile := false

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot := Vector3()) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = pos
	mi.rotation_degrees = rot
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	mi.material_override = m
	parent.add_child(mi)
	return mi

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(800, 600)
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

	crane = Node3D.new()
	crane.position = Vector3(3, 0, -2)
	crane.rotation_degrees = Vector3(0, 20, 0)
	vp.add_child(crane)
	var yellow := Color(0.75, 0.55, 0.05)
	_box(crane, Vector3(5, 2, 5), Vector3(0, 1, 0), Color(0.2, 0.2, 0.25)) # The base.
	_box(crane, Vector3(1.2, 16, 1.2), Vector3(0, 10, 0), yellow) # The mast.
	_box(crane, Vector3(15, 1, 1), Vector3(4.5, 18.5, 0), yellow) # The jib, x -3 .. 12.
	_box(crane, Vector3(3, 2.2, 2), Vector3(-4, 18.4, 0), Color(0.45, 0.45, 0.45)) # The counterweight.
	_box(crane, Vector3(0.5, 7, 0.5), Vector3(10, 14.5, 0), Color(0.3, 0.3, 0.3)) # The cable (light enough to show in the dark parts of Compatibility).
	_box(crane, Vector3(1.5, 1.5, 1.5), Vector3(10, 10.5, 0), Color(0.7, 0.1, 0.1)) # The hook block.
	_box(crane, Vector3(0.6, 9, 0.6), Vector3(-1.5, 5.5, 0), yellow, Vector3(0, 0, -20)) # A brace.

	ground = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	ground.mesh = pm
	var grm := StandardMaterial3D.new()
	grm.albedo_color = Color(0.5, 0.5, 0.5)
	ground.material_override = grm
	ground.visible = false
	vp.add_child(ground)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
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
	crane.visible = model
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

func _view(name: String, pos: Vector3, target: Vector3, iou: float, beyond: float) -> void:
	cam.look_at_from_position(pos, target)
	_show(true)
	var a := await _image()
	_show(false)
	var b := await _image()
	if OS.get_environment("IMPOSTOR_DEBUG") != "":
		a.save_png("/tmp/oct_%s_model.png" % name.replace(" ", "_"))
		b.save_png("/tmp/oct_%s_impostor.png" % name.replace(" ", "_"))
	var r := _compare(a, b)
	print("  %s: silhouette IoU %.3f, beyond a pixel: model %.3f, impostor %.3f; mean color difference %.3f" % [name, r.x, r.z, r.w, r.y])
	_check(r.x > iou, "%s: silhouette IoU %.3f" % [name, r.x])
	_check(r.z < beyond, "%s: the model's silhouette beyond a pixel of the impostor's %.3f" % [name, r.z])
	_check(r.w < beyond, "%s: the impostor's silhouette beyond a pixel of the model's %.3f" % [name, r.w])
	if not mobile:
		_check(r.y < 0.05, "%s: color difference %.3f" % [name, r.y])

func _run() -> void:
	mobile = RenderingServer.get_current_rendering_method() != "forward_plus"
	var baker := OctahedralImpostorBaker.new()
	baker.frame_size = 256
	var mesh := baker.bake(crane)
	_check(mesh != null, "the bake returns a mesh")
	if mesh == null:
		print("octahedral_impostor_check FAILED: ", fails)
		quit(1)
		return
	var mat := mesh.surface_get_material(0) as ShaderMaterial
	print("  bake: atlas %d px, center %s, radius %.2f m" % [baker.get_albedo_image().get_width(), baker.get_center(), baker.get_radius()])
	_check(mesh.get_surface_count() == 1 and (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == 4, "one quad")
	_check(mat != null and mat.get_shader_parameter("impostor_frames") == 12, "the impostor's material")
	_check(baker.get_albedo_image().get_width() == 3072 and baker.get_normal_depth_image().get_width() == 3072, "the atlas: 12 frames of 256 px")
	_check(baker.get_radius() > 11.0 and baker.get_radius() < 14.0, "the bounding sphere (%.2f m)" % baker.get_radius())
	var c := baker.get_center()
	var aabb := mesh.get_aabb()
	_check(aabb.has_point(c) and aabb.size.x > baker.get_radius() * 1.9, "the mesh's AABB holds the sphere")

	impostor = MeshInstance3D.new()
	impostor.mesh = mesh
	impostor.transform = crane.transform
	vp.add_child(impostor)
	var center := crane.transform * c

	# 2. Views at 60 m.
	var d_frame := crane.transform.basis * OctahedralImpostorBaker.frame_direction(Vector2(9, 6), 12, false)
	await _view("baked direction", center + d_frame * 60.0, center, 0.9, 0.02)
	var d_between := crane.transform.basis * OctahedralImpostorBaker.frame_direction(Vector2(8.4, 6.6), 12, false)
	await _view("between frames", center + d_between * 60.0, center, 0.88, 0.02)
	await _view("side", center + Vector3(-60, 8, 12), center, 0.88, 0.02)
	await _view("above", center + Vector3(14, 54, 24), center, 0.88, 0.02)
	await _view("below", center + Vector3(-28, -40, 34), center, 0.88, 0.02)

	# 3. The depth: a quay slab 3 m high around the base hides its lower part.
	var slab := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(30, 3, 30)
	slab.mesh = sb
	slab.position = crane.position + Vector3(0, 1.5, 0)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0, 0, 0)
	slab.material_override = sm
	vp.add_child(slab)
	await _view("cut by a quay", center + Vector3(45, 3, 51), center + Vector3(0, -6, 0), 0.88, 0.02)
	slab.queue_free()

	# 4. The sun's shadow on the ground.
	if not mobile:
		ground.visible = true
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 100.0
		cam.look_at_from_position(Vector3(0, 80, 0.01), Vector3(0, 0, 0))
		var frac := []
		for model in [true, false]:
			_show(model)
			var img := await _image()
			if OS.get_environment("IMPOSTOR_DEBUG") != "":
				img.save_png("/tmp/oct_shadow_%s.png" % str(model))
			var dark := 0
			var n := 0
			for y in img.get_height():
				for x in img.get_width():
					var col := img.get_pixel(x, y).srgb_to_linear()
					if absf(col.r - col.b) > 0.03 or col.r + col.g + col.b < 0.001:
						continue # The crane, or the background.
					n += 1
					if col.r < 0.05:
						dark += 1
			frac.append(float(dark) / maxf(n, 1))
		print("  sun shadow on the ground: model %.4f, impostor %.4f of the ground" % [frac[0], frac[1]])
		_check(frac[0] > 0.005, "the model casts a shadow (%.4f)" % frac[0])
		_check(absf(frac[1] - frac[0]) < 0.2 * frac[0], "the impostor's shadow is as large (%.4f vs %.4f)" % [frac[1], frac[0]])
	_finish()

func _finish() -> void:
	if fails.is_empty():
		print("octahedral_impostor_check ok")
	else:
		print("octahedral_impostor_check FAILED: ", fails)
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
