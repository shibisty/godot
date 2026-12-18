extends SceneTree
# Fix 1: a GDScript lambda waiting in a RenderingDevice readback when the game quits must not corrupt the heap.
# Each frame: buffer_get_data_async() with a lambda; on frame N quit right after a request, so it is still pending.

var rd: RenderingDevice
var buf: RID
var frames := 0
var answered := 0

func _initialize() -> void:
	rd = RenderingServer.get_rendering_device()
	var data := PackedByteArray()
	data.resize(4096)
	buf = rd.storage_buffer_create(data.size(), data)

func _finalize() -> void:
	rd.free_rid(buf)

func _process(_delta: float) -> bool:
	frames += 1
	var captured := frames
	rd.buffer_get_data_async(buf, func(bytes: PackedByteArray) -> void:
		answered += 1
		if bytes.size() != 4096 or captured < 0:
			print("bad size"))
	if frames == 30:
		print("lambda_exit: frames %d answered %d, quitting with a request pending" % [frames, answered])
		quit()
	return false
