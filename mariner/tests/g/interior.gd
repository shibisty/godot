extends SceneTree
# G5a: fake interiors behind windows (BaseMaterial3D.interior_*).
#   godot --path . --rendering-driver vulkan -s interior.gd [--rendering-method mobile | --rendering-driver opengl3]
#   -> "interior_check ok"
# A facade (a quad) with a room behind it, no lights, black background: all that is seen is the room through the glass
# (emission). The room image is drawn here: the back wall red (the middle half of the frame, interior_back_wall 0.5),
# the side walls green, the ceiling white, the floor yellow.
# 1. Head on: the middle of the window shows the back wall, 0.96 (the glass lets through 1 - F0) of its colour.
# 2. From 20 degrees to the right: the left side of the window shows the left wall, the right side the back wall
#    (a room as deep as it is wide: the ray reaches the left wall within the depth where x < tan 20).
# 3. The lights (brightness 0.2): every window lit (lit fraction 1), lights 0.4 - three times as bright; none lit -
#    unchanged (Compatibility: only brighter, its LDR output is not linear in the emission).
# 4. The window mask: no room where the mask is black.
# 5. An atlas of two rooms (red and blue back walls) on a row of 8 windows: both rooms are used.
# 6. G5d: curtains in every window - beige at the window's side edge (drawn from both sides), not the room's wall;
#    blinds in every window - near the top (lowered from it) slats, not the room; neither - the rooms as before.

var fails := PackedStringArray()
var vp: SubViewport
var cam: Camera3D
var wall: MeshInstance3D
var mat: StandardMaterial3D

const RED := Color(0.8, 0.1, 0.1)
const BLUE := Color(0.1, 0.1, 0.8)
const GREEN := Color(0.1, 0.7, 0.1)

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

# A room image as seen from the window: the back wall in the middle (half the frame), walls, ceiling, floor around it.
func _room(img: Image, ox: int, size: int, back: Color) -> void:
	for y in size:
		for x in size:
			var c := Vector2((x + 0.5) / size - 0.5, (y + 0.5) / size - 0.5)
			var col: Color
			if maxf(absf(c.x), absf(c.y)) < 0.25:
				col = back
			elif absf(c.x) > absf(c.y):
				col = GREEN
			elif c.y < 0.0:
				col = Color(0.9, 0.9, 0.9) # The ceiling (V grows down the image).
			else:
				col = Color(0.8, 0.8, 0.1) # The floor.
			img.set_pixel(ox + x, y, col)

func _atlas(backs: Array) -> ImageTexture:
	var img := Image.create(128 * backs.size(), 128, false, Image.FORMAT_RGB8)
	for i in backs.size():
		_room(img, 128 * i, 128, backs[i])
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
	env.ambient_light_color = Color(0, 0, 0)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	vp.add_child(we)

	mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.5, 0.5)
	mat.interior_enabled = true
	mat.interior_texture = _atlas([RED])
	mat.interior_room_size = Vector3(4, 3, 4)
	mat.interior_back_wall = 0.5
	wall = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4, 3) # One window: one room 4 m wide, 3 m high (UV 0 .. 1).
	wall.mesh = q
	wall.material_override = mat
	vp.add_child(wall)
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	_run.call_deferred()

func _image() -> Image:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	return _mshot(vp)

func _at(img: Image, p: Vector3) -> Color:
	var px := Vector2i(cam.unproject_position(p))
	var s := Color(0, 0, 0)
	for y in range(-1, 2):
		for x in range(-1, 2):
			s += img.get_pixelv(px + Vector2i(x, y)).srgb_to_linear() # The viewport image is sRGB.
	return s / 9.0

func _is(c: Color, ref: Color, k: float) -> bool:
	var r := ref.srgb_to_linear() * k
	return absf(c.r - r.r) < 0.05 and absf(c.g - r.g) < 0.05 and absf(c.b - r.b) < 0.05

func _cs(c: Color) -> String:
	return "(%.3f, %.3f, %.3f)" % [c.r, c.g, c.b]

