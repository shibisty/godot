/**************************************************************************/
/*  render_ddgi.cpp                                                       */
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

#include "render_ddgi.h"

#include "render_raytracing.h"

#include "servers/rendering/renderer_rd/renderer_scene_render_rd.h"
#include "servers/rendering/renderer_rd/storage_rd/material_storage.h"
#include "servers/rendering/renderer_rd/storage_rd/render_data_rd.h"
#include "servers/rendering/renderer_rd/storage_rd/render_scene_buffers_rd.h"
#include "servers/rendering/renderer_rd/storage_rd/texture_storage.h"
#include "servers/rendering/renderer_rd/uniform_set_cache_rd.h"
#include "servers/rendering/rendering_server_globals.h"
#include "servers/rendering/storage/environment_storage.h"

using namespace RendererSceneRenderImplementation;

Vector3i RenderDDGI::grid_min_for(const Vector3 &p_camera, const Vector3i &p_count, float p_spacing, const Vector3i &p_previous, bool p_has_previous) {
	const float spacing = MAX(p_spacing, 0.001f);
	const Vector3 cell = p_camera / spacing; // Camera position in cells.
	const Vector3i half = p_count / 2;
	if (p_has_previous) {
		const Vector3 previous_center = Vector3(p_previous + half);
		if (Math::abs(cell.x - previous_center.x) <= 0.75f && Math::abs(cell.y - previous_center.y) <= 0.75f && Math::abs(cell.z - previous_center.z) <= 0.75f) {
			return p_previous;
		}
	}
	const Vector3i center(int32_t(Math::floor(cell.x + 0.5f)), int32_t(Math::floor(cell.y + 0.5f)), int32_t(Math::floor(cell.z + 0.5f)));
	return center - half;
}

Size2i RenderDDGI::irradiance_atlas_size(const Vector3i &p_count) {
	return Size2i(p_count.x * p_count.y, p_count.z) * (IRRADIANCE_TEXELS + 2);
}

Size2i RenderDDGI::distance_atlas_size(const Vector3i &p_count) {
	return Size2i(p_count.x * p_count.y, p_count.z) * (DISTANCE_TEXELS + 2);
}

Basis RenderDDGI::ray_rotation(uint32_t p_frame) {
	// Uniform random rotation from three hashed numbers (Shoemake, "Uniform random rotations", Graphics Gems III).
	uint32_t h = hash_murmur3_one_32(p_frame * 3u + 1u);
	const float u1 = (h & 0xFFFFFF) / float(0x1000000);
	h = hash_murmur3_one_32(p_frame * 3u + 2u);
	const float u2 = (h & 0xFFFFFF) / float(0x1000000);
	h = hash_murmur3_one_32(p_frame * 3u + 3u);
	const float u3 = (h & 0xFFFFFF) / float(0x1000000);
	const float a = Math::sqrt(1.0f - u1);
	const float b = Math::sqrt(u1);
	const Quaternion q(a * Math::sin(Math::TAU * u2), a * Math::cos(Math::TAU * u2), b * Math::sin(Math::TAU * u3), b * Math::cos(Math::TAU * u3));
	return Basis(q.normalized());
}

static int32_t _ddgi_posmod(int32_t p_a, int32_t p_b) {
	const int32_t r = p_a % p_b;
	return r < 0 ? r + p_b : r;
}

Vector3i RenderDDGI::slot_to_cell(uint32_t p_slot, const Vector3i &p_grid_min, const Vector3i &p_count) {
	const Vector3i slot(int32_t(p_slot % uint32_t(p_count.x)), int32_t((p_slot / uint32_t(p_count.x)) % uint32_t(p_count.y)), int32_t(p_slot / uint32_t(p_count.x * p_count.y)));
	return p_grid_min + Vector3i(_ddgi_posmod(slot.x - p_grid_min.x, p_count.x), _ddgi_posmod(slot.y - p_grid_min.y, p_count.y), _ddgi_posmod(slot.z - p_grid_min.z, p_count.z));
}

