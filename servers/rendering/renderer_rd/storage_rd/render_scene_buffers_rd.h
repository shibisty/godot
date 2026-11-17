/**************************************************************************/
/*  render_scene_buffers_rd.h                                             */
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

#pragma once

#include "core/math/projection.h"
#include "core/templates/hash_map.h"
#include "core/templates/local_vector.h"
#include "core/templates/safe_refcount.h"
#include "core/variant/typed_array.h"
#include "servers/rendering/renderer_rd/effects/vrs.h"
#include "servers/rendering/renderer_rd/storage_rd/material_storage.h"
#include "servers/rendering/renderer_rd/storage_rd/render_buffer_custom_data_rd.h"
#include "servers/rendering/rendering_device.h"
#include "servers/rendering/storage/render_scene_buffers.h"

#ifdef METAL_ENABLED
#include "servers/rendering/renderer_rd/effects/metal_fx.h"
#endif

#define RB_SCOPE_BUFFERS SNAME("render_buffers")
#define RB_SCOPE_VRS SNAME("VRS")

#define RB_TEXTURE SNAME("texture")
#define RB_TEX_COLOR SNAME("color")
#define RB_TEX_COLOR_MSAA SNAME("color_msaa")
#define RB_TEX_COLOR_UPSCALED SNAME("color_upscaled")
#define RB_TEX_COLOR_SUBSAMPLED SNAME("color_subsampled")
#define RB_TEX_COLOR_MSAA_SUBSAMPLED SNAME("color_msaa_subsampled")
#define RB_TEX_DEPTH SNAME("depth")
#define RB_TEX_DEPTH_MSAA SNAME("depth_msaa")
#define RB_TEX_DEPTH_SUBSAMPLED SNAME("depth_subsampled")
#define RB_TEX_DEPTH_MSAA_SUBSAMPLED SNAME("depth_msaa_subsampled")
#define RB_TEX_VELOCITY SNAME("velocity")
#define RB_TEX_VELOCITY_MSAA SNAME("velocity_msaa")

#define RB_TEX_BLUR_0 SNAME("blur_0")
#define RB_TEX_BLUR_1 SNAME("blur_1")

#define RB_TEX_BACK_COLOR SNAME("back_color")
#define RB_TEX_BACK_DEPTH SNAME("back_depth")

// Mariner: scene color/depth drawn before the late opaque pass (render_mode opaque_late).
#define RB_TEX_OPAQUE_LATE_COLOR SNAME("opaque_late_color")
#define RB_TEX_OPAQUE_LATE_DEPTH SNAME("opaque_late_depth")

class RenderSceneBuffersRD : public RenderSceneBuffers {
	GDCLASS(RenderSceneBuffersRD, RenderSceneBuffers);

private:
	bool upscaler_ready = true; // False while a temporal upscaler (DLSS) cannot produce output yet.
	bool can_be_storage = true;
	bool force_hdr = false;
	uint32_t max_cluster_elements = 512;
	RD::DataFormat preferred_data_format = RD::DATA_FORMAT_MAX;
	RendererRD::VRS *vrs = nullptr;
	uint64_t auto_exposure_version = 1;
	RSE::ViewportVRSMode vrs_mode = RSE::VIEWPORT_VRS_DISABLED;

	// Our render target represents our final destination that we display on screen.
	RID render_target;
	Size2i target_size = Size2i(0, 0);
	uint32_t view_count = 1;

	// The internal size of the textures we render 3D to in case we render at a lower resolution and upscale
	Size2i internal_size = Size2i(0, 0);
	RSE::ViewportScaling3DMode scaling_3d_mode = RSE::VIEWPORT_SCALING_3D_MODE_OFF;
	float fsr_sharpness = 0.2f;
	float texture_mipmap_bias = 0.0f;
	RSE::ViewportAnisotropicFiltering anisotropic_filtering_level = RSE::VIEWPORT_ANISOTROPY_4X;

#ifdef METAL_ENABLED
	RendererRD::MFXSpatialContext *mfx_spatial_context = nullptr;
#endif

	// Aliasing settings
	RSE::ViewportMSAA msaa_3d = RSE::VIEWPORT_MSAA_DISABLED;
	RSE::ViewportScreenSpaceAA screen_space_aa = RSE::VIEWPORT_SCREEN_SPACE_AA_DISABLED;
	bool use_taa = false;
	bool use_debanding = false;
	bool frame_generation = false; // Mariner E3: DLSS Frame Generation requested for this viewport.
	RD::TextureSamples texture_samples = RD::TEXTURE_SAMPLES_1;

