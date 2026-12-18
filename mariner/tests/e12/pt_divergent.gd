extends SceneTree
# D4: the raytracing scene's mesh buffers are buffer device addresses (Vulkan and D3D12). The rays of a wave hit
# different meshes - different buffers, on D3D12 different descriptors - and each must read its own vertices.
#   godot --path . --rendering-driver vulkan -s pt_divergent.gd     -> "pt_divergent_check ok"
#   godot --path . --rendering-driver d3d12 -s pt_divergent.gd      -> the same
# A 32 x 32 grid of separate meshes (a quad each, own vertex and index buffers) under an orthographic camera, 8 pixels
# a cell; unshaded, albedo from vertex colors: a color per mesh and a different one at each corner. The path tracer
# reads the vertices and their colors from the buffers, the raster gets them from the vertex stage: the two pictures
# match pixel for pixel but at the cells' edges. A wrong buffer (another mesh's) gives another mesh's colors.
# Checked in each of 8 traced frames.

const N := 32
const CELL := 8
const FRAMES := 8

var fails := PackedStringArray()
var vp: SubViewport
var env: Environment

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _cell_color(i: int, j: int) -> Color:
	# Distinct per mesh: i in red, j in green, a hash in blue.
	return Color((i + 0.5) / N * 0.8, (j + 0.5) / N * 0.8, float((i * 7 + j * 13) % N) / N * 0.8)

func _quad(i: int, j: int) -> MeshInstance3D:
	var c := _cell_color(i, j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	# The corners differ by up to 0.2 per channel: a wrong vertex (or index) shows too.
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([c, c + Color(0.2, 0, 0), c + Color(0, 0.2, 0), c + Color(0, 0, 0.2)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 1, 2, 3])
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	am.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.position = Vector3(i - N * 0.5, j - N * 0.5, 0)
	return mi

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(N * CELL, N * CELL)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.raytracing_scene_enabled = true
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)
	for i in N:
		for j in N:
			vp.add_child(_quad(i, j))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = N
	cam.position = Vector3(0, 0, 10)
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

# Pixels away from the cells' edges (2 pixels) that differ by more than 0.06 in a channel.
func _differ(a: Image, b: Image) -> Vector2i:
	var differ := 0
	var counted := 0
	for y in vp.size.y:
		var cy := y % CELL
		if cy < 2 or cy >= CELL - 2:
			continue
		for x in vp.size.x:
			var cx := x % CELL
			if cx < 2 or cx >= CELL - 2:
				continue
			counted += 1
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if maxf(maxf(absf(ca.r - cb.r), absf(ca.g - cb.g)), absf(ca.b - cb.b)) > 0.06:
				differ += 1
	return Vector2i(differ, counted)

func _run() -> void:
	await _frames(4)
	var raster := _mshot(vp)
	env.pathtracing_enabled = true
	await _frames(4)
	var bad := 0
	var worst := 0
	var counted := 0
	for f in FRAMES:
		await _frames(1)
		var img: Image = _mshot(vp) if f == 0 else vp.get_texture().get_image()
		var d := _differ(raster, img)
		counted = d.y
		worst = maxi(worst, d.x)
		if d.x > d.y / 100:
			bad += 1
	var mid := raster.get_pixel(vp.size.x / 2 + CELL / 2, vp.size.y / 2 + CELL / 2)
	print("pt divergent: %d of %d frames differ from the raster (worst %d of %d pixels); raster mid %s" % [bad, FRAMES, worst, counted, mid])
	_check(mid.r + mid.g + mid.b > 0.3, "the raster draws the grid (%s)" % mid)
	_check(bad == 0, "the path tracer reads each mesh's own vertices in every frame (%d of %d frames differ, worst %d of %d pixels)" % [bad, FRAMES, worst, counted])
	if fails.is_empty():
		print("pt_divergent_check ok")
	else:
		print("pt_divergent_check FAIL: ", "; ".join(fails))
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
