extends SceneTree
# E7 / E7b: mesh shaders drawn on Vulkan and Direct3D 12 (on D3D12 the mesh pipeline's stages are SPIR-V -> HLSL
# (SPIRV-Cross) -> DXIL (DXC, dxcompiler.dll next to the executable)).
#   godot --path . --rendering-driver vulkan -s mesh_shader.gd     -> "mesh_shader_check ok"
#   godot --path . --rendering-driver d3d12 -s mesh_shader.gd      -> the same
# Four quads (red, green, blue, yellow) in the quadrants of a 64 x 64 target, positions and colors from a storage buffer,
# tinted by push constants:
#   A. mesh stage only, draw_list_draw_mesh_tasks(4);
#   B. task + mesh: two task groups, each emits two mesh groups through the payload; a per-primitive output carries
#      the quad index to the fragment stage (written to alpha);
#   C. B through draw_list_draw_mesh_tasks_indirect();
#   D. B through draw_list_draw_mesh_tasks_indirect_count() (count 1 of at most 4).
# Each image: the quadrant centers have their quad's color (quad 0 at the top left: clip space Y down as on Vulkan),
# the gaps keep the clear color.

const SIZE := 64

const MESH_ONLY := """#version 450
#extension GL_EXT_mesh_shader : require
layout(local_size_x = 1) in;
layout(triangles, max_vertices = 4, max_primitives = 2) out;
struct Quad {
	vec4 rect;
	vec4 color;
};
layout(set = 0, binding = 0, std430) restrict readonly buffer Quads {
	Quad quads[];
};
layout(push_constant, std430) uniform Params {
	vec4 tint;
} params;
layout(location = 0) out vec4 v_color[];
void main() {
	Quad q = quads[gl_WorkGroupID.x];
	SetMeshOutputsEXT(4, 2);
	vec2 a = q.rect.xy;
	vec2 b = q.rect.zw;
	gl_MeshVerticesEXT[0].gl_Position = vec4(a.x, a.y, 0.0, 1.0);
	gl_MeshVerticesEXT[1].gl_Position = vec4(b.x, a.y, 0.0, 1.0);
	gl_MeshVerticesEXT[2].gl_Position = vec4(a.x, b.y, 0.0, 1.0);
	gl_MeshVerticesEXT[3].gl_Position = vec4(b.x, b.y, 0.0, 1.0);
	for (int i = 0; i < 4; i++) {
		v_color[i] = q.color * params.tint;
	}
	gl_PrimitiveTriangleIndicesEXT[0] = uvec3(0, 1, 2);
	gl_PrimitiveTriangleIndicesEXT[1] = uvec3(2, 1, 3);
}
"""

const FRAG := """#version 450
layout(location = 0) in vec4 v_color;
layout(location = 0) out vec4 frag_color;
void main() {
	frag_color = v_color;
}
"""

const TASK := """#version 450
#extension GL_EXT_mesh_shader : require
layout(local_size_x = 1) in;
struct Payload {
	uint first;
};
taskPayloadSharedEXT Payload payload;
void main() {
	payload.first = gl_WorkGroupID.x * 2u;
	EmitMeshTasksEXT(2, 1, 1);
}
"""

const MESH_TASK := """#version 450
#extension GL_EXT_mesh_shader : require
layout(local_size_x = 1) in;
layout(triangles, max_vertices = 4, max_primitives = 2) out;
struct Payload {
	uint first;
};
taskPayloadSharedEXT Payload payload;
struct Quad {
	vec4 rect;
	vec4 color;
};
layout(set = 0, binding = 0, std430) restrict readonly buffer Quads {
	Quad quads[];
};
layout(push_constant, std430) uniform Params {
	vec4 tint;
} params;
layout(location = 0) out vec4 v_color[];
layout(location = 1) perprimitiveEXT flat out uint p_quad[];
void main() {
	uint index = payload.first + gl_WorkGroupID.x;
	Quad q = quads[index];
	SetMeshOutputsEXT(4, 2);
	vec2 a = q.rect.xy;
	vec2 b = q.rect.zw;
	gl_MeshVerticesEXT[0].gl_Position = vec4(a.x, a.y, 0.0, 1.0);
	gl_MeshVerticesEXT[1].gl_Position = vec4(b.x, a.y, 0.0, 1.0);
	gl_MeshVerticesEXT[2].gl_Position = vec4(a.x, b.y, 0.0, 1.0);
	gl_MeshVerticesEXT[3].gl_Position = vec4(b.x, b.y, 0.0, 1.0);
	for (int i = 0; i < 4; i++) {
		v_color[i] = q.color * params.tint;
	}
	gl_PrimitiveTriangleIndicesEXT[0] = uvec3(0, 1, 2);
	gl_PrimitiveTriangleIndicesEXT[1] = uvec3(2, 1, 3);
	p_quad[0] = index;
	p_quad[1] = index;
}
"""

