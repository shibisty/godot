/**************************************************************************/
/*  fsr3_upscaler.cpp                                                     */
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

#include "fsr3_upscaler.h"

#include "core/templates/pair.h"
#include "servers/rendering/renderer_rd/shaders/effects/fsr3/fsr3_upscaler_accumulate_pass.glsl.gen.h"
#include "servers/rendering/renderer_rd/shaders/effects/fsr3/fsr3_upscaler_autogen_reactive_pass.glsl.gen.h"
#include "servers/rendering/renderer_rd/shaders/effects/fsr3/fsr3_upscaler_debug_view_pass.glsl.gen.h"
#include "servers/rendering/renderer_rd/shaders/effects/fsr3/fsr3_upscaler_luma_instability_pass.glsl.gen.h"
#include "servers/rendering/renderer_rd/shaders/effects/fsr3/fsr3_upscaler_luma_pyramid_pass.glsl.gen.h"
#include "servers/rendering/renderer_rd/shaders/effects/fsr3/fsr3_upscaler_prepare_inputs_pass.glsl.gen.h"
#include "servers/rendering/renderer_rd/shaders/effects/fsr3/fsr3_upscaler_prepare_reactivity_pass.glsl.gen.h"
#include "servers/rendering/renderer_rd/shaders/effects/fsr3/fsr3_upscaler_rcas_pass.glsl.gen.h"
#include "servers/rendering/renderer_rd/shaders/effects/fsr3/fsr3_upscaler_shading_change_pass.glsl.gen.h"
#include "servers/rendering/renderer_rd/shaders/effects/fsr3/fsr3_upscaler_shading_change_pyramid_pass.glsl.gen.h"
#include "servers/rendering/renderer_rd/storage_rd/material_storage.h"
#include "servers/rendering/renderer_rd/uniform_set_cache_rd.h"

#include <cstddef>
#include <initializer_list>

// The FSR 3.1 host library (thirdparty/amd-fsr3) is compiled into this translation unit, inside "namespace FFX3":
// its types and functions share names with FSR 2 (thirdparty/amd-fsr2), which Godot links as well. The standard
// headers it uses are included first, outside the namespace, so that their include guards leave the copies inside
// the namespace empty. This file is kept out of the SCU batches (see scu_builders.py) because the library's macros
// would clash with FSR 2's.

#include <math.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

#include <algorithm>
#include <cfloat>
#include <cmath>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <mutex>
#include <shared_mutex>

#ifndef FFX_GCC
#define FFX_GCC // Only decides whether symbols are exported, which Godot doesn't need.
#endif

#if defined(__clang__)
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Weverything"
#elif defined(__GNUC__)
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wall"
#pragma GCC diagnostic ignored "-Wextra"
#pragma GCC diagnostic ignored "-Wunused-function"
#pragma GCC diagnostic ignored "-Wunused-variable"
#pragma GCC diagnostic ignored "-Wunused-but-set-variable"
#pragma GCC diagnostic ignored "-Wunknown-pragmas"
#pragma GCC diagnostic ignored "-Wsign-compare"
#pragma GCC diagnostic ignored "-Wmissing-field-initializers"
#pragma GCC diagnostic ignored "-Wshadow"
#elif defined(_MSC_VER)
#pragma warning(push, 0)
#endif

namespace FFX3 {
#include "thirdparty/amd-fsr3/ffx_assert.cpp"
#include "thirdparty/amd-fsr3/ffx_fsr3upscaler.cpp"
#include "thirdparty/amd-fsr3/ffx_message.cpp"
#include "thirdparty/amd-fsr3/ffx_object_management.cpp"
} // namespace FFX3

#if defined(__clang__)
#pragma clang diagnostic pop
#elif defined(__GNUC__)
#pragma GCC diagnostic pop
#elif defined(_MSC_VER)
#pragma warning(pop)
#endif

using namespace RendererRD;
using namespace FFX3;

#define FSR3_UBO_RING_BUFFER_SIZE 64
#define FSR3_UBO_SIZE 256 // Bytes; the largest block (cbFSR3Upscaler with Godot's reprojection matrix) is 224.
#define FSR3_CB_STAGING_SIZE 16
#define FSR3_POINT_SAMPLER_BINDING 1000
#define FSR3_LINEAR_SAMPLER_BINDING 1001

struct FSR3Binding {
	uint32_t slot;
	const wchar_t *name;
};

struct FSR3Pass;

struct FSR3PipelineVariant {
	RID shader;
	RID pipeline;
	const FSR3Pass *pass = nullptr;
};

struct FSR3Pass {
	ShaderRD *shader = nullptr;
	RID shader_version;
	bool has_fp16_variant = false; // Variant +1 (or +2 for the accumulate pass) defines FFX_HALF.
	bool fp16_allowed = true;
	FSR3PipelineVariant variants[4];
	LocalVector<FSR3Binding> srvs;
	LocalVector<FSR3Binding> uavs;
	LocalVector<FSR3Binding> cbs;
	// Storage images the GLSL declares but the library has no resource for (bound to a 1x1 R32F placeholder).
	LocalVector<uint32_t> placeholder_uavs;
};

struct FSR3UpscalerEffect::Device {
	FSR3Pass passes[FFX_FSR3UPSCALER_PASS_COUNT];
	FfxDeviceCapabilities capabilities = {};
	RID point_clamp_sampler;
	RID linear_clamp_sampler;

	struct {
		Fsr3UpscalerPrepareInputsPassShaderRD prepare_inputs;
		Fsr3UpscalerLumaPyramidPassShaderRD luma_pyramid;
		Fsr3UpscalerShadingChangePyramidPassShaderRD shading_change_pyramid;
		Fsr3UpscalerShadingChangePassShaderRD shading_change;
		Fsr3UpscalerPrepareReactivityPassShaderRD prepare_reactivity;
		Fsr3UpscalerLumaInstabilityPassShaderRD luma_instability;
		Fsr3UpscalerAccumulatePassShaderRD accumulate;
		Fsr3UpscalerRcasPassShaderRD rcas;
		Fsr3UpscalerDebugViewPassShaderRD debug_view;
		Fsr3UpscalerAutogenReactivePassShaderRD autogen_reactive;
	} shaders;
};

namespace RendererRD {

class FSR3UpscalerContext {
public:
	struct Resources {
		LocalVector<RID> rids;
		LocalVector<bool> owned;
		LocalVector<LocalVector<RID>> mip_slice_rids;
		LocalVector<FfxResourceDescription> descriptions;
		LocalVector<uint32_t> dynamic_list;
		LocalVector<uint32_t> free_list;

		uint32_t add(RID p_rid, bool p_owned, const FfxResourceDescription &p_description) {
			uint32_t index;
			if (free_list.is_empty()) {
				index = rids.size();
				rids.resize(index + 1);
				owned.resize(index + 1);
				mip_slice_rids.resize(index + 1);
				descriptions.resize(index + 1);
			} else {
				index = free_list[free_list.size() - 1];
				free_list.resize(free_list.size() - 1);
			}
			rids[index] = p_rid;
			owned[index] = p_owned;
			mip_slice_rids[index].clear();
			descriptions[index] = p_description;
			if (!p_owned) {
				dynamic_list.push_back(index);
			}
			return index;
		}

		void remove(uint32_t p_index) {
			ERR_FAIL_UNSIGNED_INDEX(p_index, rids.size());
			RenderingDevice *rd = RD::get_singleton();
			for (RID &slice : mip_slice_rids[p_index]) {
				if (slice.is_valid()) {
					rd->free_rid(slice);
				}
			}
			mip_slice_rids[p_index].clear();
			if (owned[p_index] && rids[p_index].is_valid()) {
				rd->free_rid(rids[p_index]);
			}
			rids[p_index] = RID();
			owned[p_index] = false;
			descriptions[p_index] = {};
			dynamic_list.erase(p_index);
			free_list.push_back(p_index);
		}