	// Named Textures

	struct NTKey {
		StringName context;
		StringName buffer_name;

		bool operator==(const NTKey &p_val) const {
			return (context == p_val.context) && (buffer_name == p_val.buffer_name);
		}

		static uint32_t hash(const NTKey &p_val) {
			uint32_t h = p_val.context.hash();
			h = hash_murmur3_one_32(p_val.buffer_name.hash(), h);
			return hash_fmix32(h);
		}

		NTKey() {}
		NTKey(const StringName &p_context, const StringName &p_texture_name) {
			context = p_context;
			buffer_name = p_texture_name;
		}
	};

	struct NTSliceKey {
		uint32_t layer;
		uint32_t layers;
		uint32_t mipmap;
		uint32_t mipmaps;
		RD::TextureView texture_view;
		RD::TextureSliceType slice_type;

		bool operator==(const NTSliceKey &p_val) const {
			return (layer == p_val.layer) && (layers == p_val.layers) && (mipmap == p_val.mipmap) && (mipmaps == p_val.mipmaps) && (texture_view == p_val.texture_view) && (slice_type == p_val.slice_type);
		}

		static uint32_t hash(const NTSliceKey &p_val) {
			uint32_t h = hash_murmur3_one_32(p_val.layer);
			h = hash_murmur3_one_32(p_val.layers, h);
			h = hash_murmur3_one_32(p_val.mipmap, h);
			h = hash_murmur3_one_32(p_val.mipmaps, h);
			h = hash_murmur3_one_32(p_val.texture_view.format_override, h);
			h = hash_murmur3_one_32(p_val.texture_view.swizzle_r, h);
			h = hash_murmur3_one_32(p_val.texture_view.swizzle_g, h);
			h = hash_murmur3_one_32(p_val.texture_view.swizzle_b, h);
			h = hash_murmur3_one_32(p_val.texture_view.swizzle_a, h);
			h = hash_murmur3_one_32(p_val.slice_type, h);
			return hash_fmix32(h);
		}

		NTSliceKey() {}
		NTSliceKey(uint32_t p_layer, uint32_t p_layers, uint32_t p_mipmap, uint32_t p_mipmaps, RD::TextureView p_texture_view, RD::TextureSliceType p_slice_type) {
			layer = p_layer;
			layers = p_layers;
			mipmap = p_mipmap;
			mipmaps = p_mipmaps;
			texture_view = p_texture_view;
			slice_type = p_slice_type;
		}
	};

	struct NamedTexture {
		// Cache the data used to create our texture
		RD::TextureFormat format;
		bool is_unique; // If marked as unique, we return it into our pool

		// Our texture objects, slices are lazy (i.e. only created when requested).
		RID texture;
		mutable HashMap<NTSliceKey, RID, NTSliceKey> slices;
		Vector<Size2i> sizes;
	};

	mutable HashMap<NTKey, NamedTexture, NTKey> named_textures;
	void update_sizes(NamedTexture &p_named_texture);
	void free_named_texture(NamedTexture &p_named_texture);

	// Data buffers
	mutable HashMap<StringName, Ref<RenderBufferCustomDataRD>> data_buffers;

	// Samplers.
	RendererRD::MaterialStorage::Samplers samplers;

	void update_samplers();

protected:
	static void _bind_methods();

public:
	RenderSceneBuffersRD();
	virtual ~RenderSceneBuffersRD();

	// info from our renderer
	void set_can_be_storage(const bool p_can_be_storage) { can_be_storage = p_can_be_storage; }
	bool get_can_be_storage() const { return can_be_storage; }
	void set_max_cluster_elements(const uint32_t p_max_elements) { max_cluster_elements = p_max_elements; }
	uint32_t get_max_cluster_elements() { return max_cluster_elements; }
	void set_preferred_data_format(const RD::DataFormat p_preferred_data_format) { preferred_data_format = p_preferred_data_format; }
	RD::DataFormat get_preferred_data_format() const { return preferred_data_format; }
	RD::DataFormat get_base_data_format() const { return force_hdr ? RD::DATA_FORMAT_R16G16B16A16_SFLOAT : preferred_data_format; }
	float get_luminance_multiplier() const;
	void set_vrs(RendererRD::VRS *p_vrs) { vrs = p_vrs; }
	RSE::ViewportVRSMode get_vrs_mode() { return vrs_mode; }

