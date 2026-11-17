/**************************************************************************/
/*  render_cluster_lod.cpp                                                */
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


#include "render_cluster_lod.h"

#include "servers/rendering/renderer_rd/effects/multimesh_shadow_cull.h"
#include "servers/rendering/renderer_rd/storage_rd/material_storage.h"
#include "servers/rendering/renderer_rd/storage_rd/mesh_storage.h"
#include "servers/rendering/renderer_rd/storage_rd/render_data_rd.h"
#include "servers/rendering/renderer_rd/storage_rd/render_scene_buffers_rd.h"
#include "servers/rendering/renderer_rd/uniform_set_cache_rd.h"
#include "servers/rendering/rendering_server_globals.h"

using namespace RendererSceneRenderImplementation;

struct ClusterSelectPushConstant {
	float planes[4][4];
	float camera[4];
	float misc[4];
	uint32_t cluster_count;
	uint32_t pad[3];
};
static_assert(sizeof(ClusterSelectPushConstant) == 112);

struct ClusterSelectRequest {
	ClusterSelectPushConstant push;
	RID uniform_set;
	RID commands;
};
static thread_local LocalVector<ClusterSelectRequest> cluster_select_requests;

void RenderClusterLOD::_initialize() {
	if (initialized) {
		return;
	}
	initialized = true;
	Vector<String> modes;
	modes.push_back("\n");
	shader.initialize(modes);
	version = shader.version_create();
	shader_rd = shader.version_get_shader(version, 0);
	pipeline = shader_rd.is_valid() ? RD::get_singleton()->compute_pipeline_create(shader_rd) : RID();
}

void RenderClusterLOD::_free_cut(Cut &r_cut) {
	RD *rd = RD::get_singleton();
	// The index arrays depend on their buffers: freed first.
	for (RID *rid : { &r_cut.camera_array, &r_cut.shadow_array, &r_cut.camera_buffer, &r_cut.shadow_buffer, &r_cut.commands }) {
		if (rid->is_valid()) {
			rd->free_rid(*rid);
			*rid = RID();
		}
	}
}

void RenderClusterLOD::begin(const RenderDataRD *p_render_data) {
	_initialize();
	cluster_select_requests.clear();
	stats = RID();
	Ref<RenderSceneBuffersRD> rb = p_render_data ? p_render_data->render_buffers : Ref<RenderSceneBuffersRD>();
	if (rb.is_valid()) {
		const StringName scope = SNAME("mariner_cluster_lod");
		if (!rb->has_texture(scope, SNAME("stats"))) {
			const uint32_t usage = RD::TEXTURE_USAGE_STORAGE_BIT | RD::TEXTURE_USAGE_SAMPLING_BIT | RD::TEXTURE_USAGE_CAN_COPY_FROM_BIT | RD::TEXTURE_USAGE_CAN_COPY_TO_BIT;
			rb->create_texture(scope, SNAME("stats"), RD::DATA_FORMAT_R32_UINT, usage, RD::TEXTURE_SAMPLES_1, Size2i(4, 1));
		}
		stats = rb->get_texture(scope, SNAME("stats"));
	}
	if (stats.is_null()) {
		if (private_stats.is_null()) {
			RD::TextureFormat tf;
			tf.format = RD::DATA_FORMAT_R32_UINT;
			tf.width = 4;
			tf.height = 1;
			tf.usage_bits = RD::TEXTURE_USAGE_STORAGE_BIT | RD::TEXTURE_USAGE_CAN_COPY_TO_BIT;
			private_stats = RD::get_singleton()->texture_create(tf, RD::TextureView());
		}
		stats = private_stats;
	}
}

