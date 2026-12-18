extends CompositorEffect
# Reads the visibility buffer of the software rasterizer (Mariner V5) after the opaque pass.

var depth := PackedByteArray()
var payload := PackedByteArray()
var stats := PackedByteArray()
var shadow_stats := PackedByteArray() # Mariner V5a: the software raster in shadow passes.
var size := Vector2i()

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_OPAQUE

func _render_callback(_type: int, render_data: RenderData) -> void:
	var rb: RenderSceneBuffersRD = render_data.get_render_scene_buffers()
	if rb == null:
		return
	var rd := RenderingServer.get_rendering_device()
	if rb.has_texture("mariner_swraster", "shadow_stats"):
		shadow_stats = rd.texture_get_data(rb.get_texture("mariner_swraster", "shadow_stats"), 0)
	if not rb.has_texture("mariner_swraster", "depth"):
		return
	size = rb.get_internal_size()
	depth = rd.texture_get_data(rb.get_texture("mariner_swraster", "depth"), 0)
	payload = rd.texture_get_data(rb.get_texture("mariner_swraster", "payload"), 0)
	stats = rd.texture_get_data(rb.get_texture("mariner_swraster", "stats"), 0)