	void cleanup();
	virtual void configure(const RenderSceneBuffersConfiguration *p_config) override;
	void configure_for_reflections(const Size2i p_reflection_size);
	virtual void set_fsr_sharpness(float p_fsr_sharpness) override;
	virtual void set_texture_mipmap_bias(float p_texture_mipmap_bias) override;
	virtual void set_anisotropic_filtering_level(RSE::ViewportAnisotropicFiltering p_anisotropic_filtering_level) override;
	virtual void set_use_debanding(bool p_use_debanding) override;

#ifdef METAL_ENABLED
	void ensure_mfx(RendererRD::MFXSpatialEffect *p_effect);
	_FORCE_INLINE_ RendererRD::MFXSpatialContext *get_mfx_spatial_context() const { return mfx_spatial_context; }
#endif

	// Named Textures

	bool has_texture(const StringName &p_context, const StringName &p_texture_name) const;
	RID create_texture(const StringName &p_context, const StringName &p_texture_name, const RD::DataFormat p_data_format, const uint32_t p_usage_bits, const RD::TextureSamples p_texture_samples = RD::TEXTURE_SAMPLES_1, const Size2i p_size = Size2i(0, 0), const uint32_t p_layers = 0, const uint32_t p_mipmaps = 1, bool p_unique = true, bool p_discardable = false);
	RID create_texture_from_format(const StringName &p_context, const StringName &p_texture_name, const RD::TextureFormat &p_texture_format, RD::TextureView p_view = RD::TextureView(), bool p_unique = true);
	RID create_texture_view(const StringName &p_context, const StringName &p_texture_name, const StringName &p_view_name, RD::TextureView p_view = RD::TextureView());
	RID get_texture(const StringName &p_context, const StringName &p_texture_name) const;
	const RD::TextureFormat get_texture_format(const StringName &p_context, const StringName &p_texture_name) const;
	RID get_texture_slice(const StringName &p_context, const StringName &p_texture_name, const uint32_t p_layer, const uint32_t p_mipmap, const uint32_t p_layers = 1, const uint32_t p_mipmaps = 1);
	RID get_texture_slice_view(const StringName &p_context, const StringName &p_texture_name, const uint32_t p_layer, const uint32_t p_mipmap, const uint32_t p_layers = 1, const uint32_t p_mipmaps = 1, RD::TextureView p_view = RD::TextureView());
	Size2i get_texture_slice_size(const StringName &p_context, const StringName &p_texture_name, const uint32_t p_mipmap);

	void clear_context(const StringName &p_context);

	// Allocate shared buffers
	void allocate_blur_textures();

	// Custom data
	bool has_custom_data(const StringName &p_name);
	void set_custom_data(const StringName &p_name, Ref<RenderBufferCustomDataRD> p_data);
	Ref<RenderBufferCustomDataRD> get_custom_data(const StringName &p_name) const;

	// Getters

	_FORCE_INLINE_ RID get_render_target() const { return render_target; }
	_FORCE_INLINE_ uint32_t get_view_count() const { return view_count; }
	_FORCE_INLINE_ Size2i get_internal_size() const { return internal_size; }
	_FORCE_INLINE_ Size2i get_target_size() const { return target_size; }
	_FORCE_INLINE_ RSE::ViewportScaling3DMode get_scaling_3d_mode() const { return scaling_3d_mode; }
	_FORCE_INLINE_ float get_fsr_sharpness() const { return fsr_sharpness; }
	_FORCE_INLINE_ RSE::ViewportMSAA get_msaa_3d() const { return msaa_3d; }
	_FORCE_INLINE_ RD::TextureSamples get_texture_samples() const { return texture_samples; }
	_FORCE_INLINE_ RSE::ViewportScreenSpaceAA get_screen_space_aa() const { return screen_space_aa; }
	_FORCE_INLINE_ bool get_use_taa() const { return use_taa; }
	_FORCE_INLINE_ bool get_use_debanding() const { return use_debanding; }
	_FORCE_INLINE_ bool get_frame_generation() const { return frame_generation; }

	uint64_t get_auto_exposure_version() const { return auto_exposure_version; }
	void set_auto_exposure_version(const uint64_t p_auto_exposure_version) { auto_exposure_version = p_auto_exposure_version; }

	// For our internal textures we provide some easy access methods.