const FRAG_TASK := """#version 450
#extension GL_EXT_mesh_shader : require
layout(location = 0) in vec4 v_color;
layout(location = 1) perprimitiveEXT flat in uint p_quad;
layout(location = 0) out vec4 frag_color;
void main() {
	frag_color = vec4(v_color.rgb, float(p_quad + 1u) / 255.0);
}
"""

const COLORS := [Color(1, 0, 0), Color(0, 1, 0), Color(0, 0, 1), Color(1, 1, 0)]

var fails := PackedStringArray()
var rd: RenderingDevice

func _check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FAIL: ", what)

func _shader(stages: Dictionary) -> RID:
	var src := RDShaderSource.new()
	src.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	for k in stages:
		src.set("source_" + k, stages[k])
	var spirv := rd.shader_compile_spirv_from_source(src)
	for k in stages:
		var err: String = spirv.get("compile_error_" + k)
		_check(err.is_empty(), "%s compiles: %s" % [k, err])
	var shader := rd.shader_create_from_spirv(spirv, "mesh_e2e_" + "_".join(stages.keys()))
	_check(shader.is_valid(), "shader %s created" % [stages.keys()])
	return shader

func _render(pipeline: RID, uniform_set: RID, fb: RID, tex: RID, draw: Callable) -> Image:
	var list := rd.draw_list_begin(fb, RenderingDevice.DRAW_CLEAR_COLOR_0, [Color(0.2, 0.2, 0.2, 1.0)])
	rd.draw_list_bind_render_pipeline(list, pipeline)
	rd.draw_list_bind_uniform_set(list, uniform_set, 0)
	var pc := PackedFloat32Array([1.0, 1.0, 1.0, 1.0]).to_byte_array()
	rd.draw_list_set_push_constant(list, pc, pc.size())
	draw.call(list)
	rd.draw_list_end()
	rd.submit()
	rd.sync()
	var data := rd.texture_get_data(tex, 0)
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, data)

func _verify(img: Image, label: String, alpha_index: bool) -> void:
	for i in 4:
		var center := Vector2i((i % 2) * 32 + 16, (i / 2) * 32 + 16)
		var c := img.get_pixelv(center)
		var want: Color = COLORS[i]
		_check(absf(c.r - want.r) < 0.02 and absf(c.g - want.g) < 0.02 and absf(c.b - want.b) < 0.02, "%s: quad %d at %s is %s (got %s)" % [label, i, center, want, c])
		if alpha_index:
			_check(int(round(c.a * 255.0)) == i + 1, "%s: quad %d per-primitive index (alpha %d)" % [label, i, int(round(c.a * 255.0))])
	for p in [Vector2i(1, 1), Vector2i(31, 31), Vector2i(62, 33), Vector2i(33, 62)]:
		var c := img.get_pixelv(p)
		_check(absf(c.r - 0.2) < 0.02 and absf(c.g - 0.2) < 0.02, "%s: gap at %s keeps the clear color (got %s)" % [label, p, c])

