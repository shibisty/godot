extends CompositorEffect
# The cluster LOD counters of the render (Mariner V2 / V3): camera triangles, shadow triangles, camera clusters, shadow clusters;
# shadow pass triangles, shadow pass clusters, shadow requests that did not fit, shadow requests.

var stats := PackedInt32Array([-1, -1, -1, -1, -1, -1, -1, -1])

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_OPAQUE

func _render_callback(_type: int, render_data: RenderData) -> void:
	var rb: RenderSceneBuffersRD = render_data.get_render_scene_buffers()
	if rb == null or not rb.has_texture("mariner_cluster_lod", "stats"):
		return
	var data := RenderingServer.get_rendering_device().texture_get_data(rb.get_texture("mariner_cluster_lod", "stats"), 0)
	for i in mini(8, data.size() / 4):
		stats[i] = data.decode_u32(i * 4)
