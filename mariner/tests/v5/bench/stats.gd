extends CompositorEffect
# The software raster's counters (triangles, pixels, too large, near plane) when asked for (want = true): one small
# read, so that the bench's frames are not stalled by reading back the visibility buffer.

var want := false
var stats := PackedByteArray()
var shadow_stats := PackedByteArray() # V5a: the same in the shadow passes.

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_OPAQUE

func _render_callback(_type: int, render_data: RenderData) -> void:
	if not want:
		return
	var rb: RenderSceneBuffersRD = render_data.get_render_scene_buffers()
	if rb == null or not rb.has_texture("mariner_swraster", "stats"):
		return
	stats = RenderingServer.get_rendering_device().texture_get_data(rb.get_texture("mariner_swraster", "stats"), 0)
	if rb.has_texture("mariner_swraster", "shadow_stats"):
		shadow_stats = RenderingServer.get_rendering_device().texture_get_data(rb.get_texture("mariner_swraster", "shadow_stats"), 0)
	want = false
