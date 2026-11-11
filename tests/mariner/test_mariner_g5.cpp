/**************************************************************************/
/*  test_mariner_g5.cpp                                                   */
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

TEST_FORCE_LINK(test_mariner_g5)

#include "core/object/class_db.h"
#include "scene/resources/material.h"
#include "servers/rendering/rendering_server.h"
#include "servers/rendering/shader_language.h"
#include "servers/rendering/shader_types.h"

// Mariner engine patch G5a: fake interiors behind windows (BaseMaterial3D.interior_*): the view ray into a box room
// behind every window of the UV grid, looked up in a room image of an atlas; glass on top; lit windows at night.
// Images on lavapipe: engine/tests/g/interior.gd.

namespace TestMarinerG5 {

static Error compile_spatial(const String &p_code, String *r_error) {
	ShaderLanguage sl;
	ShaderLanguage::ShaderCompileInfo info;
	info.functions = ShaderTypes::get_singleton()->get_functions(RSE::SHADER_SPATIAL);
	info.render_modes = ShaderTypes::get_singleton()->get_modes(RSE::SHADER_SPATIAL);
	info.stencil_modes = ShaderTypes::get_singleton()->get_stencil_modes(RSE::SHADER_SPATIAL);
	info.shader_types = ShaderTypes::get_singleton()->get_types();
	ERR_PRINT_OFF;
	const Error err = sl.compile(p_code, info);
	ERR_PRINT_ON;
	*r_error = sl.get_error_text();
	return err;
}

static String material_code(const Ref<BaseMaterial3D> &p_material) {
	BaseMaterial3D::flush_changes();
	return RS::get_singleton()->shader_get_code(p_material->get_shader_rid());
}

TEST_CASE("[Mariner][G5a] BaseMaterial3D interior mapping") {
	Ref<StandardMaterial3D> material;
	material.instantiate();
	CHECK(material->get_interior_rooms() == Vector2(1, 1));
	CHECK(material->get_interior_room_size() == Vector3(4, 3, 4));
	CHECK(material->get_interior_atlas_size() == Vector2i(1, 1));
	CHECK(material->get_interior_back_wall() == doctest::Approx(0.5));
	CHECK(material->get_interior_brightness() == doctest::Approx(1.0));
	CHECK(material->get_interior_lights() == doctest::Approx(0.0));
	CHECK(material->get_interior_lit_fraction() == doctest::Approx(0.3));
	CHECK_FALSE(material_code(material).contains("texture_interior"));

	material->set_feature(BaseMaterial3D::FEATURE_INTERIOR, true);
	String code = material_code(material);
	CHECK(code.contains("uniform sampler2D texture_interior : source_color, hint_default_black"));
	CHECK(code.contains("textureGrad(texture_interior"));
	CHECK(code.contains("EMISSION += interior_light"));
	String error;
	CHECK_MESSAGE(compile_spatial(code, &error) == OK, error);

	// With emission, wetness and a height map at once.
	material->set_feature(BaseMaterial3D::FEATURE_EMISSION, true);
	material->set_feature(BaseMaterial3D::FEATURE_WETNESS, true);
	material->set_feature(BaseMaterial3D::FEATURE_HEIGHT_MAPPING, true);
	CHECK_MESSAGE(compile_spatial(material_code(material), &error) == OK, error);

	// Unshaded: the room is the albedo.
	material->set_shading_mode(BaseMaterial3D::SHADING_MODE_UNSHADED);
	code = material_code(material);
	CHECK(code.contains("ALBEDO = mix(ALBEDO, interior_light, interior_glass)"));
	CHECK_FALSE(code.contains("EMISSION += interior_light"));
	CHECK_MESSAGE(compile_spatial(code, &error) == OK, error);

	// Triplanar mapping has no window grid: no interior.
	material->set_flag(BaseMaterial3D::FLAG_UV1_USE_TRIPLANAR, true);
	CHECK_FALSE(material_code(material).contains("textureGrad(texture_interior"));

	material->set_interior_atlas_size(Vector2i(0, 3));
	CHECK(material->get_interior_atlas_size() == Vector2i(1, 3));
	material->set_interior_back_wall(2.0);
	CHECK(material->get_interior_back_wall() == doctest::Approx(0.95));
	material->set_interior_lit_fraction(-1.0);
	CHECK(material->get_interior_lit_fraction() == doctest::Approx(0.0));
	CHECK(bool(material->get("interior_enabled")));
	CHECK(ClassDB::has_property("BaseMaterial3D", "interior_texture"));
	CHECK(ClassDB::has_property("BaseMaterial3D", "interior_mask_texture"));
}

} // namespace TestMarinerG5