		bool is_valid(int32_t p_index) const {
			return p_index >= 0 && uint32_t(p_index) < rids.size() && rids[p_index].is_valid();
		}
	};

	// A compute job, reduced to what RD needs (FfxGpuJobDescription is tens of kilobytes).
	struct Job {
		FfxGpuJobType type = FFX_GPU_JOB_COMPUTE;
		// Clear / copy.
		int32_t target = -1;
		int32_t source = -1;
		float color[4] = {};
		// Compute.
		const FSR3PipelineVariant *pipeline = nullptr;
		uint32_t dimensions[3] = {};
		LocalVector<Pair<uint32_t, int32_t>> srvs; // Slot, resource.
		struct UAV {
			uint32_t slot;
			int32_t resource;
			uint32_t mip;
		};
		LocalVector<UAV> uavs;
		struct CB {
			uint32_t slot;
			uint32_t size; // In 32-bit entries.
			const uint32_t *data;
		};
		LocalVector<CB> cbs;
	};

	FSR3UpscalerEffect::Device *device = nullptr;
	Resources resources;
	LocalVector<Job> jobs;
	RID ubo_ring[FSR3_UBO_RING_BUFFER_SIZE];
	uint32_t ubo_ring_index = 0;
	uint32_t cb_staging[FSR3_CB_STAGING_SIZE][FSR3_UBO_SIZE / sizeof(uint32_t)] = {};
	uint32_t cb_staging_index = 0;

	// Resources the application owns in FSR 3.1 (shared with frame generation): dilated depth / motion vectors and
	// the reconstructed previous nearest depth.
	RID dilated_depth;
	RID dilated_motion_vectors;
	RID reconstructed_prev_nearest_depth;
	RID placeholder_uav;

	FfxFsr3UpscalerContextDescription fsr_desc = {};
	FfxFsr3UpscalerContext *fsr_context = nullptr; // About 4 MB: allocated on the heap.
	bool created = false;
	bool first_dispatch = true;

	~FSR3UpscalerContext() {
		if (created) {
			ffxFsr3UpscalerContextDestroy(fsr_context);
		}
		if (fsr_context) {
			memfree(fsr_context);
		}
		RenderingDevice *rd = RD::get_singleton();
		for (RID &ubo : ubo_ring) { // Left over when the context creation failed half way.
			if (ubo.is_valid()) {
				rd->free_rid(ubo);
				ubo = RID();
			}
		}
		for (uint32_t i = 0; i < resources.rids.size(); i++) {
			if (resources.rids[i].is_valid()) {
				resources.remove(i);
			}
		}
		for (RID rid : { dilated_depth, dilated_motion_vectors, reconstructed_prev_nearest_depth, placeholder_uav }) {
			if (rid.is_valid()) {
				rd->free_rid(rid);
			}
		}
	}
};

} // namespace RendererRD

static FSR3UpscalerContext &fsr3_context(FfxInterface *p_interface) {
	return *reinterpret_cast<FSR3UpscalerContext *>(p_interface->scratchBuffer);
}

static RD::TextureType fsr3_texture_type(FfxResourceType p_type) {
	switch (p_type) {
		case FFX_RESOURCE_TYPE_TEXTURE1D:
			return RD::TEXTURE_TYPE_1D;
		case FFX_RESOURCE_TYPE_TEXTURE2D:
			return RD::TEXTURE_TYPE_2D;
		case FFX_RESOURCE_TYPE_TEXTURE3D:
			return RD::TEXTURE_TYPE_3D;
		default:
			return RD::TEXTURE_TYPE_MAX;
	}
}

static FfxResourceType fsr3_resource_type(RD::TextureType p_type) {
	switch (p_type) {
		case RD::TEXTURE_TYPE_1D:
			return FFX_RESOURCE_TYPE_TEXTURE1D;
		case RD::TEXTURE_TYPE_3D:
			return FFX_RESOURCE_TYPE_TEXTURE3D;
		default:
			return FFX_RESOURCE_TYPE_TEXTURE2D;
	}
}

static const struct {
	FfxSurfaceFormat ffx;
	RD::DataFormat rd;
} fsr3_formats[] = {
	{ FFX_SURFACE_FORMAT_R32G32B32A32_FLOAT, RD::DATA_FORMAT_R32G32B32A32_SFLOAT },
	{ FFX_SURFACE_FORMAT_R32G32B32A32_TYPELESS, RD::DATA_FORMAT_R32G32B32A32_SFLOAT },
	{ FFX_SURFACE_FORMAT_R16G16B16A16_FLOAT, RD::DATA_FORMAT_R16G16B16A16_SFLOAT },
	{ FFX_SURFACE_FORMAT_R16G16B16A16_TYPELESS, RD::DATA_FORMAT_R16G16B16A16_SFLOAT },
	{ FFX_SURFACE_FORMAT_R32G32_FLOAT, RD::DATA_FORMAT_R32G32_SFLOAT },
	{ FFX_SURFACE_FORMAT_R32_UINT, RD::DATA_FORMAT_R32_UINT },
	{ FFX_SURFACE_FORMAT_R8G8B8A8_UNORM, RD::DATA_FORMAT_R8G8B8A8_UNORM },
	{ FFX_SURFACE_FORMAT_R8G8B8A8_TYPELESS, RD::DATA_FORMAT_R8G8B8A8_UNORM },
	{ FFX_SURFACE_FORMAT_R11G11B10_FLOAT, RD::DATA_FORMAT_B10G11R11_UFLOAT_PACK32 },
	{ FFX_SURFACE_FORMAT_R16G16_FLOAT, RD::DATA_FORMAT_R16G16_SFLOAT },
	{ FFX_SURFACE_FORMAT_R16G16_UINT, RD::DATA_FORMAT_R16G16_UINT },
	{ FFX_SURFACE_FORMAT_R16_FLOAT, RD::DATA_FORMAT_R16_SFLOAT },
	{ FFX_SURFACE_FORMAT_R16_UINT, RD::DATA_FORMAT_R16_UINT },
	{ FFX_SURFACE_FORMAT_R16_UNORM, RD::DATA_FORMAT_R16_UNORM },
	{ FFX_SURFACE_FORMAT_R16_SNORM, RD::DATA_FORMAT_R16_SNORM },
	{ FFX_SURFACE_FORMAT_R8_UNORM, RD::DATA_FORMAT_R8_UNORM },
	{ FFX_SURFACE_FORMAT_R8_UINT, RD::DATA_FORMAT_R8_UINT },
	{ FFX_SURFACE_FORMAT_R8G8_UNORM, RD::DATA_FORMAT_R8G8_UNORM },
	{ FFX_SURFACE_FORMAT_R32_FLOAT, RD::DATA_FORMAT_R32_SFLOAT },
};

static RD::DataFormat fsr3_rd_format(FfxSurfaceFormat p_format) {
	for (const auto &f : fsr3_formats) {
		if (f.ffx == p_format) {
			return f.rd;
		}
	}
	return RD::DATA_FORMAT_MAX;
}

static FfxSurfaceFormat fsr3_ffx_format(RD::DataFormat p_format) {
	for (const auto &f : fsr3_formats) {
		if (f.rd == p_format) {
			return f.ffx;
		}
	}
	return FFX_SURFACE_FORMAT_UNKNOWN;
}

// FfxInterface callbacks.

static FfxVersionNumber fsr3_get_sdk_version(FfxInterface *p_interface) {
	return FFX_SDK_MAKE_VERSION(1, 1, 4);
}

static FfxErrorCode fsr3_get_effect_gpu_memory_usage(FfxInterface *p_interface, FfxUInt32 p_effect_context_id, FfxEffectMemoryUsage *r_usage) {
	*r_usage = {};
	return FFX_OK;
}

