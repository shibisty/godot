extends SceneTree
# E12 DG-F: stand-ins for raytracing only (GeometryInstance3D.raytracing_mode / raytracing_opacity).
#   godot --path . --rendering-driver vulkan -s flora_proxy.gd     -> "proxy_check ok"
# A "canopy" (sphere on a trunk) as a stand-in only for rays above a white box; a second box in the open. Light: sky
# ambient only (no sun), so the box under the canopy is darker only through DDGI. The stand-in is never drawn and casts
# no shadow map; its opacity lets a share of the rays through; a drawn roof with raytracing disabled does not shade GI.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var env: Environment
var canopy: MeshInstance3D
var trunk: MeshInstance3D
var roof: MeshInstance3D
var sun: DirectionalLight3D
const UNDER := Vector3(0, 0.5, 0)
const OPEN := Vector3(12, 0.5, 0)
const ROOFED := Vector3(-12, 0.5, 0)

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _mesh(mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	(mesh as PrimitiveMesh).material = mat
	m.mesh = mesh
	m.position = pos
	vp.add_child(m)
	return m

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(320, 180)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.raytracing_scene_enabled = true
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.65, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.75)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ddgi_probe_count = Vector3i(24, 10, 24) # The grid follows the camera: it must reach the ground.
	env.ddgi_probe_spacing = 1.5
	env.ddgi_rays_per_probe = 64
	env.ddgi_hysteresis = 0.85
	we.environment = env
	vp.add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 30, 0)
	sun.shadow_enabled = true
	sun.light_energy = 0.0
	vp.add_child(sun)

	var ground := PlaneMesh.new()
	ground.size = Vector2(80, 80)
	_mesh(ground, Vector3.ZERO, Color(0.5, 0.5, 0.5))
	for p in [UNDER, OPEN, ROOFED]:
		var b := BoxMesh.new()
		_mesh(b, p, Color(0.9, 0.9, 0.9))

	var sphere := SphereMesh.new()
	sphere.radius = 3.0
	sphere.height = 5.0
	canopy = _mesh(sphere, UNDER + Vector3(0, 4.5, 0), Color(0.2, 0.45, 0.15))
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.25
	cyl.bottom_radius = 0.3
	cyl.height = 3.0
	trunk = _mesh(cyl, UNDER + Vector3(1.2, 1.0, 0), Color(0.35, 0.25, 0.15))

	var slab := BoxMesh.new()
	slab.size = Vector3(5, 0.3, 5)
	roof = _mesh(slab, ROOFED + Vector3(0, 3.0, 0), Color(0.6, 0.6, 0.6))

	cam = Camera3D.new()
	cam.position = Vector3(0, 6, 14)
	cam.fov = 80.0
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image(frames := 4) -> Image:
	await _frames(frames)
	return _mshot(vp)

func _lum_at(img: Image, world: Vector3) -> float:
	var p := cam.unproject_position(world)
	var s := 0.0
	var n := 0
	for y in range(int(p.y) - 2, int(p.y) + 3):
		for x in range(int(p.x) - 2, int(p.x) + 3):
			var c := img.get_pixel(clampi(x, 0, img.get_width() - 1), clampi(y, 0, img.get_height() - 1))
			s += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			n += 1
	return s / n

func _diff(a: Image, b: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			s += abs(ca.r - cb.r) + abs(ca.g - cb.g) + abs(ca.b - cb.b)
			n += 1
	return s / max(1, n)

func _set_proxy(mode: int, opacity: float) -> void:
	for m in [canopy, trunk]:
		m.raytracing_mode = mode
		m.raytracing_opacity = opacity

# Luminance of the top of the box under the canopy relative to the box in the open (1: no shading by the canopy).
func _ratio(img: Image, at: Vector3) -> float:
	return _lum_at(img, at + Vector3(0, 0.5, 0)) / max(0.0001, _lum_at(img, OPEN + Vector3(0, 0.5, 0)))

func _run() -> void:
	cam.look_at(Vector3(0, 0, 0))
	var probe := MeshInstance3D.new()
	_check("raytracing_mode" in probe and probe.raytracing_mode == GeometryInstance3D.RAYTRACING_MODE_DEFAULT and probe.raytracing_opacity == 1.0, "properties and defaults")
	probe.free()

	# Stand-ins are not drawn and cast no shadow map (sun on, DDGI off).
	sun.light_energy = 1.0
	_set_proxy(GeometryInstance3D.RAYTRACING_MODE_ONLY, 1.0)
	roof.visible = false
	var with_proxy := await _image()
	canopy.visible = false
	trunk.visible = false
	var without := await _image()
	canopy.visible = true
	trunk.visible = true
	_check(_diff(with_proxy, without) < 0.0005, "stand-ins not drawn, no shadow maps (%.5f)" % _diff(with_proxy, without))
	sun.light_energy = 0.0
	roof.visible = true

	# DDGI: the canopy keeps sky light from the box under it; opacity lets a share through.
	env.ddgi_enabled = true
	var r := {}
	for op in [1.0, 0.5, 0.0]:
		_set_proxy(GeometryInstance3D.RAYTRACING_MODE_ONLY, op)
		var img := await _image(80)
		r[op] = _ratio(img, UNDER)
		if OS.has_environment("DDGI_SHOTS"):
			img.save_png("/tmp/proxy_op%d.png" % int(op * 10))
	print("  box under the stand-in / box in the open: opacity 1: %.3f, 0.5: %.3f, 0: %.3f" % [r[1.0], r[0.5], r[0.0]])
	_check(r[1.0] < 0.85, "opaque stand-in shades the box (%.3f)" % r[1.0])
	_check(r[1.0] < r[0.5] - 0.02 and r[0.5] < r[0.0] - 0.02, "opacity 0.5 in between (%.3f < %.3f < %.3f)" % [r[1.0], r[0.5], r[0.0]])
	_check(r[0.0] > 0.95, "opacity 0: no shading (%.3f)" % r[0.0])

	# A drawn roof: with raytracing it shades the box under it, with raytracing disabled it does not.
	_set_proxy(GeometryInstance3D.RAYTRACING_MODE_ONLY, 1.0)
	var roofed_on := _ratio(await _image(80), ROOFED)
	roof.raytracing_mode = GeometryInstance3D.RAYTRACING_MODE_DISABLED
	var roofed_off := _ratio(await _image(80), ROOFED)
	print("  box under the roof / box in the open: roof in the raytracing scene %.3f, disabled %.3f" % [roofed_on, roofed_off])
	_check(roofed_on < 0.85 and roofed_off > 0.95, "raytracing disabled: the roof does not shade GI (%.3f, %.3f)" % [roofed_on, roofed_off])
	roof.raytracing_mode = GeometryInstance3D.RAYTRACING_MODE_DEFAULT

	# Path tracer: stand-ins are not seen by camera rays (the sky behind the canopy stays).
	env.ddgi_enabled = false
	var sky_px := cam.unproject_position(canopy.position + Vector3(0, 2.4, 0))
	env.pathtracing_enabled = true
	var pt_with := await _image(4)
	canopy.visible = false
	trunk.visible = false
	var pt_without := await _image(4)
	env.pathtracing_enabled = false
	var a := pt_with.get_pixelv(Vector2i(sky_px))
	var b := pt_without.get_pixelv(Vector2i(sky_px))
	var green := absf(a.g - b.g) + absf(a.r - b.r)
	print("  path tracer at the canopy top: with stand-in %s, without %s" % [a, b])
	_check(green < 0.05, "path tracer: camera rays skip stand-ins (%.4f)" % green)

	print("proxy_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