	_FORCE_INLINE_ bool has_internal_texture() const {
		return has_texture(RB_SCOPE_BUFFERS, RB_TEX_COLOR);
	}
	_FORCE_INLINE_ RID get_internal_texture() const {
		return get_texture(RB_SCOPE_BUFFERS, RB_TEX_COLOR);
	}
	_FORCE_INLINE_ RID get_internal_texture(const uint32_t p_layer) {
		return get_texture_slice(RB_SCOPE_BUFFERS, RB_TEX_COLOR, p_layer, 0);
	}
	_FORCE_INLINE_ RID get_internal_texture_reactive(const uint32_t p_layer) {
		RD::TextureView alpha_only_view;
		alpha_only_view.swizzle_r = RD::TEXTURE_SWIZZLE_A;
		alpha_only_view.swizzle_g = RD::TEXTURE_SWIZZLE_A;
		alpha_only_view.swizzle_b = RD::TEXTURE_SWIZZLE_A;
		alpha_only_view.swizzle_a = RD::TEXTURE_SWIZZLE_A;
		return get_texture_slice_view(RB_SCOPE_BUFFERS, RB_TEX_COLOR, p_layer, 0, 1, 1, alpha_only_view);
	}
	_FORCE_INLINE_ RID get_color_msaa() const {
		return get_texture(RB_SCOPE_BUFFERS, RB_TEX_COLOR_MSAA);
	}
	_FORCE_INLINE_ RID get_color_msaa(uint32_t p_layer) {
		return get_texture_slice(RB_SCOPE_BUFFERS, RB_TEX_COLOR_MSAA, p_layer, 0);
	}

	bool has_depth_texture();
	// Mariner E13b: the depth pyramid of the frame (RG32F, r the farthest raw depth, g the nearest; a layer per view,
	// all mipmaps), built from the depth buffer at the first call of the frame (or when p_update).
	RID get_hiz(bool p_update = false);
	uint32_t get_hiz_mipmap_count() const;

	RID get_depth_texture();
	RID get_depth_texture(const uint32_t p_layer);

	RID get_depth_msaa() const {
		return get_texture(RB_SCOPE_BUFFERS, RB_TEX_DEPTH_MSAA);
	}
	RID get_depth_msaa(uint32_t p_layer) {
		return get_texture_slice(RB_SCOPE_BUFFERS, RB_TEX_DEPTH_MSAA, p_layer, 0);
	}

	RID get_color_subsampled();
	RID get_color_msaa_subsampled();
	RID get_depth_subsampled();
	RID get_depth_msaa_subsampled();

	// back buffer (color)
	RID get_back_buffer_texture() const {
		// Prefer returning the dedicated backbuffer color texture if it was created. Return the reused blur texture otherwise.
		if (has_texture(RB_SCOPE_BUFFERS, RB_TEX_BACK_COLOR)) {
			return get_texture(RB_SCOPE_BUFFERS, RB_TEX_BACK_COLOR);
		} else if (has_texture(RB_SCOPE_BUFFERS, RB_TEX_BLUR_0)) {
			return get_texture(RB_SCOPE_BUFFERS, RB_TEX_BLUR_0);
		} else {
			return RID();
		}
	}

	// Upscaled.
	void ensure_upscaled();

	_FORCE_INLINE_ bool get_upscaler_ready() const { return upscaler_ready; }
	_FORCE_INLINE_ void set_upscaler_ready(bool p_ready) { upscaler_ready = p_ready; }

	_FORCE_INLINE_ bool has_upscaled_texture() const {
		return has_texture(RB_SCOPE_BUFFERS, RB_TEX_COLOR_UPSCALED);
	}
	_FORCE_INLINE_ RID get_upscaled_texture() const {
		return get_texture(RB_SCOPE_BUFFERS, RB_TEX_COLOR_UPSCALED);
	}
	_FORCE_INLINE_ RID get_upscaled_texture(const uint32_t p_layer) {
		return get_texture_slice(RB_SCOPE_BUFFERS, RB_TEX_COLOR_UPSCALED, p_layer, 0);
	}

	// Velocity, currently only used by TAA (Clustered) but we'll be using this in other places soon too.

	void ensure_velocity();
	bool has_velocity_buffer(bool p_has_msaa);
	RID get_velocity_buffer(bool p_get_msaa);
	RID get_velocity_buffer(bool p_get_msaa, uint32_t p_layer);

	RID get_velocity_depth_buffer();

	// Samplers adjusted with the mipmap bias that is best fit for the configuration of these render buffers.

	_FORCE_INLINE_ RendererRD::MaterialStorage::Samplers get_samplers() const {
		return samplers;
	}