static FfxErrorCode fsr3_create_backend_context(FfxInterface *p_interface, FfxEffect p_effect, FfxEffectBindlessConfig *p_bindless_config, FfxUInt32 *r_effect_context_id) {
	FSR3UpscalerContext &ctx = fsr3_context(p_interface);
	for (uint32_t i = 0; i < FSR3_UBO_RING_BUFFER_SIZE; i++) {
		ctx.ubo_ring[i] = RD::get_singleton()->uniform_buffer_create(FSR3_UBO_SIZE);
		ERR_FAIL_COND_V(ctx.ubo_ring[i].is_null(), FFX_ERROR_BACKEND_API_ERROR);
	}
	*r_effect_context_id = 0; // One effect per interface.
	return FFX_OK;
}

static FfxErrorCode fsr3_get_device_capabilities(FfxInterface *p_interface, FfxDeviceCapabilities *r_capabilities) {
	*r_capabilities = fsr3_context(p_interface).device->capabilities;
	return FFX_OK;
}

static FfxErrorCode fsr3_destroy_backend_context(FfxInterface *p_interface, FfxUInt32 p_effect_context_id) {
	FSR3UpscalerContext &ctx = fsr3_context(p_interface);
	for (uint32_t i = 0; i < FSR3_UBO_RING_BUFFER_SIZE; i++) {
		if (ctx.ubo_ring[i].is_valid()) {
			RD::get_singleton()->free_rid(ctx.ubo_ring[i]);
			ctx.ubo_ring[i] = RID();
		}
	}
	return FFX_OK;
}

static FfxErrorCode fsr3_create_resource(FfxInterface *p_interface, const FfxCreateResourceDescription *p_desc, FfxUInt32 p_effect_context_id, FfxResourceInternal *r_resource) {
	// The upscaler only asks for default-heap textures.
	ERR_FAIL_COND_V(p_desc->heapType != FFX_HEAP_TYPE_DEFAULT, FFX_ERROR_INVALID_ARGUMENT);
	FfxResourceDescription res_desc = p_desc->resourceDescription;
	ERR_FAIL_COND_V(res_desc.type != FFX_RESOURCE_TYPE_TEXTURE1D && res_desc.type != FFX_RESOURCE_TYPE_TEXTURE2D && res_desc.type != FFX_RESOURCE_TYPE_TEXTURE3D, FFX_ERROR_INVALID_ARGUMENT);

	if (res_desc.mipCount == 0) {
		res_desc.mipCount = uint32_t(1 + std::floor(std::log2(MAX(MAX(res_desc.width, res_desc.height), res_desc.depth))));
	}

	RD::TextureFormat tf;
	tf.texture_type = fsr3_texture_type(res_desc.type);
	tf.format = fsr3_rd_format(res_desc.format);
	ERR_FAIL_COND_V(tf.format == RD::DATA_FORMAT_MAX, FFX_ERROR_INVALID_ARGUMENT);
	tf.width = res_desc.width;
	tf.height = res_desc.height;
	tf.depth = MAX(res_desc.depth, 1u);
	tf.mipmaps = res_desc.mipCount;
	tf.usage_bits = RD::TEXTURE_USAGE_SAMPLING_BIT | RD::TEXTURE_USAGE_CAN_UPDATE_BIT;
	if (res_desc.usage & FFX_RESOURCE_USAGE_UAV) {
		tf.usage_bits |= RD::TEXTURE_USAGE_STORAGE_BIT | RD::TEXTURE_USAGE_CAN_COPY_FROM_BIT | RD::TEXTURE_USAGE_CAN_COPY_TO_BIT;
	}

	Vector<Vector<uint8_t>> initial_data;
	const FfxResourceInitData &init = p_desc->initData;
	if (init.type == FFX_RESOURCE_INIT_DATA_TYPE_BUFFER || init.type == FFX_RESOURCE_INIT_DATA_TYPE_VALUE) {
		// Only single-mip 1x1 defaults and the 128x1 Lanczos table are initialized, with exactly their size in bytes.
		Vector<uint8_t> bytes;
		bytes.resize(init.size);
		if (init.type == FFX_RESOURCE_INIT_DATA_TYPE_BUFFER) {
			memcpy(bytes.ptrw(), init.buffer, init.size);
		} else {
			memset(bytes.ptrw(), init.value, init.size);
		}
		ERR_FAIL_COND_V(tf.mipmaps != 1, FFX_ERROR_INVALID_ARGUMENT);
		initial_data.push_back(bytes);
	}

	RID texture = RD::get_singleton()->texture_create(tf, RD::TextureView(), initial_data);
	ERR_FAIL_COND_V(texture.is_null(), FFX_ERROR_BACKEND_API_ERROR);
	if (p_desc->name) {
		RD::get_singleton()->set_resource_name(texture, String(p_desc->name));
	}

	r_resource->internalIndex = fsr3_context(p_interface).resources.add(texture, true, res_desc);
	return FFX_OK;
}

static FfxErrorCode fsr3_register_resource(FfxInterface *p_interface, const FfxResource *p_resource, FfxUInt32 p_effect_context_id, FfxResourceInternal *r_resource) {
	if (p_resource->resource == nullptr) {
		r_resource->internalIndex = -1;
		return FFX_OK;
	}
	const RID &rid = *reinterpret_cast<const RID *>(p_resource->resource);
	ERR_FAIL_COND_V(rid.is_null(), FFX_ERROR_INVALID_ARGUMENT);
	r_resource->internalIndex = fsr3_context(p_interface).resources.add(rid, false, p_resource->description);
	return FFX_OK;
}

static FfxResource fsr3_get_resource(FfxInterface *p_interface, FfxResourceInternal p_resource) {
	FSR3UpscalerContext &ctx = fsr3_context(p_interface);
	FfxResource res = {};
	if (ctx.resources.is_valid(p_resource.internalIndex)) {
		res.resource = &ctx.resources.rids[p_resource.internalIndex];
		res.description = ctx.resources.descriptions[p_resource.internalIndex];
		res.state = FFX_RESOURCE_STATE_COMPUTE_READ;
	}
	return res;
}

static FfxErrorCode fsr3_unregister_resources(FfxInterface *p_interface, FfxCommandList p_command_list, FfxUInt32 p_effect_context_id) {
	FSR3UpscalerContext &ctx = fsr3_context(p_interface);
	LocalVector<uint32_t> dynamic_list(ctx.resources.dynamic_list);
	for (uint32_t index : dynamic_list) {
		ctx.resources.remove(index);
	}
	return FFX_OK;
}

static FfxErrorCode fsr3_register_static_resource(FfxInterface *p_interface, const FfxStaticResourceDescription *p_desc, FfxUInt32 p_effect_context_id) {
	return FFX_ERROR_BACKEND_API_ERROR; // Bindless only; the upscaler doesn't use it.
}

static FfxResourceDescription fsr3_get_resource_description(FfxInterface *p_interface, FfxResourceInternal p_resource) {
	FSR3UpscalerContext &ctx = fsr3_context(p_interface);
	if (ctx.resources.is_valid(p_resource.internalIndex)) {
		return ctx.resources.descriptions[p_resource.internalIndex];
	}
	return {};
}

static FfxErrorCode fsr3_destroy_resource(FfxInterface *p_interface, FfxResourceInternal p_resource, FfxUInt32 p_effect_context_id) {
	// Also reached through ffxSafeReleaseCopyResource() with "index + 1" (the SDK's own backends keep an upload copy
	// next to initialized resources; this one doesn't), so unknown or already released indices are ignored.
	FSR3UpscalerContext &ctx = fsr3_context(p_interface);
	if (ctx.resources.is_valid(p_resource.internalIndex) && ctx.resources.owned[p_resource.internalIndex]) {
		ctx.resources.remove(p_resource.internalIndex);
	}
	return FFX_OK;
}

static FfxErrorCode fsr3_map_resource(FfxInterface *p_interface, FfxResourceInternal p_resource, void **r_ptr) {
	return FFX_ERROR_BACKEND_API_ERROR;
}

