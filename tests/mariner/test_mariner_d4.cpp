/**************************************************************************/
/*  test_mariner_d4.cpp                                                   */
/**************************************************************************/
/*                         This file is part of:                          */
/*                             GODOT ENGINE                               */
/*                        https://godotengine.org                         */
/**************************************************************************/
/* Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md). */
/* Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.                  */
/*                                                                        */
/* Permission is hereby granted, free of charge, to any person obtaining  */
/* a copy of this software and associated documentation files (the        */
/* "Software"), to deal in the Software without restriction, including    */
/* without limitation the rights to use, copy, modify, merge, publish,    */
/* distribute, sublicense, and/or sell copies of the Software, and to     */
/* permit persons to whom the Software is furnished to do so, subject to  */
/* the following conditions:                                              */
/*                                                                        */
/* The above copyright notice and this permission notice shall be         */
/* included in all copies or substantial portions of the Software.        */
/*                                                                        */
/* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,        */
/* EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF     */
/* MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. */
/* IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY   */
/* CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,   */
/* TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE      */
/* SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.                 */
/**************************************************************************/

#include "tests/test_macros.h"

TEST_FORCE_LINK(test_mariner_d4)

#ifdef RD_ENABLED

#include "servers/rendering/renderer_rd/forward_clustered/render_raytracing.h"
#include "servers/rendering/rendering_device.h"

#include "modules/modules_enabled.gen.h" // For glslang.

#ifdef MODULE_GLSLANG_ENABLED
#include "modules/glslang/shader_compile.h"
#endif

// Mariner engine patch D4: the raytracing scene's mesh buffers are buffer device addresses on Vulkan and on D3D12
// (Godot 4.8 has them there: the descriptor heap index in the high bits), read as uvec2 buffer references
// (pathtracer_scene_inc.glsl rt_load()); E5d had an array of storage buffers. The instance record keeps its layout:
// four 64-bit addresses, then the rest at the same offsets.

namespace TestMarinerD4 {

using RD = RenderingDevice;

TEST_CASE("[Mariner][D4] Instance record: four 64-bit addresses at the start, 128 bytes") {
	using RT_InstanceData = RendererSceneRenderImplementation::RT_InstanceData;
	CHECK(sizeof(RT_InstanceData) == 128);
	CHECK(offsetof(RT_InstanceData, vertex_address) == 0);
	CHECK(offsetof(RT_InstanceData, attribute_address) == 8);
	CHECK(offsetof(RT_InstanceData, index_address) == 16);
	CHECK(offsetof(RT_InstanceData, multimesh_address) == 24);
	CHECK(offsetof(RT_InstanceData, vertex_count) == 32);
}

#ifdef MODULE_GLSLANG_ENABLED
static const char *BDA_GLSL = R"(#version 450
#extension GL_EXT_buffer_reference : require
#extension GL_EXT_buffer_reference_uvec2 : require
#ifdef RT_BDA_WATERFALL
#extension GL_KHR_shader_subgroup_ballot : require
#endif
layout(local_size_x = 64) in;
layout(buffer_reference, std430, buffer_reference_align = 4) readonly buffer RTWords {
	uint v[];
};
struct GeometryData {
	uvec2 vertex_address;
	uvec2 attribute_address;
	uvec2 index_address;
	uvec2 multimesh_address;
	uint vertex_count;
};
layout(set = 0, binding = 0, std430) restrict readonly buffer Instances {
	GeometryData data[];
} instances;
layout(set = 0, binding = 1, std430) restrict writeonly buffer Result {
	uint v[];
} result;
bool rt_none(uvec2 p_address) {
	return p_address.x == 0u && p_address.y == 0u;
}
uint rt_load(uvec2 p_address, uint p_word) {
#ifdef RT_BDA_WATERFALL
	uint value = 0u;
	for (;;) {
		uvec2 first = subgroupBroadcastFirst(p_address);
		if (first == p_address) {
			value = RTWords(first).v[p_word];
			break;
		}
	}
	return value;
#else
	return RTWords(p_address).v[p_word];
#endif
}
void main() {
	uint i = gl_GlobalInvocationID.x;
	GeometryData g = instances.data[i & 15u];
	result.v[i] = rt_none(g.index_address) ? i : rt_load(g.index_address, i) + rt_load(g.vertex_address, i * 3u);
}
)";

static Vector<uint8_t> compile_bda_shader(bool p_waterfall, String &r_error) {
	String source = BDA_GLSL;
	if (p_waterfall) {
		source = source.replace("#version 450\n", "#version 450\n#define RT_BDA_WATERFALL\n");
	}
	return compile_glslang_shader(RD::SHADER_STAGE_COMPUTE, source, RD::SHADER_LANGUAGE_VULKAN_VERSION_1_1, RD::SHADER_SPIRV_VERSION_1_3, &r_error);
}

TEST_CASE("[Mariner][D4] uvec2 buffer references compile, with and without the waterfall loop") {
	for (bool waterfall : { false, true }) {
		String error;
		const Vector<uint8_t> spirv = compile_bda_shader(waterfall, error);
		INFO(error);
		INFO(String(waterfall ? "with RT_BDA_WATERFALL" : "without RT_BDA_WATERFALL"));
		CHECK(spirv.size() > 0);
		// SpvCapabilityPhysicalStorageBufferAddresses (5347): the references are physical pointers, no descriptors.
		bool has_capability = false;
		const uint32_t *w = reinterpret_cast<const uint32_t *>(spirv.ptr());
		const uint32_t count = spirv.size() / 4;
		for (uint32_t i = 5; i < count;) {
			const uint32_t op = w[i] & 0xFFFF;
			const uint32_t len = w[i] >> 16;
			if (op == 17 && len >= 2 && w[i + 1] == 5347) { // OpCapability.
				has_capability = true;
			}
			if (len == 0) {
				break;
			}
			i += len;
		}
		CHECK(has_capability);
	}
}
#endif

} // namespace TestMarinerD4

#endif // RD_ENABLED