	_FORCE_INLINE_ static RD::TextureSamples msaa_to_samples(RSE::ViewportMSAA p_msaa) {
		switch (p_msaa) {
			case RSE::VIEWPORT_MSAA_DISABLED:
				return RD::TEXTURE_SAMPLES_1;
			case RSE::VIEWPORT_MSAA_2X:
				return RD::TEXTURE_SAMPLES_2;
			case RSE::VIEWPORT_MSAA_4X:
				return RD::TEXTURE_SAMPLES_4;
			case RSE::VIEWPORT_MSAA_8X:
				return RD::TEXTURE_SAMPLES_8;
			default:
				DEV_ASSERT(false && "Unknown MSAA option.");
				return RD::TEXTURE_SAMPLES_1;
		}
	}

	_FORCE_INLINE_ static RSE::ViewportMSAA samples_to_msaa(RD::TextureSamples p_samples) {
		switch (p_samples) {
			case RD::TEXTURE_SAMPLES_1:
				return RSE::VIEWPORT_MSAA_DISABLED;
			case RD::TEXTURE_SAMPLES_2:
				return RSE::VIEWPORT_MSAA_2X;
			case RD::TEXTURE_SAMPLES_4:
				return RSE::VIEWPORT_MSAA_4X;
			case RD::TEXTURE_SAMPLES_8:
				return RSE::VIEWPORT_MSAA_8X;
			default:
				DEV_ASSERT(false && "Unknown sample count.");
				return RSE::VIEWPORT_MSAA_DISABLED;
		}
	}

	static uint32_t get_color_usage_bits(bool p_resolve, bool p_msaa, bool p_storage);
	static RD::DataFormat get_depth_format(bool p_resolve, bool p_msaa, bool p_storage);
	static RSE::ViewportMSAA get_nearest_supported_msaa(RSE::ViewportMSAA p_msaa, RD::DataFormat p_format, uint32_t p_usage_bits);
	static RSE::ViewportMSAA get_nearest_supported_msaa_3d(RSE::ViewportMSAA p_msaa, bool p_storage);
	static uint32_t get_depth_usage_bits(bool p_resolve, bool p_msaa, bool p_storage);
	static RD::DataFormat get_velocity_format();
	static uint32_t get_velocity_usage_bits(bool p_resolve, bool p_msaa, bool p_storage);
	static RD::DataFormat get_vrs_format();
	static uint32_t get_vrs_usage_bits();

private:
	////////////////////////////////////////////////////////////////////////////////////////////////////////////
	// Our classDB doesn't support calling our normal exposed functions

	RID _create_texture_from_format(const StringName &p_context, const StringName &p_texture_name, const Ref<RDTextureFormat> &p_texture_format, const Ref<RDTextureView> &p_view = Ref<RDTextureView>(), bool p_unique = true);
	RID _create_texture_view(const StringName &p_context, const StringName &p_texture_name, const StringName &p_view_name, const Ref<RDTextureView> p_view = Ref<RDTextureView>());
	Ref<RDTextureFormat> _get_texture_format(const StringName &p_context, const StringName &p_texture_name) const;
	RID _get_texture_slice_view(const StringName &p_context, const StringName &p_texture_name, const uint32_t p_layer, const uint32_t p_mipmap, const uint32_t p_layers = 1, const uint32_t p_mipmaps = 1, const Ref<RDTextureView> p_view = Ref<RDTextureView>());

	// For color and depth as exposed to extensions:
	// - we need separately named functions to access the layer,
	// - we don't output an error for missing buffers but just return an empty RID.
	RID _get_color_texture(bool p_msaa = false) {
		if (p_msaa) {
			if (has_texture(RB_SCOPE_BUFFERS, RB_TEX_COLOR_MSAA)) {
				return get_texture(RB_SCOPE_BUFFERS, RB_TEX_COLOR_MSAA);
			} else {
				return RID();
			}
		} else if (has_internal_texture()) {
			return get_internal_texture();
		} else {
			return RID();
		}
	}

	RID _get_color_layer(const uint32_t p_layer, bool p_msaa = false) {
		if (p_msaa) {
			if (has_texture(RB_SCOPE_BUFFERS, RB_TEX_COLOR_MSAA)) {
				return get_texture_slice(RB_SCOPE_BUFFERS, RB_TEX_COLOR_MSAA, p_layer, 0);
			} else {
				return RID();
			}
		} else if (has_internal_texture()) {
			return get_internal_texture(p_layer);
		} else {
			return RID();
		}
	}