static FfxErrorCode fsr3_unmap_resource(FfxInterface *p_interface, FfxResourceInternal p_resource) {
	return FFX_ERROR_BACKEND_API_ERROR;
}

static FfxErrorCode fsr3_stage_constant_buffer(FfxInterface *p_interface, void *p_data, FfxUInt32 p_size, FfxConstantBuffer *r_buffer) {
	FSR3UpscalerContext &ctx = fsr3_context(p_interface);
	ERR_FAIL_COND_V(p_size > FSR3_UBO_SIZE, FFX_ERROR_OUT_OF_RANGE);
	uint32_t *staging = ctx.cb_staging[ctx.cb_staging_index];
	ctx.cb_staging_index = (ctx.cb_staging_index + 1) % FSR3_CB_STAGING_SIZE;
	memset(staging, 0, FSR3_UBO_SIZE);
	memcpy(staging, p_data, p_size);
	r_buffer->num32BitEntries = p_size / sizeof(uint32_t);
	r_buffer->data = staging;
	return FFX_OK;
}

static FfxErrorCode fsr3_create_pipeline(FfxInterface *p_interface, FfxEffect p_effect, FfxPass p_pass, uint32_t p_permutation_options, const FfxPipelineDescription *p_desc, FfxUInt32 p_effect_context_id, FfxPipelineState *r_pipeline) {
	ERR_FAIL_UNSIGNED_INDEX_V(p_pass, uint32_t(FFX_FSR3UPSCALER_PASS_COUNT), FFX_ERROR_INVALID_ARGUMENT);
	FSR3UpscalerEffect::Device &device = *fsr3_context(p_interface).device;
	FSR3Pass &pass = device.passes[p_pass];
	*r_pipeline = {};
	r_pipeline->passId = p_pass;
	if (pass.shader == nullptr) {
		// The TCR autogenerate pass has no GLSL version in the SDK; the upscaler never dispatches it.
		return FFX_OK;
	}

	uint32_t variant = 0;
	const bool fp16 = (p_permutation_options & FSR3UPSCALER_SHADER_PERMUTATION_ALLOW_FP16) && pass.has_fp16_variant && pass.fp16_allowed;
	if (p_pass == FFX_FSR3UPSCALER_PASS_ACCUMULATE || p_pass == FFX_FSR3UPSCALER_PASS_ACCUMULATE_SHARPEN) {
		variant = ((p_permutation_options & FSR3UPSCALER_SHADER_PERMUTATION_ENABLE_SHARPENING) ? 1 : 0) + (fp16 ? 2 : 0);
	} else {
		variant = fp16 ? 1 : 0;
	}

	FSR3PipelineVariant &pv = pass.variants[variant];
	if (pv.pipeline.is_null()) {
		pv.shader = pass.shader->version_get_shader(pass.shader_version, variant);
		ERR_FAIL_COND_V(pv.shader.is_null(), FFX_ERROR_BACKEND_API_ERROR);
		pv.pipeline = RD::get_singleton()->compute_pipeline_create(pv.shader);
		ERR_FAIL_COND_V(pv.pipeline.is_null(), FFX_ERROR_BACKEND_API_ERROR);
	}
	pv.pass = &pass;
	r_pipeline->pipeline = reinterpret_cast<FfxPipeline>(&pv);
	r_pipeline->rootSignature = reinterpret_cast<FfxRootSignature>(&pv);

	ERR_FAIL_COND_V(pass.srvs.size() > FFX_MAX_NUM_SRVS || pass.uavs.size() > FFX_MAX_NUM_UAVS || pass.cbs.size() > FFX_MAX_NUM_CONST_BUFFERS, FFX_ERROR_OUT_OF_RANGE);
	r_pipeline->srvTextureCount = pass.srvs.size();
	for (uint32_t i = 0; i < pass.srvs.size(); i++) {
		r_pipeline->srvTextureBindings[i].slotIndex = pass.srvs[i].slot;
		wcscpy(r_pipeline->srvTextureBindings[i].name, pass.srvs[i].name);
	}
	r_pipeline->uavTextureCount = pass.uavs.size();
	for (uint32_t i = 0; i < pass.uavs.size(); i++) {
		r_pipeline->uavTextureBindings[i].slotIndex = pass.uavs[i].slot;
		wcscpy(r_pipeline->uavTextureBindings[i].name, pass.uavs[i].name);
	}
	r_pipeline->constCount = pass.cbs.size();
	for (uint32_t i = 0; i < pass.cbs.size(); i++) {
		r_pipeline->constantBufferBindings[i].slotIndex = pass.cbs[i].slot;
		wcscpy(r_pipeline->constantBufferBindings[i].name, pass.cbs[i].name);
	}
	wcsncpy(r_pipeline->name, p_desc->name, FFX_RESOURCE_NAME_SIZE - 1);
	return FFX_OK;
}

static FfxErrorCode fsr3_destroy_pipeline(FfxInterface *p_interface, FfxPipelineState *p_pipeline, FfxUInt32 p_effect_context_id) {
	return FFX_OK; // Pipelines belong to the effect (shared by every context) and are freed with it.
}

static FfxErrorCode fsr3_schedule_gpu_job(FfxInterface *p_interface, const FfxGpuJobDescription *p_job) {
	FSR3UpscalerContext &ctx = fsr3_context(p_interface);
	FSR3UpscalerContext::Job job;
	job.type = p_job->jobType;
	switch (p_job->jobType) {
		case FFX_GPU_JOB_CLEAR_FLOAT: {
			job.target = p_job->clearJobDescriptor.target.internalIndex;
			memcpy(job.color, p_job->clearJobDescriptor.color, sizeof(job.color));
		} break;
		case FFX_GPU_JOB_COPY: {
			job.source = p_job->copyJobDescriptor.src.internalIndex;
			job.target = p_job->copyJobDescriptor.dst.internalIndex;
		} break;
		case FFX_GPU_JOB_COMPUTE: {
			const FfxComputeJobDescription &cj = p_job->computeJobDescriptor;
			job.pipeline = reinterpret_cast<const FSR3PipelineVariant *>(cj.pipeline.pipeline);
			ERR_FAIL_NULL_V(job.pipeline, FFX_ERROR_INVALID_ARGUMENT);
			memcpy(job.dimensions, cj.dimensions, sizeof(job.dimensions));
			for (uint32_t i = 0; i < cj.pipeline.srvTextureCount; i++) {
				job.srvs.push_back({ cj.pipeline.srvTextureBindings[i].slotIndex, cj.srvTextures[i].resource.internalIndex });
			}
			for (uint32_t i = 0; i < cj.pipeline.uavTextureCount; i++) {
				job.uavs.push_back({ cj.pipeline.uavTextureBindings[i].slotIndex, cj.uavTextures[i].resource.internalIndex, cj.uavTextures[i].mip });
			}
			for (uint32_t i = 0; i < cj.pipeline.constCount; i++) {
				job.cbs.push_back({ cj.pipeline.constantBufferBindings[i].slotIndex, cj.cbs[i].num32BitEntries, cj.cbs[i].data });
			}
		} break;
		case FFX_GPU_JOB_DISCARD:
		case FFX_GPU_JOB_BARRIER: {
			return FFX_OK; // RD tracks resource usage itself.
		}
		default: {
			ERR_FAIL_V_MSG(FFX_ERROR_INVALID_ARGUMENT, vformat("FSR 3.1: unsupported GPU job type %d.", int(p_job->jobType)));
		}
	}
	ctx.jobs.push_back(job);
	return FFX_OK;
}