const RenderClusterLOD::Cut *RenderClusterLOD::select(uint64_t p_key, void *p_mesh_surface, const Transform3D &p_transform, const RenderDataRD *p_render_data) {
	ERR_FAIL_COND_V(pipeline.is_null() || stats.is_null(), nullptr);
	RendererRD::MeshStorage *mesh_storage = RendererRD::MeshStorage::get_singleton();
	RID clusters;
	RID indices;
	uint32_t cluster_count = 0;
	uint32_t index_count = 0;
	if (!mesh_storage->mesh_surface_get_cluster_lod(p_mesh_surface, clusters, indices, cluster_count, index_count)) {
		return nullptr;
	}
	RD *rd = RD::get_singleton();
	Cut &cut = cuts[p_key];
	if (cut.capacity != index_count || cut.commands.is_null()) {
		_free_cut(cut);
		cut.capacity = index_count;
		cut.camera_buffer = rd->index_buffer_create(index_count, RD::INDEX_BUFFER_FORMAT_UINT32, {}, false, RD::BUFFER_CREATION_AS_STORAGE_BIT);
		cut.shadow_buffer = rd->index_buffer_create(index_count, RD::INDEX_BUFFER_FORMAT_UINT32, {}, false, RD::BUFFER_CREATION_AS_STORAGE_BIT);
		cut.camera_array = rd->index_array_create(cut.camera_buffer, 0, index_count);
		cut.shadow_array = rd->index_array_create(cut.shadow_buffer, 0, index_count);
		Vector<uint8_t> zero;
		zero.resize_initialized(10 * sizeof(uint32_t));
		cut.commands = rd->storage_buffer_create(zero.size(), zero, RD::STORAGE_BUFFER_USAGE_DISPATCH_INDIRECT);
	}
	cut.frame = RSG::rasterizer->get_frame_number();

	const RenderSceneDataRD *scene_data = p_render_data->scene_data;
	ClusterSelectRequest request;
	ClusterSelectPushConstant &push = request.push;
	push = {};
	const Transform3D mesh_from_world = p_transform.affine_inverse();
	const Vector3 camera = mesh_from_world.xform(scene_data->cam_transform.origin);
	push.camera[0] = camera.x;
	push.camera[1] = camera.y;
	push.camera[2] = camera.z;
	// Pixels per unit of error / distance (the camera's vertical scale over half the viewport's height), over the
	// threshold; distances and errors in the mesh's space (their ratio is that of world space for a uniform scale).
	Size2i size(1920, 1080);
	if (p_render_data->render_buffers.is_valid()) {
		size = p_render_data->render_buffers->get_internal_size();
	}
	const float pixels = Math::abs(scene_data->cam_projection.columns[1][1]) * float(MAX(size.height, 1)) * 0.5f;
	// screen_mesh_lod_threshold is the viewport's mesh_lod_threshold (pixels) over its width.
	const float threshold = scene_data->screen_mesh_lod_threshold * float(MAX(size.width, 1));
	push.camera[3] = threshold > 0.0f ? pixels / threshold : 1e30f;
	const Basis basis = p_transform.basis;
	const float scale = MAX(basis.get_column(0).length(), MAX(basis.get_column(1).length(), basis.get_column(2).length()));
	push.misc[0] = scale > 0.0f ? 1.0f / scale : 1.0f;
	push.misc[1] = scene_data->cam_orthogonal ? 0.0f : 1.0f;
	push.cluster_count = cluster_count;
	Vector4 planes[4];
	RendererRD::MultiMeshShadowCull::get_side_planes(scene_data->cam_projection * Projection(scene_data->cam_transform.affine_inverse()) * Projection(p_transform), planes);
	for (int p = 0; p < 4; p++) {
		push.planes[p][0] = planes[p].x;
		push.planes[p][1] = planes[p].y;
		push.planes[p][2] = planes[p].z;
		push.planes[p][3] = planes[p].w;
	}
	request.commands = cut.commands;
	request.uniform_set = UniformSetCacheRD::get_singleton()->get_cache(shader_rd, 0,
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 0, clusters),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 1, indices),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 2, cut.camera_buffer),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 3, cut.shadow_buffer),
			RD::Uniform(RD::UNIFORM_TYPE_STORAGE_BUFFER, 4, cut.commands),
			RD::Uniform(RD::UNIFORM_TYPE_IMAGE, 5, stats));
	if (request.uniform_set.is_null()) {
		return nullptr;
	}
	cluster_select_requests.push_back(request);
	return &cut;
}

void RenderClusterLOD::end() {
	if (cluster_select_requests.is_empty()) {
		return;
	}
	RD *rd = RD::get_singleton();
	rd->draw_command_begin_label("Cluster LOD (Mariner V2)");
	rd->texture_clear(stats, Color(0, 0, 0, 0), 0, 1, 0, 1);
	static const uint32_t initial[10] = { 0, 1, 0, 0, 0, 0, 1, 0, 0, 0 };
	for (const ClusterSelectRequest &request : cluster_select_requests) {
		rd->buffer_update(request.commands, 0, sizeof(initial), initial);
	}
	RD::ComputeListID cl = rd->compute_list_begin();
	rd->compute_list_bind_compute_pipeline(cl, pipeline);
	for (const ClusterSelectRequest &request : cluster_select_requests) {
		rd->compute_list_bind_uniform_set(cl, request.uniform_set, 0);
		rd->compute_list_set_push_constant(cl, &request.push, sizeof(ClusterSelectPushConstant));
		rd->compute_list_dispatch_threads(cl, request.push.cluster_count, 1, 1);
	}
	rd->compute_list_end();
	rd->draw_command_end_label();
	cluster_select_requests.clear();
}

void RenderClusterLOD::purge(uint64_t p_frame) {
	LocalVector<uint64_t> gone;
	for (KeyValue<uint64_t, Cut> &E : cuts) {
		if (E.value.frame + 30 < p_frame) {
			_free_cut(E.value);
			gone.push_back(E.key);
		}
	}
	for (uint64_t key : gone) {
		cuts.erase(key);
	}
}

RenderClusterLOD::~RenderClusterLOD() {
	for (KeyValue<uint64_t, Cut> &E : cuts) {
		_free_cut(E.value);
	}
	if (private_stats.is_valid()) {
		RD::get_singleton()->free_rid(private_stats);
	}
	if (initialized) {
		shader.version_free(version);
	}
}
