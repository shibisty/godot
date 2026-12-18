extends SceneTree
# E11: screen space contact shadows of the sun - the fork's (DirectionalLight3D.contact_shadow_length, Godot 4.7.2) or,
# on Godot 4.8, the engine's own that replaced them (rendering/lights_and_shadows/contact_shadow/*,
# Light3D.shadow_contact_shadows_allow).
#   godot --path . --rendering-driver vulkan -s contact_shadows.gd     -> "cs_check ok"
# The shadow map does not see the boxes (caster mask without their layer); the contact shadows alone must darken the
# ground right next to them, on the side away from the sun, and leave the sky and far ground alone.

var fails := PackedStringArray()
var vp: SubViewport
var sun: DirectionalLight3D
var cam: Camera3D
const BOX_LAYER := 1 << 1

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(480, 270)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.4, 0.5, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.15, 0.15, 0.15)
	vp.add_child(env)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-35, 40, 0)
	sun.shadow_caster_mask = 0xFFFFF & ~BOX_LAYER # The shadow map never sees the boxes.
	vp.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	vp.add_child(ground)
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.6, 0.6)
	for i in 5:
		var m := MeshInstance3D.new()
		m.mesh = box
		m.layers = BOX_LAYER
		m.position = Vector3(-2.0 + i, 0.3, -3.0 - (i % 2) * 1.5)
		vp.add_child(m)
	cam = Camera3D.new()
	cam.position = Vector3(0, 1.6, -0.5)
	cam.far = 500.0
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _image() -> Image:
	await _frames(4)
	return _mshot(vp)

func _mean(img: Image, rect: Rect2i) -> float:
	var s := 0.0
	var n := 0
	for y in range(rect.position.y, rect.end.y, 2):
		for x in range(rect.position.x, rect.end.x, 2):
			var c := img.get_pixel(x, y)
			s += c.r + c.g + c.b
			n += 1
	return s / max(1, n)

func _diff_rect(a: Image, b: Image, rect: Rect2i) -> float:
	var s := 0.0
	var n := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			s += abs(ca.r - cb.r) + abs(ca.g - cb.g) + abs(ca.b - cb.b)
			n += 1
	return s / max(1, n)

func _contact(p_enabled: bool, p_length: int) -> void:
	if "contact_shadow_length" in sun: # Mariner E11 (4.7.2): ray length in meters.
		sun.set("contact_shadow_length", (3.0 if p_length > 0 else 1.0) if p_enabled else 0.0)
	else: # Godot 4.8.
		ProjectSettings.set_setting("rendering/lights_and_shadows/contact_shadow/enabled", p_enabled)
		ProjectSettings.set_setting("rendering/lights_and_shadows/contact_shadow/shadow_length", p_length)

func _run() -> void:
	cam.look_at(Vector3(0, 0, -3.5))
	var probe := DirectionalLight3D.new()
	if "contact_shadow_length" in probe:
		_check(probe.get("contact_shadow_length") == 0.0, "property and default")
	else:
		_check("shadow_contact_shadows_allow" in probe and probe.get("shadow_contact_shadows_allow"), "property and default")
		_check(ProjectSettings.has_setting("rendering/lights_and_shadows/contact_shadow/enabled"), "project setting")
	probe.free()

	var off := await _image()
	_contact(true, 0)
	var on := await _image()
	if OS.has_environment("CS_SHOTS"):
		off.save_png("/tmp/cs_off.png")
		on.save_png("/tmp/cs_on.png")
	var full := Rect2i(Vector2i.ZERO, vp.size)
	var sky := Rect2i(0, 0, vp.size.x, 20) # Top rows: sky.
	var dark_off := _mean(off, full)
	var dark_on := _mean(on, full)
	print("  mean brightness: without %.4f, with contact shadows %.4f" % [dark_off, dark_on])
	_check(dark_on < dark_off - 0.002, "contact shadows darken the frame (%.4f -> %.4f)" % [dark_off, dark_on])
	_check(_diff_rect(off, on, sky) < 0.0005, "sky untouched (%.5f)" % _diff_rect(off, on, sky))

	# The darkening is next to the boxes: count pixels that got darker by > 0.15 and check they are few (contact,
	# not a full shadow) but there.
	var darker := 0
	for y in vp.size.y:
		for x in vp.size.x:
			var a := off.get_pixel(x, y)
			var b := on.get_pixel(x, y)
			if (a.r + a.g + a.b) - (b.r + b.g + b.b) > 0.15:
				darker += 1
	var share := float(darker) / (vp.size.x * vp.size.y)
	print("  pixels in contact shadow: %d (%.2f %%)" % [darker, share * 100.0])
	_check(share > 0.002 and share < 0.2, "contact shadow area plausible (%.4f)" % share)

	# Longer rays: more shadow; no light shadow -> nothing (contact shadows belong to a shadowed light).
	_contact(true, 2)
	var longer := await _image()
	var darker_long := 0
	for y in vp.size.y:
		for x in vp.size.x:
			var a := off.get_pixel(x, y)
			var b := longer.get_pixel(x, y)
			if (a.r + a.g + a.b) - (b.r + b.g + b.b) > 0.15:
				darker_long += 1
	print("  with long rays: %d pixels" % darker_long)
	_check(darker_long >= darker, "longer rays -> no shorter contact shadows (%d >= %d)" % [darker_long, darker])
	sun.shadow_enabled = false
	var noshadow_on := await _image()
	_contact(false, 0)
	var noshadow_off := await _image()
	_check(_diff_rect(noshadow_on, noshadow_off, full) < 0.001, "light without shadows: no contact shadows (%.5f)" % _diff_rect(noshadow_on, noshadow_off, full))
	sun.shadow_enabled = true

	# Off again: the same picture as at the start.
	var off2 := await _image()
	_check(_diff_rect(off, off2, full) < 0.002, "off again = start (%.5f)" % _diff_rect(off, off2, full))

	print("cs_check %s%s" % ["ok" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + "; ".join(fails)])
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