static RID fsr3_storage_view(FSR3UpscalerContext &p_ctx, int32_t p_index, uint32_t p_mip) {
	FSR3UpscalerContext::Resources &res = p_ctx.resources;
	const uint32_t mip_count = MAX(res.descriptions[p_index].mipCount, 1u);
	if (mip_count == 1) {
		return res.rids[p_index];
	}
	// Storage images must be single-mip views.
	ERR_FAIL_COND_V(p_mip >= mip_count, RID());
	LocalVector<RID> &slices = res.mip_slice_rids[p_index];
	if (slices.is_empty()) {
		slices.resize(mip_count);
	}
	if (slices[p_mip].is_null()) {
		slices[p_mip] = RD::get_singleton()->texture_create_shared_from_slice(RD::TextureView(), res.rids[p_index], 0, p_mip, 1);
	}
	return slices[p_mip];
}

static FfxErrorCode fsr3_execute_gpu_jobs(FfxInterface *p_interface, FfxCommandList p_command_list, FfxUInt32 p_effect_context_id) {
	FSR3UpscalerContext &ctx = fsr3_context(p_interface);
	RenderingDevice *rd = RD::get_singleton();
	UniformSetCacheRD *uniform_set_cache = UniformSetCacheRD::get_singleton();
	FfxErrorCode result = FFX_OK;

	for (const FSR3UpscalerContext::Job &job : ctx.jobs) {
		if (job.type == FFX_GPU_JOB_CLEAR_FLOAT) {
			if (!ctx.resources.is_valid(job.target)) {
				result = FFX_ERROR_INVALID_ARGUMENT;
				break;
			}
			const FfxResourceDescription &desc = ctx.resources.descriptions[job.target];
			rd->texture_clear(ctx.resources.rids[job.target], Color(job.color[0], job.color[1], job.color[2], job.color[3]), 0, MAX(desc.mipCount, 1u), 0, 1);
		} else if (job.type == FFX_GPU_JOB_COPY) {
			if (!ctx.resources.is_valid(job.source) || !ctx.resources.is_valid(job.target)) {
				result = FFX_ERROR_INVALID_ARGUMENT;
				break;
			}
			const FfxResourceDescription &desc = ctx.resources.descriptions[job.source];
			for (uint32_t mip = 0; mip < MAX(desc.mipCount, 1u); mip++) {
				rd->texture_copy(ctx.resources.rids[job.source], ctx.resources.rids[job.target], Vector3(), Vector3(), Vector3(MAX(desc.width >> mip, 1u), MAX(desc.height >> mip, 1u), MAX(desc.depth, 1u)), mip, mip, 0, 0);
			}
		} else if (job.type == FFX_GPU_JOB_COMPUTE) {
			thread_local LocalVector<RD::Uniform> uniforms;
			uniforms.clear();
			for (const Pair<uint32_t, int32_t> &srv : job.srvs) {
				if (!ctx.resources.is_valid(srv.second)) {
					result = FFX_ERROR_INVALID_ARGUMENT;
					break;
				}
				uniforms.push_back(RD::Uniform(RD::UNIFORM_TYPE_TEXTURE, srv.first, ctx.resources.rids[srv.second]));
			}
			for (const FSR3UpscalerContext::Job::UAV &uav : job.uavs) {
				if (!ctx.resources.is_valid(uav.resource)) {
					result = FFX_ERROR_INVALID_ARGUMENT;
					break;
				}
				RID view = fsr3_storage_view(ctx, uav.resource, uav.mip);
				if (view.is_null()) {
					result = FFX_ERROR_BACKEND_API_ERROR;
					break;
				}
				uniforms.push_back(RD::Uniform(RD::UNIFORM_TYPE_IMAGE, uav.slot, view));
			}
			if (result != FFX_OK) {
				break;
			}
			for (uint32_t slot : job.pipeline->pass->placeholder_uavs) {
				uniforms.push_back(RD::Uniform(RD::UNIFORM_TYPE_IMAGE, slot, ctx.placeholder_uav));
			}
			for (const FSR3UpscalerContext::Job::CB &cb : job.cbs) {
				RID buffer = ctx.ubo_ring[ctx.ubo_ring_index];
				ctx.ubo_ring_index = (ctx.ubo_ring_index + 1) % FSR3_UBO_RING_BUFFER_SIZE;
				rd->buffer_update(buffer, 0, FSR3_UBO_SIZE, cb.data);
				uniforms.push_back(RD::Uniform(RD::UNIFORM_TYPE_UNIFORM_BUFFER, cb.slot, buffer));
			}
			uniforms.push_back(RD::Uniform(RD::UNIFORM_TYPE_SAMPLER, FSR3_POINT_SAMPLER_BINDING, ctx.device->point_clamp_sampler));
			uniforms.push_back(RD::Uniform(RD::UNIFORM_TYPE_SAMPLER, FSR3_LINEAR_SAMPLER_BINDING, ctx.device->linear_clamp_sampler));

			RD::ComputeListID compute_list = rd->compute_list_begin();
			rd->compute_list_bind_compute_pipeline(compute_list, job.pipeline->pipeline);
			rd->compute_list_bind_uniform_set(compute_list, uniform_set_cache->get_cache_vec(job.pipeline->shader, 0, uniforms), 0);
			rd->compute_list_dispatch(compute_list, job.dimensions[0], job.dimensions[1], job.dimensions[2]);
			rd->compute_list_end();
		}
	}

	ctx.jobs.clear();
	return result;
}

static FfxResource fsr3_wrap(RID *p_rid, const wchar_t *p_name) {
	FfxResource res = {};
	if (p_rid == nullptr || p_rid->is_null()) {
		return res;
	}
	RD::TextureFormat tf = RD::get_singleton()->texture_get_format(*p_rid);
	res.resource = p_rid;
	res.description.type = fsr3_resource_type(tf.texture_type);
	res.description.format = fsr3_ffx_format(tf.format);
	res.description.width = tf.width;
	res.description.height = tf.height;
	res.description.depth = tf.depth;
	res.description.mipCount = tf.mipmaps;
	res.description.flags = FFX_RESOURCE_FLAGS_NONE;
	res.description.usage = (tf.usage_bits & RD::TEXTURE_USAGE_STORAGE_BIT) ? FFX_RESOURCE_USAGE_UAV : FFX_RESOURCE_USAGE_READ_ONLY;
	res.state = FFX_RESOURCE_STATE_COMPUTE_READ;
	wcsncpy(res.name, p_name, FFX_RESOURCE_NAME_SIZE - 1);
	return res;
}