	RID _get_depth_texture(bool p_msaa = false) {
		if (p_msaa) {
			if (has_texture(RB_SCOPE_BUFFERS, RB_TEX_DEPTH_MSAA)) {
				return get_texture(RB_SCOPE_BUFFERS, RB_TEX_DEPTH_MSAA);
			} else {
				return RID();
			}
		} else if (has_depth_texture()) {
			return get_depth_texture();
		} else {
			return RID();
		}
	}

	RID _get_depth_layer(const uint32_t p_layer, bool p_msaa = false) {
		if (p_msaa) {
			if (has_texture(RB_SCOPE_BUFFERS, RB_TEX_DEPTH_MSAA)) {
				return get_texture_slice(RB_SCOPE_BUFFERS, RB_TEX_DEPTH_MSAA, p_layer, 0);
			} else {
				return RID();
			}
		} else if (has_depth_texture()) {
			return get_depth_texture(p_layer);
		} else {
			return RID();
		}
	}

	RID _get_velocity_texture(bool p_msaa = false) {
		if (has_velocity_buffer(p_msaa)) {
			return get_velocity_buffer(p_msaa);
		} else {
			return RID();
		}
	}

	RID _get_velocity_layer(const uint32_t p_layer, bool p_msaa = false) {
		if (has_velocity_buffer(p_msaa)) {
			return get_velocity_buffer(p_msaa, p_layer);
		} else {
			return RID();
		}
	}

#ifndef DISABLE_DEPRECATED

	RID _get_color_texture_bind_compat_80214();
	RID _get_color_layer_bind_compat_80214(const uint32_t p_layer);
	RID _get_depth_texture_bind_compat_80214();
	RID _get_depth_layer_bind_compat_80214(const uint32_t p_layer);
	RID _get_velocity_texture_bind_compat_80214();
	RID _get_velocity_layer_bind_compat_80214(const uint32_t p_layer);

	RID _create_texture_bind_compat_98670(const StringName &p_context, const StringName &p_texture_name, const RD::DataFormat p_data_format, const uint32_t p_usage_bits, const RD::TextureSamples p_texture_samples, const Size2i p_size, const uint32_t p_layers, const uint32_t p_mipmaps, bool p_unique);

	static void _bind_compatibility_methods();

#endif // DISABLE_DEPRECATED

	////////////////////////////////////////////////////////////////////////////////////////////////////////////
	// Everything after this needs to be re-evaluated, this is all old implementation
public:
	struct WeightBuffers {
		RID weight;
		RID fb; // FB with both texture and weight writing into one level lower
	};

	// 2 full size, 2 half size
	WeightBuffers weight_buffers[4]; // Only used in raster

	/* Raytracing scene: TLAS of this viewport's scene and per-instance data, built by the Forward+ renderer at the
	   start of the frame when Viewport.raytracing_scene_enabled is on. Exposed to compositor effects. */

	struct RaytracingScene {
		RID tlas;
		uint32_t tlas_capacity = 0;
		RID instance_buffer; // RT_InstanceData[] (128 bytes each), indexed by the TLAS instance custom index.
		uint32_t instance_buffer_capacity = 0;
		RID material_buffer; // RT_MaterialData[] (96 bytes each), same indexing.
		uint32_t material_buffer_capacity = 0;
		uint32_t instance_count = 0;
		uint64_t frame = UINT64_MAX; // Frame the TLAS was last built in.
		uint64_t scene_hash = 0; // Instances, transforms, BLAS rebuilds / refits and materials of this frame (E5c).
		bool has_dielectrics = false; // Some material is a dielectric medium (E5c path tracer water).

		// Bindless material textures (index 0 is white), copied from the renderer when they change.
		Vector<RID> textures;
		uint64_t textures_version = 0;
		// Mariner E5d: the geometry buffer array (RT_InstanceData buffer indices; index 0 is a dummy).
		Vector<RID> geometry_buffers;
		uint64_t geometry_buffers_version = 0;

		struct TextureSet {
			RID shader;
			uint32_t set = 0;
			uint64_t version = 0;
			RID uniform_set;
		};
		LocalVector<TextureSet> texture_sets;
	} raytracing_scene;

	void free_raytracing_scene();

