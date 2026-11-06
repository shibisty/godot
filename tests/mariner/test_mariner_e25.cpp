/**************************************************************************/
/*  test_mariner_e25.cpp                                                  */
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

#include "tests/test_macros.h"

TEST_FORCE_LINK(test_mariner_e25)

#include "core/object/class_db.h"
#include "scene/3d/mesh_instance_3d.h"
#include "servers/rendering/renderer_rd/effects/multimesh_shadow_cull.h"

// Mariner engine patch E25a: GPU static batches. Geometry instances with GeometryInstance3D.gpu_static go into
// indirect multimeshes of the scenario that the renderer culls on the GPU per camera (and per shadow pass, E14b).
// Here: the API, and that the four side planes of a perspective camera (what the camera culling tests) keep what is
// in front and inside, and drop what is outside or behind. The batches themselves (eligibility, edits, picking, the
// same frame as the stock way, the instances the camera draws) on lavapipe by engine/tests/e25/gpu_static.gd.

namespace TestMarinerE25 {

TEST_CASE("[Mariner][E25a] GPU static batches: API") {
	CHECK(ClassDB::has_method("GeometryInstance3D", "set_gpu_static"));
	CHECK(ClassDB::has_method("GeometryInstance3D", "is_gpu_static_active"));
	CHECK(ClassDB::has_method("RenderingServer", "instance_geometry_set_gpu_static"));
	CHECK(ClassDB::has_method("RenderingServer", "instance_geometry_is_gpu_static_active"));
	CHECK(ClassDB::has_method("RenderingServer", "scenario_get_gpu_static_info"));
	CHECK(ClassDB::has_method("RenderingServer", "multimesh_set_indirect_view_culling"));
	CHECK(ClassDB::has_method("RenderingServer", "multimesh_get_view_command_buffer_rd_rid"));
	List<PropertyInfo> props;
	ClassDB::get_property_list("GeometryInstance3D", &props, true);
	bool found = false;
	for (const PropertyInfo &p : props) {
		found = found || p.name == "gpu_static";
	}
	CHECK(found);
}

static bool inside(const Vector4 p_planes[4], const Vector3 &p_center, real_t p_radius) {
	for (int i = 0; i < 4; i++) {
		if (Vector3(p_planes[i].x, p_planes[i].y, p_planes[i].z).dot(p_center) + p_planes[i].w < -p_radius) {
			return false;
		}
	}
	return true;
}

TEST_CASE("[Mariner][E25a] Camera culling: side planes of a perspective view") {
	Projection proj;
	proj.set_perspective(60.0, 4.0 / 3.0, 0.05, 500.0);
	Transform3D cam;
	cam.origin = Vector3(10, 5, 10);
	cam = cam.looking_at(Vector3(10, 5, 0), Vector3(0, 1, 0)); // Looks along -Z.
	Vector4 planes[4];
	// An instance's transform folds into the planes (multimesh space): here identity.
	RendererRD::MultiMeshShadowCull::get_side_planes(proj * Projection(cam.affine_inverse()), planes);
	CHECK(inside(planes, Vector3(10, 5, 0), 0.5)); // In front, center.
	CHECK(inside(planes, Vector3(10, 5, -300), 0.5)); // Far in front (no far plane: drawn).
	CHECK_FALSE(inside(planes, Vector3(10, 5, 20), 0.5)); // Behind the camera.
	CHECK_FALSE(inside(planes, Vector3(40, 5, 5), 0.5)); // Far to the side.
	CHECK(inside(planes, Vector3(13.5, 5, 5), 0.5)); // Inside, near the right edge (x 13.85 at this depth).
	CHECK(inside(planes, Vector3(14.2, 5, 5), 0.5)); // Just outside the right edge, but within its radius.
	CHECK_FALSE(inside(planes, Vector3(15.0, 5, 5), 0.5)); // Outside by more than its radius.
	CHECK_FALSE(inside(planes, Vector3(10, 5, 11.5), 0.5)); // Behind the camera by more than its radius.

	// The multimesh's own transform: the same planes in its space.
	Transform3D mm;
	mm.origin = Vector3(0, 0, -100);
	RendererRD::MultiMeshShadowCull::get_side_planes(proj * Projection(cam.affine_inverse()) * Projection(mm), planes);
	CHECK(inside(planes, Vector3(10, 5, 100), 0.5)); // = world (10, 5, 0).
	CHECK_FALSE(inside(planes, Vector3(10, 5, 120), 0.5)); // = world (10, 5, 20), behind.
}

TEST_CASE("[Mariner][E25a] GeometryInstance3D.gpu_static") {
	MeshInstance3D *mi = memnew(MeshInstance3D);
	CHECK_FALSE(mi->is_gpu_static());
	mi->set_gpu_static(true);
	CHECK(mi->is_gpu_static());
	CHECK(bool(mi->get("gpu_static")));
	CHECK_FALSE(mi->is_gpu_static_active()); // Not in a scenario, no mesh.
	memdelete(mi);
}

} // namespace TestMarinerE25