// Godot can't reflect binding names, so these mirror the FSR3UPSCALER_BIND_* defines of each
// thirdparty/amd-fsr3/shaders/ffx_fsr3upscaler_*_pass.glsl (with low resolution motion vectors), under the names the
// upscaler's binding tables use (ffx_fsr3upscaler.cpp). They must be revised whenever the library is updated: a slot
// mismatch shows up as a uniform set error, a name mismatch fails context creation (and the E24 doctest).
static void fsr3_fill_layouts(FSR3Pass *r_passes) {
	auto layout = [&](FfxFsr3UpscalerPass p_pass, bool p_fp16_variant, std::initializer_list<FSR3Binding> p_srvs, std::initializer_list<FSR3Binding> p_uavs, std::initializer_list<FSR3Binding> p_cbs) {
		FSR3Pass &pass = r_passes[p_pass];
		pass.has_fp16_variant = p_fp16_variant;
		pass.srvs.clear();
		pass.uavs.clear();
		pass.cbs.clear();
		pass.placeholder_uavs.clear();
		for (const FSR3Binding &b : p_srvs) {
			pass.srvs.push_back(b);
		}
		for (const FSR3Binding &b : p_uavs) {
			pass.uavs.push_back(b);
		}
		for (const FSR3Binding &b : p_cbs) {
			pass.cbs.push_back(b);
		}
	};

	layout(FFX_FSR3UPSCALER_PASS_PREPARE_INPUTS, true,
			{ { 0, L"r_input_motion_vectors" }, { 1, L"r_input_depth" }, { 2, L"r_input_color_jittered" } },
			{ { 3, L"rw_dilated_motion_vectors" }, { 4, L"rw_dilated_depth" }, { 5, L"rw_reconstructed_previous_nearest_depth" }, { 6, L"rw_farthest_depth" }, { 7, L"rw_current_luma" } },
			{ { 8, L"cbFSR3Upscaler" } });

	layout(FFX_FSR3UPSCALER_PASS_LUMA_PYRAMID, false,
			{ { 0, L"r_current_luma" }, { 1, L"r_farthest_depth" } },
			{ { 2, L"rw_spd_global_atomic" }, { 3, L"rw_frame_info" }, { 4, L"rw_spd_mip0" }, { 5, L"rw_spd_mip1" }, { 6, L"rw_spd_mip2" }, { 7, L"rw_spd_mip3" }, { 8, L"rw_spd_mip4" }, { 9, L"rw_spd_mip5" }, { 10, L"rw_farthest_depth_mip1" } },
			{ { 11, L"cbFSR3Upscaler" }, { 12, L"cbSPD" } });

	layout(FFX_FSR3UPSCALER_PASS_SHADING_CHANGE_PYRAMID, false,
			{ { 0, L"r_current_luma" }, { 1, L"r_previous_luma" }, { 2, L"r_dilated_motion_vectors" }, { 3, L"r_input_exposure" } },
			{ { 4, L"rw_spd_global_atomic" }, { 5, L"rw_spd_mip0" }, { 6, L"rw_spd_mip1" }, { 7, L"rw_spd_mip2" }, { 8, L"rw_spd_mip3" }, { 9, L"rw_spd_mip4" }, { 10, L"rw_spd_mip5" } },
			{ { 11, L"cbFSR3Upscaler" }, { 12, L"cbSPD" } });

	layout(FFX_FSR3UPSCALER_PASS_SHADING_CHANGE, true,
			{ { 0, L"r_spd_mips" } },
			{ { 1, L"rw_shading_change" } },
			{ { 2, L"cbFSR3Upscaler" } });

	layout(FFX_FSR3UPSCALER_PASS_PREPARE_REACTIVITY, true,
			{ { 0, L"r_reconstructed_previous_nearest_depth" }, { 1, L"r_dilated_motion_vectors" }, { 2, L"r_dilated_depth" }, { 3, L"r_reactive_mask" }, { 4, L"r_transparency_and_composition_mask" }, { 5, L"r_accumulation" }, { 6, L"r_shading_change" }, { 7, L"r_current_luma" }, { 8, L"r_input_exposure" } },
			{ { 9, L"rw_dilated_reactive_masks" }, { 10, L"rw_new_locks" }, { 11, L"rw_accumulation" } },
			{ { 12, L"cbFSR3Upscaler" } });

	layout(FFX_FSR3UPSCALER_PASS_LUMA_INSTABILITY, true,
			{ { 0, L"r_input_exposure" }, { 1, L"r_dilated_reactive_masks" }, { 2, L"r_dilated_motion_vectors" }, { 3, L"r_frame_info" }, { 4, L"r_luma_history" }, { 5, L"r_farthest_depth_mip1" }, { 6, L"r_current_luma" } },
			{ { 7, L"rw_luma_history" }, { 8, L"rw_luma_instability" } },
			{ { 9, L"cbFSR3Upscaler" } });

	layout(FFX_FSR3UPSCALER_PASS_ACCUMULATE, true,
			{ { 0, L"r_input_exposure" }, { 1, L"r_dilated_reactive_masks" }, { 2, L"r_dilated_motion_vectors" }, { 3, L"r_internal_upscaled_color" }, { 4, L"r_lanczos_lut" }, { 5, L"r_farthest_depth_mip1" }, { 6, L"r_current_luma" }, { 7, L"r_luma_instability" }, { 8, L"r_input_color_jittered" } },
			{ { 9, L"rw_internal_upscaled_color" }, { 10, L"rw_upscaled_output" }, { 11, L"rw_new_locks" } },
			{ { 12, L"cbFSR3Upscaler" } });

	layout(FFX_FSR3UPSCALER_PASS_RCAS, false,
			{ { 0, L"r_input_exposure" }, { 1, L"r_rcas_input" } },
			{ { 2, L"rw_upscaled_output" } },
			{ { 3, L"cbFSR3Upscaler" }, { 4, L"cbRCAS" } });

	layout(FFX_FSR3UPSCALER_PASS_DEBUG_VIEW, false,
			{ { 0, L"r_dilated_reactive_masks" }, { 1, L"r_dilated_motion_vectors" }, { 2, L"r_dilated_depth" }, { 3, L"r_internal_upscaled_color" }, { 4, L"r_input_exposure" } },
			{ { 5, L"rw_upscaled_output" } },
			{ { 6, L"cbFSR3Upscaler" } });

	layout(FFX_FSR3UPSCALER_PASS_GENERATE_REACTIVE, true,
			{ { 0, L"r_input_opaque_only" }, { 1, L"r_input_color_jittered" } },
			{ { 2, L"rw_output_autoreactive" } },
			{ { 4, L"cbFSR3Upscaler" }, { 5, L"cbGenerateReactive" } });
	// FSR3UPSCALER_BIND_UAV_AUTOCOMPOSITION: written by the GLSL, deprecated (no resource) in the library.
	r_passes[FFX_FSR3UPSCALER_PASS_GENERATE_REACTIVE].placeholder_uavs.push_back(3);

	// The sharpening variant of the accumulate pass shares its shader (variants 1 and 3), see fsr3_create_pipeline().
	FSR3Pass &sharpen = r_passes[FFX_FSR3UPSCALER_PASS_ACCUMULATE_SHARPEN];
	const FSR3Pass &accumulate = r_passes[FFX_FSR3UPSCALER_PASS_ACCUMULATE];
	sharpen.has_fp16_variant = accumulate.has_fp16_variant;
	sharpen.srvs = accumulate.srvs;
	sharpen.uavs = accumulate.uavs;
	sharpen.cbs = accumulate.cbs;
	sharpen.placeholder_uavs = accumulate.placeholder_uavs;
}

// Every binding name must be one of the upscaler's (patchResourceBindings() fails otherwise).
static String fsr3_check_layouts() {
	FSR3Pass passes[FFX_FSR3UPSCALER_PASS_COUNT];
	fsr3_fill_layouts(passes);
	auto known = [](const ResourceBinding *p_table, uint32_t p_count, const wchar_t *p_name) {
		for (uint32_t i = 0; i < p_count; i++) {
			if (wcscmp(p_table[i].name, p_name) == 0) {
				return true;
			}
		}
		return false;
	};
	String errors;
	for (uint32_t p = 0; p < FFX_FSR3UPSCALER_PASS_COUNT; p++) {
		if (p == FFX_FSR3UPSCALER_PASS_TCR_AUTOGENERATE) {
			continue;
		}
		if (passes[p].cbs.is_empty()) {
			errors += vformat("pass %d: no bindings; ", p);
		}
		for (const FSR3Binding &b : passes[p].srvs) {
			if (!known(srvTextureBindingTable, _countof(srvTextureBindingTable), b.name)) {
				errors += vformat("pass %d: unknown SRV %s; ", p, String(b.name));
			}
		}
		for (const FSR3Binding &b : passes[p].uavs) {
			if (!known(uavTextureBindingTable, _countof(uavTextureBindingTable), b.name)) {
				errors += vformat("pass %d: unknown UAV %s; ", p, String(b.name));
			}
		}
		for (const FSR3Binding &b : passes[p].cbs) {
			if (!known(constantBufferBindingTable, _countof(constantBufferBindingTable), b.name)) {
				errors += vformat("pass %d: unknown CB %s; ", p, String(b.name));
			}
		}
	}
	return errors;
}