	bool has_raytracing_scene() const;
	RID get_raytracing_tlas() const;
	RID get_raytracing_instance_buffer() const;
	RID get_raytracing_material_buffer() const;
	uint32_t get_raytracing_instance_count() const;
	TypedArray<RID> get_raytracing_textures() const;
	RID get_raytracing_texture_uniform_set(RID p_shader, uint32_t p_set);
	// Mariner E5d: the array of the meshes' buffers RT_InstanceData indexes (pathtracer_scene_inc.glsl,
	// RT_GEOMETRY_BUFFERS_BINDING), as a uniform of the given binding.
	RD::Uniform get_raytracing_geometry_buffers_uniform(uint32_t p_binding) const;
	TypedArray<RID> get_raytracing_geometry_buffers() const;

	/* Late opaque pass (render_mode opaque_late): copy of the scene color and depth drawn before it, made by the
	   Forward+ renderer in the frames where late opaque surfaces are visible. Exposed to compositor effects. */

	uint64_t opaque_late_frame = UINT64_MAX; // Frame the copy was last made in.
	uint64_t hiz_frame = UINT64_MAX; // Mariner E13b: the frame the depth pyramid was last built in.

	void set_opaque_late_frame(uint64_t p_frame) { opaque_late_frame = p_frame; }
	bool has_opaque_late_textures() const;
	RID get_opaque_late_color(uint32_t p_layer);
	RID get_opaque_late_depth(uint32_t p_layer);

	/* Path tracer accumulation (Mariner E5c, Environment.pathtracing_enabled), owned by the Forward+ renderer. */

	struct Pathtracing {
		RID accum; // RGBA32F: sum of path radiance (rgb) and primary hit coverage (a).
		RID depth; // R32F: depth of the primary hit (0 = sky), copied into the depth buffer every frame.
		Size2i size;
		uint32_t samples = 0; // Samples per pixel accumulated in `accum`.
		uint32_t frame_index = 0;
		Transform3D cam_transform;
		Projection cam_projection;
		uint64_t settings_hash = 0;
		uint64_t scene_hash = 0;
		uint64_t light_hash = 0;
		RID light_buffer;
		RID params_buffer;
	} pathtracing;

	SafeNumeric<uint32_t> pathtracing_published_samples;
	SafeFlag pathtracing_reset_requested;

	void free_pathtracing();
	void set_pathtracing_samples(uint32_t p_samples) { pathtracing_published_samples.set(p_samples); }
	virtual uint32_t get_pathtracing_sample_count() const override { return pathtracing_published_samples.get(); }
	virtual void reset_pathtracing() override { pathtracing_reset_requested.set(); }
	bool consume_pathtracing_reset() { return pathtracing_reset_requested.clear_if_set(); }

	/* Dynamic diffuse GI probes (Mariner E12, Environment.ddgi_enabled), owned by the Forward+ renderer. */

	enum {
		DDGI_VOLUME_WORLD = 0, // Grid around the camera (Environment).
		DDGI_VOLUME_LOCAL = 1, // Grid in the frame of a DDGIVolume3D (the ship, DG2).
		DDGI_VOLUME_MAX = 2,
	};

	struct DDGIVolume {
		RID irradiance; // RGBA16F atlas: 8x8 octahedral irradiance (+1 texel border) per probe, a = probe active. Sky channel.
		RID irradiance_lights; // The same for the lights channel (sun, lamps, emission; DG3).
		RID distance; // RG16F atlas: 16x16 octahedral mean distance and mean squared distance (+1 texel border).
		RID rays; // Storage buffer: radiance (half rgb) and signed hit distance (half) per ray.
		RID probe_state; // Storage buffer per probe slot: ivec4 (cell, frames since reset), vec4 (offset).
		RID probe_data; // RGBA16F, one texel per probe slot: offset from the cell (in spacings) for the scene shader.
		RID slot_list; // Storage buffer: the probe slots updated this frame.
		Vector3i probe_count;
		Vector3i grid_min; // Cell of the first probe (the world grid follows the camera; 0 for the local grid).
		bool has_grid = false;
		Vector3 spacing;
		int rays_per_probe = 0;
		uint32_t round_robin = 0; // Next slot of the round robin update (probes per frame).
		bool active = false; // Updated this frame, scene shaders sample it.
	};

	struct DDGI {
		DDGIVolume volumes[DDGI_VOLUME_MAX];
		RID params_buffer; // Parameters of both volumes (scene shader layout).
		RID light_buffer;
		uint32_t frame_index = 0;
		uint64_t frame = UINT64_MAX; // Frame the probes were last updated in.
		bool active = false; // Any volume updated this frame.
	} ddgi;

