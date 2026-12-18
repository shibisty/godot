extends SceneTree
# Mariner AA3: BaseMaterial3D.wire_antialiasing (Persson) - thin tubes along the local Y axis, at least a pixel wide.
# Unlit white wires on black, so a pixel is its coverage. Horizontal-ish wires 0.2 .. 3 px thick. Checks:
#   energy  - the same light as the plain wire (rasterised at the pixel centre: right on average) per wire, 15 %;
#   gaps    - a wire of 0.3 px has gaps (columns with nothing) without antialiasing, none with it;
#   edge    - a 2 px wire has partial pixels along its edges with it.
# Prints "wires_check ok".

var sv: SubViewport
var cam: Camera3D
var fails := []
const FOV := 50.0
const H := 360

func _initialize() -> void:
	_run.call_deferred()

func _check(cond: bool, what: String) -> void:
	print("wires: ", "ok   " if cond else "FAIL ", what)
	if not cond:
		fails.append(what)

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

# Compatibility blends in the 8-bit sRGB target (alpha blending is in sRGB space there): coverage = the value itself.
var srgb_blend := false

func _lin(v: float) -> float:
	if srgb_blend:
		return v
	return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)

# Wire k (0..3): thickness in pixels, row of the wire in the image.
const THICK := [0.3, 0.7, 2.0, 3.0]

func _scene(aa: bool) -> void:
	for c in sv.get_children():
		if c is MeshInstance3D:
			c.queue_free()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if aa:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.wire_antialiasing = true
	for k in THICK.size():
		var d := 10.0
		var px_m := 2.0 * d * tan(deg_to_rad(FOV * 0.5)) / H
		var c := CylinderMesh.new()
		c.top_radius = THICK[k] * 0.5 * px_m
		c.bottom_radius = c.top_radius
		c.height = 40.0
		c.radial_segments = 8
		c.rings = 1
		c.cap_top = false
		c.cap_bottom = false
		c.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = c
		# Rows 60, 140, 220, 300; slanted by 2 degrees (slow drift through the pixel rows).
		var row := 60.0 + k * 80.0
		mi.position = Vector3(0, (H * 0.5 - row) * px_m, -d)
		mi.rotation = Vector3(0, 0, PI * 0.5 + deg_to_rad(2.0))
		sv.add_child(mi)

# Per wire: [energy per column, gap columns, partial pixels] over the middle columns.
func _measure() -> Array:
	var img := _mshot(sv)
	var out := []
	for k in THICK.size():
		var row := 60 + k * 80
		var energy := 0.0
		var gaps := 0
		var partial := 0
		for x in range(100, 540):
			var col := 0.0
			for y in range(row - 30, row + 30):
				var l := _lin(img.get_pixel(x, y).r)
				col += l
				if l > 0.05 and l < 0.95:
					partial += 1
			energy += col
			if col < 0.02:
				gaps += 1
		out.append([energy / 440.0, gaps, partial])
	return out

func _run() -> void:
	sv = SubViewport.new()
	sv.size = Vector2i(640, H)
	sv.own_world_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)
	cam = Camera3D.new()
	cam.fov = FOV
	sv.add_child(cam)
	cam.current = true
	print("wires: renderer ", RenderingServer.get_current_rendering_method())
	srgb_blend = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_scene(false)
	await _frames(4)
	var plain := _measure()
	_scene(true)
	await _frames(4)
	var aa := _measure()
	for k in THICK.size():
		print("wires: %.1f px - energy per column plain %.3f aa %.3f, gaps plain %d aa %d, partial plain %d aa %d" % [THICK[k], plain[k][0], aa[k][0], plain[k][1], aa[k][1], plain[k][2], aa[k][2]])
		_check(absf(aa[k][0] / maxf(plain[k][0], 1e-4) - 1.0) < 0.15, "%.1f px: the same energy as the plain wire (15 %%)" % THICK[k])
	_check(plain[0][1] > 50 and aa[0][1] == 0, "0.3 px: no gaps with antialiasing (plain: %d)" % plain[0][1])
	_check(aa[2][2] > 300, "2 px: partial pixels along the edges")
	print("wires_check ", "ok" if fails.is_empty() else "FAIL " + ", ".join(fails))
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