// Godot's addition to the constant buffer (0002-godot-fsr3-options.patch) must match the std140 layout of
// cbFSR3Upscaler in ffx_fsr3upscaler_callbacks_glsl.h: the matrix starts at byte 160.
static_assert(offsetof(Fsr3UpscalerConstants, reprojectionMatrix) == 160);
static_assert(sizeof(Fsr3UpscalerConstants) == 224);
static_assert(sizeof(Fsr3UpscalerConstants) <= FSR3_UBO_SIZE);

// Effect.

FSR3UpscalerEffect::FSR3UpscalerEffect() {
	device = memnew(Device);
	RenderingDevice *rd = RD::get_singleton();

	FfxDeviceCapabilities &caps = device->capabilities;
	caps.maximumSupportedShaderModel = FFX_SHADER_MODEL_5_1; // No wave64 / SM 6.6 permutations: one GLSL source per pass.
	caps.waveLaneCountMin = 32;
	caps.waveLaneCountMax = 32;
	caps.fp16Supported = rd->has_feature(RD::SUPPORTS_HALF_FLOAT);
	caps.raytracingSupported = false;

	const String defines =
			"\n#define FFX_GPU\n"
			"\n#define FFX_GLSL 1\n"
			"\n#define FFX_FSR3UPSCALER_OPTION_LOW_RESOLUTION_MOTION_VECTORS 1\n"
			"\n#define FFX_FSR3UPSCALER_OPTION_HDR_COLOR_INPUT 1\n"
			"\n#define FFX_FSR3UPSCALER_OPTION_INVERTED_DEPTH 1\n"
			"\n#define FFX_FSR3UPSCALER_OPTION_GODOT_REACTIVE_MASK_CLAMP 1\n"
			"\n#define FFX_FSR3UPSCALER_OPTION_GODOT_DERIVE_INVALID_MOTION_VECTORS 1\n";

	Vector<String> modes_single;
	modes_single.push_back("");
	Vector<String> modes_fp16;
	modes_fp16.push_back("");
	modes_fp16.push_back("\n#define FFX_HALF 1\n");
	Vector<String> modes_accumulate;
	modes_accumulate.push_back("");
	modes_accumulate.push_back("\n#define FFX_FSR3UPSCALER_OPTION_APPLY_SHARPENING 1\n");
	modes_accumulate.push_back("\n#define FFX_HALF 1\n");
	modes_accumulate.push_back("\n#define FFX_HALF 1\n#define FFX_FSR3UPSCALER_OPTION_APPLY_SHARPENING 1\n");

	fsr3_fill_layouts(device->passes);
	auto shader = [&](FfxFsr3UpscalerPass p_pass, ShaderRD *p_shader, const Vector<String> &p_modes) {
		FSR3Pass &pass = device->passes[p_pass];
		pass.shader = p_shader;
		p_shader->initialize(p_modes, defines);
		pass.shader_version = p_shader->version_create();
	};
	shader(FFX_FSR3UPSCALER_PASS_PREPARE_INPUTS, &device->shaders.prepare_inputs, modes_fp16);
	shader(FFX_FSR3UPSCALER_PASS_LUMA_PYRAMID, &device->shaders.luma_pyramid, modes_single);
	shader(FFX_FSR3UPSCALER_PASS_SHADING_CHANGE_PYRAMID, &device->shaders.shading_change_pyramid, modes_single);
	shader(FFX_FSR3UPSCALER_PASS_SHADING_CHANGE, &device->shaders.shading_change, modes_fp16);
	shader(FFX_FSR3UPSCALER_PASS_PREPARE_REACTIVITY, &device->shaders.prepare_reactivity, modes_fp16);
	shader(FFX_FSR3UPSCALER_PASS_LUMA_INSTABILITY, &device->shaders.luma_instability, modes_fp16);
	shader(FFX_FSR3UPSCALER_PASS_ACCUMULATE, &device->shaders.accumulate, modes_accumulate);
	shader(FFX_FSR3UPSCALER_PASS_RCAS, &device->shaders.rcas, modes_single);
	shader(FFX_FSR3UPSCALER_PASS_DEBUG_VIEW, &device->shaders.debug_view, modes_single);
	shader(FFX_FSR3UPSCALER_PASS_GENERATE_REACTIVE, &device->shaders.autogen_reactive, modes_fp16);
	{
		FSR3Pass &sharpen = device->passes[FFX_FSR3UPSCALER_PASS_ACCUMULATE_SHARPEN];
		const FSR3Pass &accumulate = device->passes[FFX_FSR3UPSCALER_PASS_ACCUMULATE];
		sharpen.shader = accumulate.shader;
		sharpen.shader_version = accumulate.shader_version;
	}
	// Same as FSR 2: the FP16 accumulate pass is slower on NVIDIA (occupancy, VRAM throughput).
	const bool fp16_accumulate = rd->get_device_vendor_name() != "NVIDIA";
	device->passes[FFX_FSR3UPSCALER_PASS_ACCUMULATE].fp16_allowed = fp16_accumulate;
	device->passes[FFX_FSR3UPSCALER_PASS_ACCUMULATE_SHARPEN].fp16_allowed = fp16_accumulate;

	RD::SamplerState state;
	state.mag_filter = RD::SAMPLER_FILTER_NEAREST;
	state.min_filter = RD::SAMPLER_FILTER_NEAREST;
	state.mip_filter = RD::SAMPLER_FILTER_NEAREST;
	state.repeat_u = RD::SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE;
	state.repeat_v = RD::SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE;
	state.repeat_w = RD::SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE;
	state.min_lod = -1000.0f;
	state.max_lod = 1000.0f;
	state.anisotropy_max = 1.0;
	device->point_clamp_sampler = rd->sampler_create(state);
	state.mag_filter = RD::SAMPLER_FILTER_LINEAR;
	state.min_filter = RD::SAMPLER_FILTER_LINEAR;
	state.mip_filter = RD::SAMPLER_FILTER_LINEAR;
	device->linear_clamp_sampler = rd->sampler_create(state);
}

FSR3UpscalerEffect::~FSR3UpscalerEffect() {
	RenderingDevice *rd = RD::get_singleton();
	rd->free_rid(device->point_clamp_sampler);
	rd->free_rid(device->linear_clamp_sampler);
	for (uint32_t i = 0; i < FFX_FSR3UPSCALER_PASS_COUNT; i++) {
		FSR3Pass &pass = device->passes[i];
		if (pass.shader == nullptr || i == FFX_FSR3UPSCALER_PASS_ACCUMULATE_SHARPEN) {
			continue; // The sharpening pass borrows the accumulate pass' shader.
		}
		// Pipelines are freed together with their shader.
		pass.shader->version_free(pass.shader_version);
	}
	memdelete(device);
}