uint32_t RenderDDGI::build_slot_list(const Vector3i &p_count, const Vector3i &p_old_grid_min, bool p_has_old, const Vector3i &p_grid_min, uint32_t p_budget, uint32_t &r_round_robin, LocalVector<uint32_t> &r_slots) {
	const uint32_t total = uint32_t(p_count.x * p_count.y * p_count.z);
	r_slots.clear();
	if (p_budget == 0 || p_budget >= total) {
		r_slots.resize(total);
		for (uint32_t i = 0; i < total; i++) {
			r_slots[i] = i;
		}
		r_round_robin = 0;
		return p_has_old && p_old_grid_min == p_grid_min ? 0 : total;
	}
	LocalVector<uint8_t> taken;
	taken.resize(total);
	memset(taken.ptr(), 0, total);
	const bool moved = !p_has_old || p_old_grid_min != p_grid_min;
	if (moved) {
		const Vector3i old_max = p_old_grid_min + p_count;
		for (uint32_t i = 0; i < total; i++) {
			const Vector3i cell = slot_to_cell(i, p_grid_min, p_count);
			const bool was_inside = p_has_old && cell.x >= p_old_grid_min.x && cell.y >= p_old_grid_min.y && cell.z >= p_old_grid_min.z && cell.x < old_max.x && cell.y < old_max.y && cell.z < old_max.z;
			if (!was_inside) {
				r_slots.push_back(i);
				taken[i] = 1;
			}
		}
	}
	const uint32_t entered = r_slots.size();
	r_round_robin %= total;
	for (uint32_t visited = 0; visited < total && r_slots.size() < p_budget; visited++) {
		const uint32_t s = r_round_robin;
		r_round_robin = (r_round_robin + 1) % total;
		if (!taken[s]) {
			r_slots.push_back(s);
		}
	}
	return entered;
}

bool RenderDDGI::is_supported() {
	return RenderPathtracer::is_supported();
}

bool RenderDDGI::can_update(const RenderDataRD *p_render_data) {
	ERR_FAIL_NULL_V(p_render_data, false);
	Ref<RenderSceneBuffersRD> rb = p_render_data->render_buffers;
	if (rb.is_null() || p_render_data->reflection_probe.is_valid() || !rb->has_raytracing_scene()) {
		return false;
	}
	return rb->raytracing_scene.textures.size() > 0;
}

void RenderDDGI::_initialize(RendererSceneRenderRD *p_owner) {
	if (initialized) {
		return;
	}
	initialized = true;
	use_octmap_array = p_owner->is_using_radiance_octmap_array();
	RD *rd = RD::get_singleton();

	String defines = "\n#define MAX_ROUGHNESS_LOD " + itos(MAX(p_owner->get_roughness_layers() - 1, 1)) + ".0\n";
	Vector<String> variants;
	variants.push_back("\n");
	variants.push_back("\n#define USE_RADIANCE_OCTMAP_ARRAY\n");
	trace_shader.initialize(variants, defines);
	trace_version = trace_shader.version_create();
	for (int i = 0; i < TRACE_MAX; i++) {
		trace_shader_rd[i] = trace_shader.version_get_shader(trace_version, i);
		trace_pipeline[i] = trace_shader_rd[i].is_valid() ? rd->compute_pipeline_create(trace_shader_rd[i]) : RID();
	}

	Vector<String> update_variants;
	update_variants.push_back("\n");
	update_shader.initialize(update_variants);
	update_version = update_shader.version_create();
	update_shader_rd = update_shader.version_get_shader(update_version, 0);
	update_pipeline = update_shader_rd.is_valid() ? rd->compute_pipeline_create(update_shader_rd) : RID();
}

RID RenderDDGI::get_inactive_params_buffer() {
	if (inactive_params_buffer.is_null()) {
		DDGI_Params params = {};
		params.probe_count[0] = params.probe_count[1] = params.probe_count[2] = 2;
		params.spacing[0] = params.spacing[1] = 1.0f;
		Vector<uint8_t> data;
		data.resize(sizeof(DDGI_Params));
		memcpy(data.ptrw(), &params, sizeof(DDGI_Params));
		inactive_params_buffer = RD::get_singleton()->uniform_buffer_create(sizeof(DDGI_Params), data);
		RD::get_singleton()->set_resource_name(inactive_params_buffer, "DDGI parameters (inactive)");
	}
	return inactive_params_buffer;
}

