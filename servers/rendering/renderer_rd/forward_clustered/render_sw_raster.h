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
// empty), "payload" RG32UI (object << 24 | instance, triangle), "stats" R32UI 4x1 (triangles, pixels, too large,
// crossing the near plane)), which a material with render_mode visibility_resolve shades (V5-T2).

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
	};

private:
	SwRasterShaderRD shader;
	RID version;
	RID shader_rd[2];
	RID pipeline[2];
	RID dummy_buffer; // Commands of a non indirect multimesh.
	bool initialized = false;
	LocalVector<Item> items;

	void _initialize();

public:
	enum {
		MAX_OBJECTS = 256, // Object ids fit in 8 bits of the payload.
	};

	void clear() { items.clear(); }
	void add(RID p_multimesh, const Transform3D &p_transform);
	bool has_items() const { return !items.is_empty(); }
	uint32_t get_item_count() const { return items.size(); }
	// Rasterizes the items of the frame into the visibility buffer of the viewport (cleared first).
	void render(const RenderDataRD *p_render_data);

	~RenderSoftwareRaster();
};

} // namespace RendererSceneRenderImplementation
