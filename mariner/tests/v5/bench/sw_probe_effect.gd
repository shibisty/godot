extends CompositorEffect
# Diagnostics for v5/sw_resolve (bench/sw_resolve_diag.gd -- probe): after the opaque pass of a software view, copies
# its visibility buffer (texture_get_data_async, no stall) and prints how many pixels the raster wrote:
#   probe <view> frame <n>: depth <pixels>, payload <pixels>

var tag := ""

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_OPAQUE

func _render_callback(_type: int, render_data: RenderData) -> void:
	var rb := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	if rb == null:
		return
	var frame := Engine.get_frames_drawn()
	if not rb.has_texture("mariner_swraster", "payload"):
		print("probe %s frame %d: no visibility buffer" % [tag, frame])
		return
	var rd := RenderingServer.get_rendering_device()
	var counts := {}
	var t := tag
	for nm in ["depth", "payload"]:
		var tex := rb.get_texture("mariner_swraster", nm)
		var stride := 4 if nm == "depth" else 16
		rd.texture_get_data_async(tex, 0, func(data: PackedByteArray) -> void:
			var words := data.to_int32_array()
			var step := stride / 4
			var n := 0
			for i in range(0, words.size(), step):
				if words[i] != 0:
					n += 1
			counts[nm] = n
			if counts.size() == 2:
				print("probe %s frame %d: depth %d, payload %d" % [t, frame, counts["depth"], counts["payload"]]))