func _initialize() -> void:
	rd = RenderingServer.create_local_rendering_device()
	if rd == null:
		print("mesh_shader_check FAIL: no local rendering device")
		quit()
		return
	print("driver: ", RenderingServer.get_current_rendering_driver_name(), " / ", rd.get_device_name())
	if not rd.has_feature(RenderingDevice.SUPPORTS_MESH_SHADER):
		print("mesh_shader_check FAIL: SUPPORTS_MESH_SHADER is false")
		quit()
		return
	print("limits: mesh output vertices %d, primitives %d, task payload %d" % [rd.limit_get(RenderingDevice.LIMIT_MAX_MESH_OUTPUT_VERTICES), rd.limit_get(RenderingDevice.LIMIT_MAX_MESH_OUTPUT_PRIMITIVES), rd.limit_get(RenderingDevice.LIMIT_MAX_TASK_PAYLOAD_SIZE)])

	# Quads: rect in clip space (min, max), color.
	var quads := PackedFloat32Array()
	for i in 4:
		var x0 := float((i % 2) * 32 + 4) / 32.0 - 1.0
		var y0 := float((i / 2) * 32 + 4) / 32.0 - 1.0
		quads.append_array([x0, y0, x0 + 0.75, y0 + 0.75])
		var c: Color = COLORS[i]
		quads.append_array([c.r, c.g, c.b, 1.0])
	var quad_buffer := rd.storage_buffer_create(quads.size() * 4, quads.to_byte_array())

	var tf := RDTextureFormat.new()
	tf.width = SIZE
	tf.height = SIZE
	tf.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
	tf.usage_bits = RenderingDevice.TEXTURE_USAGE_COLOR_ATTACHMENT_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	var tex := rd.texture_create(tf, RDTextureView.new())
	var fb := rd.framebuffer_create([tex])
	var fb_format := rd.framebuffer_get_format(fb)

	var blend := RDPipelineColorBlendState.new()
	blend.attachments.push_back(RDPipelineColorBlendStateAttachment.new())

	var shader_a := _shader({"mesh": MESH_ONLY, "fragment": FRAG})
	var shader_b := _shader({"task": TASK, "mesh": MESH_TASK, "fragment": FRAG_TASK})
	if not fails.is_empty():
		print("mesh_shader_check FAIL: ", "; ".join(fails))
		quit()
		return

	var pipelines := []
	var sets := []
	for shader in [shader_a, shader_b]:
		var p := rd.render_pipeline_create(shader, fb_format, RenderingDevice.INVALID_FORMAT_ID, RenderingDevice.RENDER_PRIMITIVE_TRIANGLES, RDPipelineRasterizationState.new(), RDPipelineMultisampleState.new(), RDPipelineDepthStencilState.new(), blend)
		_check(p.is_valid(), "pipeline created")
		pipelines.append(p)
		var u := RDUniform.new()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.binding = 0
		u.add_id(quad_buffer)
		sets.append(rd.uniform_set_create([u], shader, 0))
	if not fails.is_empty():
		print("mesh_shader_check FAIL: ", "; ".join(fails))
		quit()
		return

	var indirect := PackedInt32Array([2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]).to_byte_array()
	var indirect_buffer := rd.storage_buffer_create(indirect.size(), indirect, RenderingDevice.STORAGE_BUFFER_USAGE_DISPATCH_INDIRECT)
	var count := PackedInt32Array([1]).to_byte_array()
	var count_buffer := rd.storage_buffer_create(count.size(), count, RenderingDevice.STORAGE_BUFFER_USAGE_DISPATCH_INDIRECT)

	var img := _render(pipelines[0], sets[0], fb, tex, func(l): rd.draw_list_draw_mesh_tasks(l, 4, 1, 1))
	_verify(img, "A mesh only", false)
	img = _render(pipelines[1], sets[1], fb, tex, func(l): rd.draw_list_draw_mesh_tasks(l, 2, 1, 1))
	_verify(img, "B task + mesh", true)
	img = _render(pipelines[1], sets[1], fb, tex, func(l): rd.draw_list_draw_mesh_tasks_indirect(l, indirect_buffer, 0, 1, 12))
	_verify(img, "C indirect", true)
	if rd.has_feature(RenderingDevice.SUPPORTS_MESH_SHADER_INDIRECT_COUNT):
		img = _render(pipelines[1], sets[1], fb, tex, func(l): rd.draw_list_draw_mesh_tasks_indirect_count(l, indirect_buffer, 0, count_buffer, 0, 4, 12))
		_verify(img, "D indirect count", true)
	else:
		print("  (no indirect count)")

	for p in pipelines:
		rd.free_rid(p)
	for s in [shader_a, shader_b]:
		rd.free_rid(s)
	rd.free_rid(fb)
	rd.free_rid(tex)
	for b in [quad_buffer, indirect_buffer, count_buffer]:
		rd.free_rid(b)
	rd.free()

	if fails.is_empty():
		print("mesh_shader_check ok")
	else:
		print("mesh_shader_check FAIL: ", "; ".join(fails))
	quit()
