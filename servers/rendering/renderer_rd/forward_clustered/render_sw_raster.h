/**************************************************************************/
/*  render_sw_raster.h                                                    */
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

// Mariner V5: software rasterizer of small triangles (MultiMesh.software_raster) for Forward+. The multimeshes
// flagged for it are left out of the hardware passes of the camera; their triangles are rasterized by compute into
// the visibility buffer of the viewport (named textures "mariner_swraster": "depth" R32UI (reverse Z float bits, 0
// empty), "payload" RGBA32UI (object << 24 | instance (objects from 1), triangle, vertex colour RGBA8, bit 0: negative
// binormal), "attributes" RGBA32UI (normal, tangent: octahedral snorm16 x 2 in object space; UV as float bits),
// "stats" R32UI 4x1 (triangles, pixels, too large, crossing the near plane)). A material with render_mode
// visibility_resolve shades it (V5-T2): its surface is drawn as one full screen triangle in the depth prepass and the
// opaque pass, the fragment function gets VERTEX, NORMAL, TANGENT, UV, COLOR of the pixel from these textures.

#include "core/math/projection.h"
#include "core/templates/local_vector.h"
#include "servers/rendering/renderer_rd/shaders/forward_clustered/sw_raster.glsl.gen.h"
#include "servers/rendering/rendering_device.h"

class RenderDataRD;
class RenderSceneBuffersRD;

namespace RendererSceneRenderImplementation {

class RenderSoftwareRaster {
public:
	struct Item {
		RID multimesh;
		Transform3D transform; // The multimesh node's.
		uint64_t owner = 0; // The geometry instance.
		// Mariner V5-T3: the instances from the camera's cull (the software bucket): data, its first instance, room;
		// the instance count at command_word + 1 of command_buffer. Else the multimesh's own.
		RID source_buffer;
		uint32_t source_offset = 0;
		uint32_t source_capacity = 0;
		RID command_buffer;
		uint32_t command_word = 0;
	};

private:
	SwRasterShaderRD shader;
	RID version;
	RID shader_rd[2];
	RID pipeline[2];
	RID dummy_buffer; // Commands of a non indirect multimesh.
	RID bounds_buffer; // The screen rectangle of each object (see sw_raster.glsl), for the resolve draws.
	bool initialized = false;
	LocalVector<Item> items;

	void _initialize();

public:
	enum {
		MAX_OBJECTS = 127, // Object ids 1-127: 7 bits of the instance flags of the resolve draw (8 in the payload).
		MAX_PIXELS_SOFTWARE = 32, // V5-T3: instances at most this many pixels across (bounding sphere) are drawn here.
	};

	void clear() { items.clear(); }
	// Returns the object id of the multimesh in the payload (1 and up), 0 when it is not drawn.
	uint32_t add(RID p_multimesh, const Transform3D &p_transform, uint64_t p_owner = 0);
	const Item &get_item(uint32_t p_index) const { return items[p_index]; }
	void set_item_source(uint32_t p_index, RID p_buffer, uint32_t p_offset, uint32_t p_capacity, RID p_commands, uint32_t p_command_word);
	bool has_items() const { return !items.is_empty(); }
	RID get_bounds_buffer() const { return bounds_buffer; }
	uint32_t get_item_count() const { return items.size(); }
	// Rasterizes the items of the frame into the visibility buffer of the viewport (cleared first).
	void render(const RenderDataRD *p_render_data);

	~RenderSoftwareRaster();
};

} // namespace RendererSceneRenderImplementation
