/**************************************************************************/
/*  multimesh_shadow_cull.h                                               */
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

#pragma once

#include "core/math/vector4.h"
#include "servers/rendering/renderer_rd/shaders/effects/multimesh_shadow_cull.glsl.gen.h"
#include "servers/rendering/renderer_rd/storage_rd/mesh_storage.h"
#include "servers/rendering/rendering_device.h"

namespace RendererRD {

// Mariner E14b: per shadow pass instances of indirect multimeshes (MultiMesh.indirect_shadow_culling).
class MultiMeshShadowCull {
	struct PushConstant {
		float planes[4][4];
		float sphere[4];
		uint32_t stride;
		uint32_t source_offset;
		uint32_t section;
		uint32_t capacity;
		uint32_t mode;
		uint32_t surface_count;
		uint32_t sections;
		uint32_t occlusion;
	};
	static_assert(sizeof(PushConstant) == 112);

	MultimeshShadowCullShaderRD shader;
	RID shader_version;
	RID pipeline;
	RID dummy_buffer; // Occlusion bindings of the passes without occlusion culling.

public:
	struct Pass {
		Vector4 planes[4]; // Side planes of the pass in the multimesh's space: inside where dot(xyz, p) + w >= 0.
		uint32_t section = 0;
	};

	// Mariner E25b: occlusion culling of camera sections (see multimesh_shadow_cull.glsl).
	static constexpr uint32_t OCCLUSION_MAX_MIPS = 24;
	struct OcclusionHeader {
		uint32_t mips[OCCLUSION_MAX_MIPS][4];
		uint32_t info[4]; // Mip count, frame, timers, orthogonal.
		float misc[4]; // Z near.
	};
	static_assert(sizeof(OcclusionHeader) == 416);
	struct OcclusionPass {
		float view_rows[3][4];
		float projection[16];
		float aabb_min[4]; // w: 1 to cull by occlusion.
		float aabb_max[4];
	};
	static_assert(sizeof(OcclusionPass) == 144);
	struct Occlusion {
		RID depth_buffer; // Floats: the pyramid.
		RID pass_buffer; // OcclusionHeader followed by OcclusionPass[].
		uint32_t first_pass = 0; // The OcclusionPass of section 0.
		RID timeout_buffer; // Per instance (MeshStorage::MultiMeshShadowCull::timeout_buffer).
	};

	MultiMeshShadowCull();
	~MultiMeshShadowCull();

	// Side planes (left, right, bottom, top) of p_clip (clip from the multimesh's space), normalized, normals inside.
	static void get_side_planes(const Projection &p_clip, Vector4 r_planes[4]);

	// Fills p_sections sections of p_cull: one per pass.
	// p_occlusion: also cull the instances hidden in the depth pyramid (camera sections), nullptr: no.
	void process(const MeshStorage::MultiMeshShadowCull &p_cull, const Pass *p_passes, uint32_t p_pass_count, uint32_t p_sections, const Occlusion *p_occlusion = nullptr);
};

} // namespace RendererRD
