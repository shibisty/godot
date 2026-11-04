/**************************************************************************/
/*  test_mariner_e15.cpp                                                  */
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

TEST_FORCE_LINK(test_mariner_e15)

#include "core/config/project_settings.h"
#include "core/object/class_db.h"
#include "core/object/method_bind.h"
#include "scene/resources/camera_attributes.h"
#include "servers/rendering/rendering_server_globals.h"
#include "servers/rendering/storage/camera_attributes_storage.h"

// Mariner engine patch E15a: motion blur by the motion vectors (CameraAttributes.motion_blur_*). Here: the API, the
// defaults and the clamping; the blur itself (moving object, still background, camera motion weight) on lavapipe by
// engine/tests/e15/motion_blur.gd.

namespace TestMarinerE15 {

TEST_CASE("[Mariner][E15a] Motion blur API and settings") {
	struct Prop {
		const char *name;
		Variant::Type type;
		Variant value;
	};
	const Prop props[] = {
		{ "motion_blur_enabled", Variant::BOOL, false },
		{ "motion_blur_intensity", Variant::FLOAT, 0.5 },
		{ "motion_blur_camera_motion", Variant::FLOAT, 1.0 },
		{ "motion_blur_max_length", Variant::FLOAT, 0.04 },
	};
	for (const char *cls : { "CameraAttributesPractical", "CameraAttributesPhysical" }) {
		for (const Prop &p : props) {
			PropertyInfo pi;
			REQUIRE_MESSAGE(ClassDB::get_property_info(cls, p.name, &pi), p.name);
			CHECK_MESSAGE(pi.type == p.type, p.name);
			bool valid = false;
			Variant def = ClassDB::class_get_default_property_value(cls, p.name, &valid);
			CHECK_MESSAGE(valid, p.name);
			if (p.type == Variant::FLOAT) {
				CHECK_MESSAGE(double(def) == doctest::Approx(double(p.value)), p.name);
			} else {
				CHECK_MESSAGE(def == p.value, p.name);
			}
		}
	}
	MethodBind *m = ClassDB::get_method("RenderingServer", "camera_attributes_set_motion_blur");
	REQUIRE(m != nullptr);
	CHECK(m->get_argument_count() == 5);
	CHECK(ProjectSettings::get_singleton()->has_setting("rendering/camera/motion_blur/samples"));
	CHECK(int(GLOBAL_GET("rendering/camera/motion_blur/samples")) == 12);

	Ref<CameraAttributesPractical> attributes;
	attributes.instantiate();
	RendererCameraAttributes *storage = RendererCameraAttributes::get_singleton();
	REQUIRE(storage != nullptr);
	const RID rid = attributes->get_rid();
	CHECK_FALSE(storage->camera_attributes_uses_motion_blur(rid));
	attributes->set_motion_blur_enabled(true);
	CHECK(storage->camera_attributes_uses_motion_blur(rid));
	attributes->set_motion_blur_intensity(9.0);
	attributes->set_motion_blur_camera_motion(-1.0);
	attributes->set_motion_blur_max_length(0.5);
	CHECK(attributes->get_motion_blur_intensity() == doctest::Approx(4.0));
	CHECK(storage->camera_attributes_get_motion_blur_intensity(rid) == doctest::Approx(4.0));
	CHECK(storage->camera_attributes_get_motion_blur_camera_motion(rid) == doctest::Approx(0.0));
	CHECK(storage->camera_attributes_get_motion_blur_max_length(rid) == doctest::Approx(0.25));
	attributes->set_motion_blur_intensity(0.0);
	CHECK_FALSE(storage->camera_attributes_uses_motion_blur(rid)); // Zero intensity: off.
}

} // namespace TestMarinerE15