func _run() -> void:
	# 1. Head on.
	cam.position = Vector3(0, 0, 5)
	cam.look_at(Vector3.ZERO)
	var img := await _image()
	var mid := _at(img, Vector3.ZERO)
	print("  head on, middle: ", _cs(mid), " (back wall x 0.96: ", _cs(RED.srgb_to_linear() * 0.96), ")")
	_check(_is(mid, RED, 0.96), "head on: the back wall in the middle")
	var top := _at(img, Vector3(0, 1.3, 0))
	print("  head on, near the top: ", _cs(top))
	_check(_is(top, Color(0.9, 0.9, 0.9), 0.96), "head on: the ceiling near the top")

	# 2. From 20 degrees to the right.
	var a := deg_to_rad(20.0)
	cam.position = Vector3(sin(a), 0, cos(a)) * 6.0
	cam.look_at(Vector3.ZERO)
	img = await _image()
	var left := _at(img, Vector3(-1.4, 0, 0))
	var right := _at(img, Vector3(1.4, 0, 0))
	print("  20 deg right: left part ", _cs(left), ", right part ", _cs(right))
	_check(_is(left, GREEN, 0.96), "oblique: the left wall on the left")
	_check(_is(right, RED, 0.96), "oblique: the back wall on the right")

	# 3. The lights.
	cam.position = Vector3(0, 0, 5)
	cam.look_at(Vector3.ZERO)
	mat.interior_brightness = 0.2 # x3 stays below 1 (the linear tone mapper clips there).
	var base := _at(await _image(), Vector3.ZERO).r
	mat.interior_lights = 0.4
	mat.interior_light_color = Color(1, 1, 1)
	mat.interior_lit_fraction = 0.0
	var unlit := _at(await _image(), Vector3.ZERO).r
	mat.interior_lit_fraction = 1.0
	var lit := _at(await _image(), Vector3.ZERO).r
	print("  lights 0.4 over brightness 0.2: base %.4f, none lit x%.2f, all lit x%.2f" % [base, unlit / base, lit / base])
	_check(absf(unlit / base - 1.0) < 0.05, "no window lit: unchanged (x%.2f)" % (unlit / base))
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# Compatibility's LDR output is not linear in the emission (as for any emissive material there): only brighter.
		_check(lit / base > 2.0, "every window lit: brighter (x%.2f)" % (lit / base))
	else:
		_check(absf(lit / base - 3.0) < 0.15, "every window lit: x3 (x%.2f)" % (lit / base))
	mat.interior_lights = 0.0
	mat.interior_brightness = 1.0

	# 4. The window mask: the left half of the facade is a wall.
	var m := Image.create(16, 16, false, Image.FORMAT_L8)
	for y in 16:
		for x in 16:
			m.set_pixel(x, y, Color(0, 0, 0) if x < 8 else Color(1, 1, 1))
	mat.interior_mask_texture = ImageTexture.create_from_image(m)
	img = await _image()
	var masked := _at(img, Vector3(-1.0, 0, 0))
	var glass := _at(img, Vector3(0.5, 0, 0))
	print("  mask: wall ", _cs(masked), ", glass ", _cs(glass))
	_check(masked.r + masked.g + masked.b < 0.01, "no room behind the wall of the mask")
	_check(glass.r > 0.3, "the room behind the glass of the mask")
	mat.interior_mask_texture = null

	# 5. Two rooms in the atlas, a row of 8 windows 2 m wide.
	mat.interior_texture = _atlas([RED, BLUE])
	mat.interior_atlas_size = Vector2i(2, 1)
	mat.interior_rooms = Vector2(8, 1)
	mat.interior_room_size = Vector3(2, 3, 2)
	(wall.mesh as QuadMesh).size = Vector2(16, 3)
	cam.position = Vector3(0, 0, 30) # The outer windows at 13 degrees: their middles show the back wall.
	cam.look_at(Vector3.ZERO)
	img = await _image()
	var reds := 0
	var blues := 0
	var line := ""
	for i in 8:
		var c := _at(img, Vector3(-7.0 + 2.0 * i, 0, 0))
		if _is(c, RED, 0.96):
			reds += 1
			line += "R"
		elif _is(c, BLUE, 0.96):
			blues += 1
			line += "B"
		else:
			line += "?"
	print("  8 windows: ", line)
	_check(reds + blues == 8, "every window shows a back wall of the atlas (%s)" % line)
	_check(reds > 0 and blues > 0, "both rooms of the atlas are used (%s)" % line)

	# 6. Curtains and blinds on the same row.
	mat.interior_curtain_color = Color(0.75, 0.7, 0.6)
	var beige := func(c: Color) -> bool: return c.r > 0.03 and c.r >= c.g and c.g > c.b and c.g > c.r * 0.4 # Not the green walls, not the red back wall.
	mat.interior_curtains = 1.0
	img = await _image()
	var curtained := 0
	line = ""
	for i in 8:
		var c := _at(img, Vector3(-7.92 + 2.0 * i, 0, 0)) # 4 % in from the window's left edge.
		curtained += 1 if beige.call(c) else 0
		line += "C" if beige.call(c) else "?"
		if not beige.call(c): print("    window %d: %s" % [i, _cs(c)])
	print("  curtains: ", line)
	_check(curtained == 8, "curtains at the side edge of every window (%s)" % line)
	mat.interior_curtains = 0.0
	mat.interior_blinds = 1.0
	img = await _image()
	var blinded := 0
	line = ""
	for i in 8:
		var c := Color(0, 0, 0)
		for k in 5: # Over a slat's period (3 m / 14), 7 .. 14 % down from the window's top.
			c += _at(img, Vector3(-7.0 + 2.0 * i, 1.29 - 0.05 * k, 0)) / 5.0
		var room := Color(0.9, 0.9, 0.9) # The ceiling seen there without the blinds.
		var is_room := _is(c, room, 0.96)
		blinded += 0 if is_room else 1
		line += "?" if is_room else "B"
	print("  blinds: ", line)
	_check(blinded == 8, "blinds near the top of every window (%s)" % line)
	mat.interior_blinds = 0.0

	if fails.is_empty():
		print("interior_check ok")
	else:
		print("interior_check FAILED: ", fails)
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
