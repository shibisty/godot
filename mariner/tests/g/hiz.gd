extends SceneTree
# E13b: the frame's depth pyramid for effects (RenderSceneBuffersRD.get_hiz()).
#   godot --path . --rendering-driver vulkan -s hiz.gd [--rendering-method mobile]   -> "hiz_check ok"
# (Compatibility has no compute shaders: no pyramid; the scene reports it and passes.)
# A box fills the left half of the view near the camera, the sky the right half. A compositor effect (before the transparent pass; Mobile has no post-opaque callback; after the
# opaque pass) asks for the pyramid; read back:
# 1. the first level is the depth buffer: the box's depth where it is, 0 (reverse Z, the far plane) on the sky;
# 2. every level's texel holds the range of the four (or more) below it: r the farthest, g the nearest;
# 3. the last level is 1 x 1: r 0 (the sky is in the view), g the box's nearest depth.

var fails := PackedStringArray()
var vp: SubViewport
var hiz := RID()
var mips := 0
var hiz_size := Vector2i()

class HiZProbe extends CompositorEffect:
	var owner_tree
	func _init() -> void:
		effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	func _render_callback(_type: int, render_data: RenderData) -> void:
		var rb: RenderSceneBuffersRD = render_data.get_render_scene_buffers()
		owner_tree.hiz = rb.get_hiz()
		owner_tree.mips = rb.get_hiz_mipmap_count()
		owner_tree.hiz_size = rb.get_internal_size()

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(100, 60)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4, 10, 1)
	box.mesh = bm
	box.position = Vector3(-2.0, 0, -3)
	vp.add_child(box)
	var probe := HiZProbe.new()
	probe.owner_tree = self
	var comp := Compositor.new()
	comp.compositor_effects = [probe]
	cam.compositor = comp
	_run.call_deferred()

func _run() -> void:
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		print("  Compatibility: no compute shaders, no depth pyramid")
		print("hiz_check ok")
		quit(0)
		return
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	_check(hiz.is_valid(), "the pyramid made")
	if not hiz.is_valid():
		print("hiz_check FAILED: ", fails)
		quit(1)
		return
	var rd := RenderingServer.get_rendering_device()
	var bytes := rd.texture_get_data(hiz, 0)
	var floats := bytes.to_float32_array()
	# The levels one after another: each width x height x 2 floats.
	var levels: Array[PackedFloat32Array] = []
	var sizes: Array[Vector2i] = []
	var s := hiz_size
	var ofs := 0
	for m in mips:
		var n := s.x * s.y * 2
		levels.append(floats.slice(ofs, ofs + n))
		sizes.append(s)
		ofs += n
		s = Vector2i(maxi(s.x / 2, 1), maxi(s.y / 2, 1))
	print("  %d levels from %s, %d floats read (%d expected)" % [mips, hiz_size, floats.size(), ofs])
	_check(floats.size() == ofs, "the mipmap chain's size")
	var l0 := levels[0]
	var w0 := sizes[0].x
	var at := func(l: PackedFloat32Array, w: int, x: int, y: int, c: int) -> float: return l[(y * w + x) * 2 + c]
	var box_d: float = at.call(l0, w0, 10, sizes[0].y / 2, 0)
	var sky_d: float = at.call(l0, w0, w0 - 5, sizes[0].y / 2, 0)
	print("  first level: the box %.4f, the sky %.4f" % [box_d, sky_d])
	_check(box_d > 0.0 and sky_d == 0.0, "the first level is the depth (reverse Z)")
	_check(at.call(l0, w0, 10, 5, 1) == box_d, "the first level: farthest = nearest = the depth")
	# Every level against the one below.
	var bad := 0
	for m in range(1, mips):
		var src := levels[m - 1]
		var ss := sizes[m - 1]
		var ds := sizes[m]
		for y in ds.y:
			for x in ds.x:
				var lo := 1e30
				var hi := -1e30
				var x1 := mini(2 * x + 1 + (ss.x & 1 if x == ds.x - 1 else 0), ss.x - 1)
				var y1 := mini(2 * y + 1 + (ss.y & 1 if y == ds.y - 1 else 0), ss.y - 1)
				for sy in range(2 * y, y1 + 1):
					for sx in range(2 * x, x1 + 1):
						lo = minf(lo, at.call(src, ss.x, sx, sy, 0))
						hi = maxf(hi, at.call(src, ss.x, sx, sy, 1))
				if not is_equal_approx(at.call(levels[m], ds.x, x, y, 0), lo) or not is_equal_approx(at.call(levels[m], ds.x, x, y, 1), hi):
					bad += 1
	_check(bad == 0, "every level the range of the one below (%d wrong)" % bad)
	var top := levels[mips - 1]
	print("  last level %s: farthest %.4f, nearest %.4f" % [sizes[mips - 1], top[0], top[1]])
	_check(sizes[mips - 1] == Vector2i(1, 1), "the last level 1 x 1")
	var nearest := 0.0
	for i in range(1, l0.size(), 2):
		nearest = maxf(nearest, l0[i])
	_check(top[0] == 0.0 and is_equal_approx(top[1], nearest), "the last level: the sky (0) and the box's nearest depth")

	_mshot(vp) # The last frame, for the feature table (MARINER_SHOTS).
	if fails.is_empty():
		print("hiz_check ok")
	else:
		print("hiz_check FAILED: ", fails)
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