FSR3UpscalerContext *FSR3UpscalerEffect::create_context(Size2i p_internal_size, Size2i p_target_size) {
	ERR_FAIL_COND_V(p_internal_size.x <= 0 || p_internal_size.y <= 0 || p_target_size.x <= 0 || p_target_size.y <= 0, nullptr);
	RenderingDevice *rd = RD::get_singleton();

	FSR3UpscalerContext *context = memnew(FSR3UpscalerContext);
	context->device = device;
	context->fsr_context = reinterpret_cast<FfxFsr3UpscalerContext *>(memalloc(sizeof(FfxFsr3UpscalerContext)));

	FfxFsr3UpscalerContextDescription &desc = context->fsr_desc;
	desc.flags = FFX_FSR3UPSCALER_ENABLE_HIGH_DYNAMIC_RANGE | FFX_FSR3UPSCALER_ENABLE_DEPTH_INVERTED;
	desc.maxRenderSize = { uint32_t(p_internal_size.x), uint32_t(p_internal_size.y) };
	desc.maxUpscaleSize = { uint32_t(p_target_size.x), uint32_t(p_target_size.y) };
	desc.fpMessage = nullptr;

	FfxInterface &iface = desc.backendInterface;
	iface.fpGetSDKVersion = fsr3_get_sdk_version;
	iface.fpGetEffectGpuMemoryUsage = fsr3_get_effect_gpu_memory_usage;
	iface.fpCreateBackendContext = fsr3_create_backend_context;
	iface.fpGetDeviceCapabilities = fsr3_get_device_capabilities;
	iface.fpDestroyBackendContext = fsr3_destroy_backend_context;
	iface.fpCreateResource = fsr3_create_resource;
	iface.fpRegisterResource = fsr3_register_resource;
	iface.fpGetResource = fsr3_get_resource;
	iface.fpUnregisterResources = fsr3_unregister_resources;
	iface.fpRegisterStaticResource = fsr3_register_static_resource;
	iface.fpGetResourceDescription = fsr3_get_resource_description;
	iface.fpDestroyResource = fsr3_destroy_resource;
	iface.fpMapResource = fsr3_map_resource;
	iface.fpUnmapResource = fsr3_unmap_resource;
	iface.fpStageConstantBufferDataFunc = fsr3_stage_constant_buffer;
	iface.fpCreatePipeline = fsr3_create_pipeline;
	iface.fpDestroyPipeline = fsr3_destroy_pipeline;
	iface.fpScheduleGpuJob = fsr3_schedule_gpu_job;
	iface.fpExecuteGpuJobs = fsr3_execute_gpu_jobs;
	iface.scratchBuffer = context;
	iface.scratchBufferSize = sizeof(FSR3UpscalerContext);
	iface.device = device;

	// The shared surfaces (ffxFsr3UpscalerGetSharedResourceDescriptions(): dilated depth R32F, dilated motion vectors
	// RG16F and reconstructed previous nearest depth R32UI, all at the maximum render size) are owned by the caller.
	auto make_shared = [&](RD::DataFormat p_format, const String &p_name) {
		RD::TextureFormat tf;
		tf.texture_type = RD::TEXTURE_TYPE_2D;
		tf.format = p_format;
		tf.width = p_internal_size.x;
		tf.height = p_internal_size.y;
		tf.usage_bits = RD::TEXTURE_USAGE_SAMPLING_BIT | RD::TEXTURE_USAGE_STORAGE_BIT | RD::TEXTURE_USAGE_CAN_COPY_TO_BIT | RD::TEXTURE_USAGE_CAN_COPY_FROM_BIT;
		RID rid = rd->texture_create(tf, RD::TextureView());
		if (rid.is_valid()) {
			rd->set_resource_name(rid, p_name);
		}
		return rid;
	};
	context->dilated_depth = make_shared(RD::DATA_FORMAT_R32_SFLOAT, "FSR3 Dilated Depth");
	context->dilated_motion_vectors = make_shared(RD::DATA_FORMAT_R16G16_SFLOAT, "FSR3 Dilated Motion Vectors");
	context->reconstructed_prev_nearest_depth = make_shared(RD::DATA_FORMAT_R32_UINT, "FSR3 Reconstructed Previous Nearest Depth");
	{
		RD::TextureFormat tf;
		tf.format = RD::DATA_FORMAT_R32_SFLOAT;
		tf.width = 1;
		tf.height = 1;
		tf.usage_bits = RD::TEXTURE_USAGE_STORAGE_BIT | RD::TEXTURE_USAGE_SAMPLING_BIT;
		context->placeholder_uav = rd->texture_create(tf, RD::TextureView());
	}
	if (context->dilated_depth.is_null() || context->dilated_motion_vectors.is_null() || context->reconstructed_prev_nearest_depth.is_null() || context->placeholder_uav.is_null()) {
		memdelete(context);
		ERR_FAIL_V_MSG(nullptr, "FSR 3.1: couldn't create the shared surfaces.");
	}

	const FfxErrorCode result = ffxFsr3UpscalerContextCreate(context->fsr_context, &desc);
	if (result != FFX_OK) {
		memdelete(context);
		ERR_FAIL_V_MSG(nullptr, vformat("FSR 3.1: context creation failed (error 0x%x).", uint32_t(result)));
	}
	context->created = true;
	return context;
}

void FSR3UpscalerEffect::free_context(FSR3UpscalerContext *p_context) {
	if (p_context) {
		memdelete(p_context);
	}
}

void FSR3UpscalerEffect::upscale(const Parameters &p_params) {
	ERR_FAIL_NULL(p_params.context);
	FSR3UpscalerContext &ctx = *p_params.context;

	// FfxResource keeps pointers to the RIDs until the dispatch returns.
	RID color = p_params.color;
	RID depth = p_params.depth;
	RID velocity = p_params.velocity;
	RID reactive = p_params.reactive;
	RID exposure = p_params.exposure;
	RID output = p_params.output;

	FfxFsr3UpscalerDispatchDescription dispatch = {};
	dispatch.commandList = &ctx; // Unused by this backend, but must not be null for the debug checks.
	dispatch.color = fsr3_wrap(&color, L"color");
	dispatch.depth = fsr3_wrap(&depth, L"depth");
	dispatch.motionVectors = fsr3_wrap(&velocity, L"velocity");
	dispatch.reactive = fsr3_wrap(&reactive, L"reactive");
	dispatch.exposure = fsr3_wrap(&exposure, L"exposure");
	dispatch.transparencyAndComposition = {}; // Not provided by Godot (same as FSR 2).
	dispatch.dilatedDepth = fsr3_wrap(&ctx.dilated_depth, L"dilated_depth");
	dispatch.dilatedMotionVectors = fsr3_wrap(&ctx.dilated_motion_vectors, L"dilated_motion_vectors");
	dispatch.reconstructedPrevNearestDepth = fsr3_wrap(&ctx.reconstructed_prev_nearest_depth, L"reconstructed_prev_nearest_depth");
	dispatch.output = fsr3_wrap(&output, L"output");
	dispatch.jitterOffset.x = p_params.jitter.x;
	dispatch.jitterOffset.y = p_params.jitter.y;
	dispatch.motionVectorScale.x = float(p_params.internal_size.width);
	dispatch.motionVectorScale.y = float(p_params.internal_size.height);
	dispatch.renderSize = { uint32_t(p_params.internal_size.width), uint32_t(p_params.internal_size.height) };
	dispatch.upscaleSize = ctx.fsr_desc.maxUpscaleSize;
	dispatch.enableSharpening = p_params.sharpness > 1e-6f;
	dispatch.sharpness = CLAMP(p_params.sharpness, 0.0f, 1.0f);
	dispatch.frameTimeDelta = p_params.delta_time * 1000.0f; // FSR 3.1 expects milliseconds.
	dispatch.preExposure = 1.0f;
	dispatch.reset = p_params.reset_accumulation || ctx.first_dispatch;
	dispatch.cameraNear = p_params.z_near;
	dispatch.cameraFar = p_params.z_far;
	dispatch.cameraFovAngleVertical = p_params.fovy;
	dispatch.viewSpaceToMetersFactor = 1.0f;
	dispatch.flags = 0;
	RendererRD::MaterialStorage::store_camera(p_params.reprojection, dispatch.reprojectionMatrix);
	ctx.first_dispatch = false;

	const FfxErrorCode result = ffxFsr3UpscalerContextDispatch(ctx.fsr_context, &dispatch);
	ERR_FAIL_COND_MSG(result != FFX_OK, vformat("FSR 3.1: dispatch failed (error 0x%x).", uint32_t(result)));
}

uint32_t FSR3UpscalerEffect::get_sdk_version() {
	return FFX_SDK_MAKE_VERSION(1, 1, 4);
}

String FSR3UpscalerEffect::check_binding_layouts() {
	return fsr3_check_layouts();
}

int32_t FSR3UpscalerEffect::get_jitter_phase_count(int32_t p_render_width, int32_t p_display_width) {
	return ffxFsr3UpscalerGetJitterPhaseCount(p_render_width, p_display_width);
}