	// Mariner L1: screen space probes (Environment.ddgi_screen_probes_enabled) - a probe per tile of pixels on the
	// visible surface, tracing a hemisphere in the raytracing scene, temporally reprojected, integrated to L1 SH.
	struct DDGIScreenProbes {
		RID trace; // RGBA16F, 8x8 texels per probe: this frame's radiance (world octahedral directions).
		RID radiance[2]; // RGBA16F, the same layout: temporally accumulated radiance (current, previous).
		RID radiance_filled; // L2: this frame's, the texels below each probe's horizon filled (mirror direction).
		RID radiance_filtered; // L2: that, filtered over the neighbouring probes: rough reflections.
		RID probes[2]; // Storage buffer: ScreenProbe (position, linear depth; normal, valid) per probe (current, previous).
		RID sh; // Storage buffer: header + irradiance SH (3 x vec4) per probe, before the spatial filter.
		RID sh_filtered; // The same, filtered: what the scene shader reads.
		RID last_color; // RGBA16F, internal size: the lit color of the previous frame (rgb), linear depth (a).
		// Mariner L2: traced reflections. Half resolution rays (rgb, traced), their accumulation (rgb, linear depth;
		// current, previous), the filtered full resolution result (rgb, weight) for the scene shader.
		RID refl_trace;
		RID refl_accum[2];
		RID reflection;
		bool refl_has_history = false;
		bool refl_active = false; // Traced this frame.
		Size2i grid; // Probes across and down.
		Size2i internal_size;
		uint32_t tile = 0; // Pixels per probe.
		uint32_t current = 0; // Index of the current radiance / probes.
		uint32_t frame_index = 0;
		bool has_history = false;
		bool has_last_color = false;
		uint64_t frame = UINT64_MAX; // Frame the probes were last updated in.
	} ddgi_screen;

	void free_ddgi_volume(uint32_t p_volume);
	void free_ddgi();
	void free_ddgi_screen_probes(); // Mariner L1.

	/* Mariner E20: ReSTIR DI state of the viewport (the textures are named textures of the "mariner_restir" context). */
	struct Restir {
		RID light_buffer; // RestirDI::Light[].
		RID cell_buffer; // uvec2 (offset, count) per grid cell.
		RID index_buffer; // Light indices of the cells.
		RID remap_buffer; // Light index of the previous frame -> index of this frame.
		RID params_buffer; // RestirDI::Params (std140).
		uint32_t light_capacity = 0;
		uint32_t cell_capacity = 0;
		uint32_t index_capacity = 0;
		uint32_t remap_capacity = 0;
		LocalVector<uint64_t> light_ids; // Light instance of each light index of the last frame.
		Projection prev_world_to_clip; // As rasterized.
		Size2i size;
		uint32_t parity = 0;
		uint64_t frame = UINT64_MAX; // Frame of the last update.
		bool history_valid = false;
		RID diffuse; // Results of this frame for the opaque pass.
		RID specular;
		RID shadow_mask; // Mariner E20b: ray traced shadows of directional lights (r, g); invalid: none this frame.
		RID shadow_params_buffer; // RestirDI::ShadowParams (std140).
		bool shadow_history_valid = false; // Mariner E20b: the shadow history images hold the last frame.
		uint32_t shadow_count = 0; // Mariner E20b: directional lights with ray traced shadows in the last update.
		// Mariner E20c: the same for the late opaque surfaces (water), after their depth pre-pass.
		RID shadow_late_mask; // Invalid: none this frame.
		RID late_shadow_params_buffer;
		uint32_t late_parity = 0;
		uint64_t late_frame = UINT64_MAX;
		bool late_shadow_history_valid = false;
	} restir;

	void free_restir();

	// Mariner E13: read backs of the reduced depth (RendererSceneHiZOcclusion), several in flight.
	struct HiZReadback {
		RID buffer;
		Size2i size;
		Transform3D cam_transform;
		Projection projection;
		Transform3D reference;
		float reference_radius = 0.0;
		uint64_t frame = 0;
		bool pending = false;
	};
	static constexpr uint32_t HIZ_READBACK_SLOTS = 4;
	HiZReadback hiz_readback[HIZ_READBACK_SLOTS];

	// A free slot with a buffer for p_size cells, or -1 when all are in flight.
	int hiz_readback_acquire(const Size2i &p_size);
	// Starts the read back of the slot (after the reduction was recorded); the camera is that of the frame.
	void hiz_readback_request(int p_slot, const Transform3D &p_cam_transform, const Projection &p_projection, uint64_t p_frame);
	void _hiz_readback_done(const PackedByteArray &p_data, int p_slot);
	void free_hiz_readback();
};