bool RenderDDGI::update(RendererSceneRenderRD *p_owner, const RenderDataRD *p_render_data, RID p_scene_uniform_buffer, RID p_radiance_texture) {
	ERR_FAIL_NULL_V(p_owner, false);
	ERR_FAIL_NULL_V(p_render_data, false);
	Ref<RenderSceneBuffersRD> rb = p_render_data->render_buffers;
	ERR_FAIL_COND_V(rb.is_null(), false);
	RenderSceneBuffersRD::DDGI &dd = rb->ddgi;
	dd.active = false;
	if (!can_update(p_render_data)) {
		return false;
	}
	_initialize(p_owner);
	const TraceVariant variant = use_octmap_array ? TRACE_RADIANCE_ARRAY : TRACE_RADIANCE_2D;
	ERR_FAIL_COND_V(trace_pipeline[variant].is_null() || update_pipeline.is_null(), false);

	RD *rd = RD::get_singleton();
	RendererRD::TextureStorage *texture_storage = RendererRD::TextureStorage::get_singleton();
	RendererRD::MaterialStorage *material_storage = RendererRD::MaterialStorage::get_singleton();
	RendererEnvironmentStorage *env_storage = RendererEnvironmentStorage::get_singleton();
	const RenderSceneBuffersRD::RaytracingScene &rts = rb->raytracing_scene;
	const RID env = p_render_data->environment;

	const Vector3i count = RendererEnvironmentStorage::ddgi_clamp_probe_count(env_storage->environment_get_ddgi_probe_count(env));
	const float spacing = env_storage->environment_get_ddgi_probe_spacing(env);
	const int rays = env_storage->environment_get_ddgi_rays_per_probe(env);
	const uint32_t probes = uint32_t(count.x * count.y * count.z);

	RD::get_singleton()->draw_command_begin_label("DDGI (Mariner E12)");

	// (Re)create the probe data when the layout changed.
	if (dd.irradiance.is_null() || dd.probe_count != count || dd.probe_spacing != spacing || dd.rays_per_probe != rays) {
		rb->free_ddgi();
		RD::TextureFormat tf;
		tf.texture_type = RD::TEXTURE_TYPE_2D;
		tf.usage_bits = RD::TEXTURE_USAGE_STORAGE_BIT | RD::TEXTURE_USAGE_SAMPLING_BIT | RD::TEXTURE_USAGE_CAN_COPY_TO_BIT;
		const Size2i irradiance_size = irradiance_atlas_size(count);
		tf.width = irradiance_size.width;
		tf.height = irradiance_size.height;
		tf.format = RD::DATA_FORMAT_R16G16B16A16_SFLOAT;
		dd.irradiance = rd->texture_create(tf, RD::TextureView());
		rd->set_resource_name(dd.irradiance, "DDGI irradiance");
		rd->texture_clear(dd.irradiance, Color(0, 0, 0, 0), 0, 1, 0, 1);
		const Size2i distance_size = distance_atlas_size(count);
		tf.width = distance_size.width;
		tf.height = distance_size.height;
		tf.format = RD::DATA_FORMAT_R16G16_SFLOAT;
		dd.distance = rd->texture_create(tf, RD::TextureView());
		rd->set_resource_name(dd.distance, "DDGI distance");
		rd->texture_clear(dd.distance, Color(0, 0, 0, 0), 0, 1, 0, 1);

		dd.rays = rd->storage_buffer_create(probes * uint32_t(rays) * 8u);
		rd->set_resource_name(dd.rays, "DDGI rays");
		Vector<uint8_t> zeros;
		zeros.resize(probes * 32u);
		zeros.fill(0);
		dd.probe_state = rd->storage_buffer_create(probes * 32u, zeros);
		rd->set_resource_name(dd.probe_state, "DDGI probe state");
		tf.width = count.x * count.y;
		tf.height = count.z;
		tf.format = RD::DATA_FORMAT_R16G16B16A16_SFLOAT;
		dd.probe_data = rd->texture_create(tf, RD::TextureView());
		rd->set_resource_name(dd.probe_data, "DDGI probe offsets");
		rd->texture_clear(dd.probe_data, Color(0, 0, 0, 0), 0, 1, 0, 1);
		dd.slot_list = rd->storage_buffer_create(probes * 4u);
		rd->set_resource_name(dd.slot_list, "DDGI slots to update");
		dd.params_buffer = rd->uniform_buffer_create(sizeof(DDGI_Params));
		rd->set_resource_name(dd.params_buffer, "DDGI parameters");
		dd.light_buffer = rd->storage_buffer_create(RenderPathtracer::RT_LIGHTS_MAX * sizeof(RT_LightData));
		rd->set_resource_name(dd.light_buffer, "DDGI lights");
		dd.probe_count = count;
		dd.probe_spacing = spacing;
		dd.rays_per_probe = rays;
	}
	const Vector3i old_grid_min = dd.grid_min;
	const bool had_grid = dd.has_grid;
	dd.grid_min = grid_min_for(p_render_data->scene_data->cam_transform.origin, count, spacing, dd.grid_min, dd.has_grid);
	dd.has_grid = true;

	// Slots to update: new cells first, then round robin within the budget.
	build_slot_list(count, old_grid_min, had_grid, dd.grid_min, uint32_t(env_storage->environment_get_ddgi_probes_per_frame(env)), dd.round_robin, slots);
	const uint32_t slot_count = slots.size();
	rd->buffer_update(dd.slot_list, 0, slot_count * sizeof(uint32_t), slots.ptr());

	// Parameters.
	DDGI_Params params = {};
	params.grid_min[0] = dd.grid_min.x;
	params.grid_min[1] = dd.grid_min.y;
	params.grid_min[2] = dd.grid_min.z;
	params.grid_min[3] = FLAG_ACTIVE | (env_storage->environment_get_ddgi_relocation(env) ? FLAG_RELOCATION : 0);
	params.probe_count[0] = count.x;
	params.probe_count[1] = count.y;
	params.probe_count[2] = count.z;
	params.probe_count[3] = rays;
	params.spacing[0] = spacing;
	params.spacing[1] = 1.0f / spacing;
	params.spacing[2] = env_storage->environment_get_ddgi_bias(env);
	params.spacing[3] = env_storage->environment_get_ddgi_energy(env);
	const Size2i irradiance_size = irradiance_atlas_size(count);
	const Size2i distance_size = distance_atlas_size(count);
	params.atlas_inv_size[0] = 1.0f / irradiance_size.width;
	params.atlas_inv_size[1] = 1.0f / irradiance_size.height;
	params.atlas_inv_size[2] = 1.0f / distance_size.width;
	params.atlas_inv_size[3] = 1.0f / distance_size.height;
	params.misc[0] = env_storage->environment_get_ddgi_specular_occlusion(env);
	params.misc[1] = spacing * 2.0f;
	params.misc[2] = env_storage->environment_get_ddgi_hysteresis(env);
	params.misc[3] = float(dd.frame_index);
	const Basis rotation = ray_rotation(dd.frame_index);
	for (int c = 0; c < 3; c++) {
		for (int r = 0; r < 3; r++) {
			params.ray_rotation[c * 4 + r] = rotation.rows[r][c];
		}
	}
	params.ray_rotation[15] = 1.0f;
	rd->buffer_update(dd.params_buffer, 0, sizeof(DDGI_Params), &params);

	// Lights (directional lights and the positional lights within the raytracing range).
	uint32_t sun_index = 0xFFFFFFFF;
	const uint32_t light_count = RenderPathtracer::gather_lights(p_owner, p_render_data, light_data, sun_index);
	if (light_count > 0) {
		rd->buffer_update(dd.light_buffer, 0, light_count * sizeof(RT_LightData), light_data.ptr());
	}

	// Rays.
	struct TracePushConstant {
		uint32_t light_count;
		uint32_t flags;
		float ray_length;
		uint32_t slot_count;
	} push = {};
	push.slot_count = slot_count;
	push.light_count = light_count;
	RID radiance = p_radiance_texture;
	if (radiance.is_valid()) {
		push.flags |= 1; // DDGI_TRACE_FLAG_RADIANCE
	} else {
		radiance = texture_storage->texture_rd_get_default(use_octmap_array ? RendererRD::TextureStorage::DEFAULT_RD_TEXTURE_2D_ARRAY_BLACK : RendererRD::TextureStorage::DEFAULT_RD_TEXTURE_BLACK);
	}
	push.flags |= 2; // DDGI_TRACE_FLAG_MULTI_BOUNCE: the atlases start cleared (no light), so always.
	push.ray_length = MAX(p_render_data->scene_data->z_far * 2.0f, 1000.0f);

	UniformSetCacheRD *cache = UniformSetCacheRD::get_singleton();
	RID linear_clamp = material_storage->sampler_rd_get_default(RSE::CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, RSE::CANVAS_ITEM_TEXTURE_REPEAT_DISABLED);
	RID linear_repeat = material_storage->sampler_rd_get_default(RSE::CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, RSE::CANVAS_ITEM_TEXTURE_REPEAT_ENABLED);
	RID nearest_repeat = material_storage->sampler_rd_get_default(RSE::CANVAS_ITEM_TEXTURE_FILTER_NEAREST, RSE::CANVAS_ITEM_TEXTURE_REPEAT_ENABLED);

	RID trace_rd = trace_shader_rd[variant];
	RID trace_set0 = cache->get_cache(trace_rd, 0,
			RD::Uniform(RD::UNIFORM_TYPE_ACCELERATION_STRUCTURE, 0, rts.tlas),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 1, rts.instance_buffer),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 2, rts.material_buffer),
			RD::Uniform(RD::UNIFORM_TYPE_UNIFORM_BUFFER, 3, p_scene_uniform_buffer),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 4, dd.light_buffer),
			RD::Uniform(RD::UNIFORM_TYPE_UNIFORM_BUFFER, 5, dd.params_buffer),
			RD::Uniform(RD::UNIFORM_TYPE_TEXTURE, 6, radiance),
			RD::Uniform(RD::UNIFORM_TYPE_SAMPLER, 7, linear_clamp),
			RD::Uniform(RD::UNIFORM_TYPE_SAMPLER, 8, linear_repeat),
			RD::Uniform(RD::UNIFORM_TYPE_SAMPLER, 9, nearest_repeat),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 10, dd.rays),
			RD::Uniform(RD::UNIFORM_TYPE_TEXTURE, 11, dd.irradiance),
			RD::Uniform(RD::UNIFORM_TYPE_TEXTURE, 12, dd.distance),
			RD::Uniform(RD::UNIFORM_TYPE_TEXTURE, 13, dd.probe_data),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 14, dd.probe_state),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 15, dd.slot_list));
	RID trace_set1 = rb->get_raytracing_texture_uniform_set(trace_rd, 1);
	RID update_set = cache->get_cache(update_shader_rd, 0,
			RD::Uniform(RD::UNIFORM_TYPE_UNIFORM_BUFFER, 0, dd.params_buffer),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 1, dd.rays),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 2, dd.probe_state),
			RD::Uniform(RD::UNIFORM_TYPE_IMAGE, 3, dd.irradiance),
			RD::Uniform(RD::UNIFORM_TYPE_IMAGE, 4, dd.distance),
			RD::Uniform(RD::UNIFORM_TYPE_IMAGE, 5, dd.probe_data),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 6, dd.slot_list));
	if (trace_set0.is_null() || trace_set1.is_null() || update_set.is_null()) {
		RD::get_singleton()->draw_command_end_label();
		ERR_FAIL_V_MSG(false, "DDGI: could not create the uniform sets.");
	}

	RD::ComputeListID compute_list = rd->compute_list_begin();
	rd->compute_list_bind_compute_pipeline(compute_list, trace_pipeline[variant]);
	rd->compute_list_bind_uniform_set(compute_list, trace_set0, 0);
	rd->compute_list_bind_uniform_set(compute_list, trace_set1, 1);
	rd->compute_list_set_push_constant(compute_list, &push, sizeof(TracePushConstant));
	rd->compute_list_dispatch_threads(compute_list, uint32_t(rays), slot_count, 1);
	rd->compute_list_end();

	compute_list = rd->compute_list_begin();
	rd->compute_list_bind_compute_pipeline(compute_list, update_pipeline);
	rd->compute_list_bind_uniform_set(compute_list, update_set, 0);
	rd->compute_list_dispatch(compute_list, slot_count, 1, 1);
	rd->compute_list_end();

	RD::get_singleton()->draw_command_end_label();

	dd.frame_index++;
	dd.frame = RSG::rasterizer->get_frame_number();
	dd.active = true;
	return true;
}

RenderDDGI::~RenderDDGI() {
	if (inactive_params_buffer.is_valid()) {
		RD::get_singleton()->free_rid(inactive_params_buffer);
	}
	if (initialized) {
		trace_shader.version_free(trace_version);
		update_shader.version_free(update_version);
	}
}
