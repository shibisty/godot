/**************************************************************************/
/*  test_mariner_aa1.cpp                                                  */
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

TEST_FORCE_LINK(test_mariner_aa1)

#include "scene/resources/material.h"
#include "servers/rendering/rendering_server.h"
#include "servers/rendering/shader_language.h"
#include "servers/rendering/shader_types.h"

// Mariner engine patch AA1: an analytic alpha-scissor edge (BaseMaterial3D.ALPHA_ANTIALIASING_FRINGE, render_mode
// alpha_fringe, Forward+). The fully covered core is opaque, the edge pixels are blended in the transparent pass, far
// away the mipmapped alpha is the coverage. Measured on the AA bench (aa_bench_results.md); images and checks on
// lavapipe: engine/tests/aa/fringe.gd.

namespace TestMarinerAA1 {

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

TEST_CASE("[Mariner][AA1] render_mode alpha_fringe and its built-ins") {
	const ShaderLanguage::FunctionInfo &fragment = ShaderTypes::get_singleton()->get_functions(RSE::SHADER_SPATIAL)["fragment"];
	REQUIRE(fragment.built_ins.has("ALPHA_FRINGE_COORDINATE"));
	REQUIRE(fragment.built_ins.has("ALPHA_FRINGE_FAR"));
	CHECK(fragment.built_ins["ALPHA_FRINGE_COORDINATE"].type == ShaderLanguage::TYPE_VEC2);
	CHECK(fragment.built_ins["ALPHA_FRINGE_FAR"].type == ShaderLanguage::TYPE_VEC2);
	String error;
	CHECK_MESSAGE(compile_spatial("shader_type spatial;\nrender_mode alpha_fringe;\nuniform sampler2D t;\nvoid fragment() {\n\tALPHA = texture(t, UV).a;\n\tALPHA_SCISSOR_THRESHOLD = 0.5;\n\tALPHA_FRINGE_COORDINATE = UV * vec2(textureSize(t, 0));\n\tALPHA_FRINGE_FAR = vec2(1.0, 2.0);\n}\n", &error) == OK, error);
	CHECK(compile_spatial("shader_type spatial;\nvoid vertex() { ALPHA_FRINGE_FAR = vec2(1.0); }\n", &error) != OK); // Fragment only.
}

TEST_CASE("[Mariner][AA1] BaseMaterial3D alpha antialiasing: fringe") {
	CHECK(int(BaseMaterial3D::ALPHA_ANTIALIASING_FRINGE) == 3);
	Ref<StandardMaterial3D> material;
	material.instantiate();
	material->set_transparency(BaseMaterial3D::TRANSPARENCY_ALPHA_SCISSOR);
	material->set_alpha_antialiasing(BaseMaterial3D::ALPHA_ANTIALIASING_FRINGE);
	String code = material_code(material);
	CHECK(code.contains("alpha_fringe"));
	CHECK(code.contains("ALPHA_FRINGE_COORDINATE = UV * vec2(albedo_texture_size);"));
	CHECK_FALSE(code.contains("alpha_to_coverage"));
	CHECK_FALSE(code.contains("ALPHA_ANTIALIASING_EDGE")); // Not the alpha to coverage path (would make it transparent).
	String error;
	CHECK_MESSAGE(compile_spatial(code, &error) == OK, error);

	// Only with the alpha scissor: with the alpha hash the mode does nothing.
	material->set_transparency(BaseMaterial3D::TRANSPARENCY_ALPHA_HASH);
	code = material_code(material);
	CHECK_FALSE(code.contains("alpha_fringe"));
	CHECK_FALSE(code.contains("ALPHA_ANTIALIASING_EDGE"));
	CHECK_MESSAGE(compile_spatial(code, &error) == OK, error);

	// The alpha to coverage modes are unchanged.
	material->set_transparency(BaseMaterial3D::TRANSPARENCY_ALPHA_SCISSOR);
	material->set_alpha_antialiasing(BaseMaterial3D::ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE_AND_TO_ONE);
	code = material_code(material);
	CHECK(code.contains("alpha_to_coverage_and_one"));
	CHECK(code.contains("ALPHA_ANTIALIASING_EDGE = alpha_antialiasing_edge;"));
	CHECK_FALSE(code.contains("alpha_fringe"));
}

} // namespace TestMarinerAA1
