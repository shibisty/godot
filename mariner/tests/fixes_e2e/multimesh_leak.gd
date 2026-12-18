extends SceneTree
# Fix 2: an indirect MultiMesh keeps a valid command buffer after reallocation and frees it (no leak on exit).
# Prints "mm_check ok" or "mm_check FAIL ..."; the leak itself shows as a "StorageBuffer were leaked" warning at exit.

var fails := PackedStringArray()

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)

func _commands(rd: RenderingDevice, mm: RID) -> PackedInt32Array:
	var cb := RenderingServer.multimesh_get_command_buffer_rd_rid(mm)
	if not cb.is_valid():
		return PackedInt32Array()
	return rd.buffer_get_data(cb).to_int32_array()

func _initialize() -> void:
	var rd := RenderingServer.get_rendering_device()
	var box := BoxMesh.new()
	var mesh := box.get_rid()
	var iterations := int(OS.get_environment("MM_ITERATIONS")) if OS.has_environment("MM_ITERATIONS") else 200
	for i in iterations:
		var mm := RenderingServer.multimesh_create()
		RenderingServer.multimesh_allocate_data(mm, 16, RenderingServer.MULTIMESH_TRANSFORM_3D, false, false, true)
		RenderingServer.multimesh_set_mesh(mm, mesh)
		var c := _commands(rd, mm)
		_check(c.size() == 5 and c[0] == 36 and c[1] == 0, "set_mesh: %s" % c)
		# Reallocate (as Terra does when the capacity grows): the command buffer must survive.
		RenderingServer.multimesh_allocate_data(mm, 64 + i, RenderingServer.MULTIMESH_TRANSFORM_3D, false, false, true)
		c = _commands(rd, mm)
		_check(c.size() == 5 and c[0] == 36, "after reallocation: %s" % c)
		RenderingServer.multimesh_set_visible_instances(mm, 7)
		c = _commands(rd, mm)
		_check(c.size() == 5 and c[1] == 7, "visible instances: %s" % c)
		RenderingServer.multimesh_allocate_data(mm, 8, RenderingServer.MULTIMESH_TRANSFORM_3D, false, false, true)
		c = _commands(rd, mm)
		_check(c.size() == 5 and c[1] == 7, "visible kept (clamped to 8): %s" % c)
		# Switching indirect off drops the buffer.
		RenderingServer.multimesh_allocate_data(mm, 8, RenderingServer.MULTIMESH_TRANSFORM_3D, false, false, false)
		_check(not RenderingServer.multimesh_get_command_buffer_rd_rid(mm).is_valid(), "indirect off keeps a buffer")
		RenderingServer.multimesh_allocate_data(mm, 8, RenderingServer.MULTIMESH_TRANSFORM_3D, false, false, true)
		# Stock-Godot workaround in scripts (Terra): free the buffer before the multimesh - must not error or double free.
		if i % 2 == 0:
			rd.free_rid(RenderingServer.multimesh_get_command_buffer_rd_rid(mm))
		RenderingServer.free_rid(mm)
	print("mm_check %s (%d iterations)%s" % ["ok" if fails.is_empty() else "FAIL", iterations, "" if fails.is_empty() else ": " + "; ".join(fails.slice(0, 5))])
	quit()
