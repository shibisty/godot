#[compute]

#version 460

#VERSION_DEFINES

// Mariner L1: screen space probes of the DDGI (Environment.ddgi_screen_probes_enabled), in the manner of the screen
// probes of AMD GI-1.0 / FidelityFX Brixelizer GI (MIT) and Lumen, over the hardware raytracing scene:
//  MODE_PLACE       one probe per tile of pixels, on a (per frame jittered) pixel of the visible surface;
//  (ddgi_trace.glsl MODE_SCREEN_PROBES traces 8x8 world octahedral directions per probe, the upper hemisphere)
//  MODE_INTEGRATE   one work group per probe: the probe of the previous frame at the same surface point (reprojected)
//                   gives the history of each texel; the blend is projected to L1 spherical harmonics (irradiance);
//  MODE_FILTER      the SH of each probe averaged with its neighbours on the same surface (plane distance, normal);
//  MODE_STORE_COLOR the lit color of the frame and its linear depth, for the hits of the next frame's rays.

#define MAX_VIEWS 2

#include "../oct_inc.glsl"
#include "../scene_data_inc.glsl"
#include "../ddgi_data_inc.glsl"

layout(set = 0, binding = 0, std140) uniform SceneDataBlock {
	SceneData data;
	SceneData prev_data;
}
scene_data_block;

layout(push_constant, std430) uniform Params {
	uint grid_x; // Probes across.
	uint grid_y; // Probes down.
	uint tile; // Pixels per probe.
	uint frame_index;
	uint width; // Internal size.
	uint height;
	float hysteresis;
	uint has_history;
}
params;

// Linear view depth and view position of a pixel from the depth buffer (reverse Z: 0 is the far plane / sky).
vec3 view_position(vec2 uv, float depth) {
	vec4 p = scene_data_block.data.inv_projection_matrix * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return p.xyz / p.w;
}

uint hash(uint x) {
	x ^= x >> 16;
	x *= 0x7feb352du;
	x ^= x >> 15;
	x *= 0x846ca68bu;
	x ^= x >> 16;
	return x;
}

#ifdef MODE_PLACE

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 1) uniform texture2D depth_buffer;
layout(set = 0, binding = 2) uniform texture2D normal_roughness_buffer;
layout(set = 0, binding = 3) uniform sampler nearest_sampler;
layout(set = 0, binding = 4, std430) restrict writeonly buffer Probes {
	DDGIScreenProbe probes[];
}
probes;

void main() {
	uvec2 probe = gl_GlobalInvocationID.xy;
	if (probe.x >= params.grid_x || probe.y >= params.grid_y) {
		return;
	}
	DDGIScreenProbe result;
	result.position = vec4(0.0);
	result.normal = vec4(0.0, 1.0, 0.0, 0.0);
	ivec2 tile_origin = ivec2(probe * params.tile);
	ivec2 size = ivec2(params.width, params.height);
	// A random pixel of the tile each frame (the probes cover the tile over the frames, as the rays cover the
	// texels); up to four tries for a pixel that is not sky.
	uint h = hash(probe.x * 1973u + probe.y * 9277u + params.frame_index * 26699u);
	for (int i = 0; i < 4; i++) {
		h = hash(h + uint(i));
		ivec2 px = tile_origin + ivec2(h % params.tile, (h >> 8u) % params.tile);
		if (i == 3) {
			px = tile_origin + ivec2(params.tile / 2u); // The center, last.
		}
		px = min(px, size - 1);
		float depth = texelFetch(sampler2D(depth_buffer, nearest_sampler), px, 0).r;
		if (depth <= 0.0) {
			continue;
		}
		vec3 n_raw = texelFetch(sampler2D(normal_roughness_buffer, nearest_sampler), px, 0).xyz * 2.0 - 1.0;
		if (dot(n_raw, n_raw) < 0.25) {
			continue; // No normal written (unshaded, or not in the prepass).
		}
		vec3 view = view_position((vec2(px) + 0.5) / vec2(size), depth);
		mat4 inv_view = ddgi_affine_to_mat4(scene_data_block.data.inv_view_matrix);
		result.position = vec4((inv_view * vec4(view, 1.0)).xyz, -view.z);
		result.normal = vec4(normalize(mat3(inv_view) * normalize(n_raw)), 0.0);
		break;
	}
	probes.probes[probe.y * params.grid_x + probe.x] = result;
}

#endif

#ifdef MODE_INTEGRATE

#define TEXELS DDGI_SCREEN_PROBE_TEXELS
#define TEXEL_COUNT (TEXELS * TEXELS)

layout(local_size_x = TEXELS, local_size_y = TEXELS, local_size_z = 1) in;

layout(set = 0, binding = 1, rgba16f) uniform restrict readonly image2D trace_image;
layout(set = 0, binding = 2, rgba16f) uniform restrict readonly image2D history_image;
layout(set = 0, binding = 3, rgba16f) uniform restrict writeonly image2D radiance_image;
layout(set = 0, binding = 4, std430) restrict readonly buffer Probes {
	DDGIScreenProbe probes[];
}
probes;
layout(set = 0, binding = 5, std430) restrict readonly buffer PreviousProbes {
	DDGIScreenProbe probes[];
}
previous_probes;
layout(set = 0, binding = 6, std430) restrict writeonly buffer SH {
	uvec4 header;
	vec4 sh[]; // 3 per probe (r, g, b): L00, L1-1, L10, L11.
}
sh_buffer;

shared vec4 s_r[TEXEL_COUNT];
shared vec4 s_g[TEXEL_COUNT];
shared vec4 s_b[TEXEL_COUNT];
shared float s_w[TEXEL_COUNT];

void main() {
	uvec2 probe = gl_WorkGroupID.xy;
	uvec2 local = gl_LocalInvocationID.xy;
	uint li = gl_LocalInvocationIndex;
	uint index = probe.y * params.grid_x + probe.x;
	ivec2 texel = ivec2(probe * uint(TEXELS) + local);
	DDGIScreenProbe sp = probes.probes[index];

	vec4 value = vec4(0.0);
	if (sp.position.w > 0.0) {
		value = imageLoad(trace_image, texel);
		// History: the probe of the previous frame closest to this probe's surface point, around where the point was
		// on screen then. Accepted on the same plane and with a similar normal (else the probe starts over).
		if (params.has_history != 0u) {
			vec4 clip = scene_data_block.prev_data.projection_matrix * (ddgi_affine_to_mat4(scene_data_block.prev_data.view_matrix) * vec4(sp.position.xyz, 1.0));
			if (clip.w > 1e-5) {
				vec2 px = ((clip.xy / clip.w) * 0.5 + 0.5) * vec2(params.width, params.height);
				ivec2 center = ivec2(floor(px / float(params.tile)));
				// About the size of a tile on the surface at this depth.
				float tile_size = sp.position.w * float(params.tile) * 2.0 / (abs(scene_data_block.data.projection_matrix[1][1]) * float(params.height));
				float best = 1e20;
				ivec2 best_probe = ivec2(-1);
				for (int y = -1; y <= 1; y++) {
					for (int x = -1; x <= 1; x++) {
						ivec2 c = center + ivec2(x, y);
						if (any(lessThan(c, ivec2(0))) || c.x >= int(params.grid_x) || c.y >= int(params.grid_y)) {
							continue;
						}
						DDGIScreenProbe pp = previous_probes.probes[c.y * int(params.grid_x) + c.x];
						if (pp.position.w <= 0.0 || dot(pp.normal.xyz, sp.normal.xyz) < 0.8) {
							continue;
						}
						vec3 delta = pp.position.xyz - sp.position.xyz;
						float plane = abs(dot(delta, sp.normal.xyz));
						float dist = length(delta);
						if (plane > 0.02 * sp.position.w + 0.05 || dist > tile_size * 2.0 + 0.05) {
							continue;
						}
						if (dist < best) {
							best = dist;
							best_probe = c;
						}
					}
				}
				if (best_probe.x >= 0) {
					vec4 history = imageLoad(history_image, best_probe * TEXELS + ivec2(local));
					// Texels below the horizon of the probe have no ray (a = 0): only the traced ones blend.
					value = value.a > 0.0 ? mix(value, history, params.hysteresis) : vec4(0.0);
				}
			}
		}
	}
	imageStore(radiance_image, texel, value);

	// L1 SH projection, weighted by the solid angle of the octahedral texel (dw ~ 1 / |v|^3 for the point v of the
	// octahedron |x| + |y| + |z| = 1 under the texel).
	vec2 e = ((vec2(local) + 0.5) / float(TEXELS)) * 2.0 - 1.0;
	vec3 v = vec3(e, 1.0 - abs(e.x) - abs(e.y));
	float w = 1.0 / pow(length(v), 3.0);
	vec3 dir = oct_to_vec3(e);
	vec4 y = vec4(0.282095, 0.488603 * dir.y, 0.488603 * dir.z, 0.488603 * dir.x) * w;
	s_r[li] = value.r * y;
	s_g[li] = value.g * y;
	s_b[li] = value.b * y;
	s_w[li] = w;
	barrier();
	for (uint stride = TEXEL_COUNT / 2u; stride > 0u; stride >>= 1u) {
		if (li < stride) {
			s_r[li] += s_r[li + stride];
			s_g[li] += s_g[li + stride];
			s_b[li] += s_b[li + stride];
			s_w[li] += s_w[li + stride];
		}
		barrier();
	}
	if (li == 0u) {
		float norm = sp.position.w > 0.0 ? 4.0 * 3.14159265359 / max(s_w[0], 1e-6) : 0.0;
		sh_buffer.sh[index * 3u + 0u] = s_r[0] * norm;
		sh_buffer.sh[index * 3u + 1u] = s_g[0] * norm;
		sh_buffer.sh[index * 3u + 2u] = s_b[0] * norm;
	}
}

#endif

#ifdef MODE_FILTER

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 1, std430) restrict readonly buffer Probes {
	DDGIScreenProbe probes[];
}
probes;
layout(set = 0, binding = 2, std430) restrict readonly buffer SH {
	uvec4 header;
	vec4 sh[];
}
sh_in;
layout(set = 0, binding = 3, std430) restrict writeonly buffer SHFiltered {
	uvec4 header;
	vec4 sh[];
}
sh_out;

void main() {
	ivec2 probe = ivec2(gl_GlobalInvocationID.xy);
	if (probe.x >= int(params.grid_x) || probe.y >= int(params.grid_y)) {
		return;
	}
	uint index = uint(probe.y) * params.grid_x + uint(probe.x);
	DDGIScreenProbe sp = probes.probes[index];
	vec4 r = vec4(0.0);
	vec4 g = vec4(0.0);
	vec4 b = vec4(0.0);
	if (sp.position.w > 0.0) {
		float weight_sum = 0.0;
		float tolerance = 0.02 * sp.position.w + 0.05;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				ivec2 c = probe + ivec2(x, y);
				if (any(lessThan(c, ivec2(0))) || c.x >= int(params.grid_x) || c.y >= int(params.grid_y)) {
					continue;
				}
				uint ci = uint(c.y) * params.grid_x + uint(c.x);
				DDGIScreenProbe cp = probes.probes[ci];
				if (cp.position.w <= 0.0) {
					continue;
				}
				float plane = abs(dot(cp.position.xyz - sp.position.xyz, sp.normal.xyz));
				float wn = max(dot(cp.normal.xyz, sp.normal.xyz), 0.0);
				float w = (x == 0 && y == 0 ? 1.0 : (x == 0 || y == 0 ? 0.5 : 0.25)) * max(0.0, 1.0 - plane / tolerance) * wn * wn;
				if (w <= 0.0) {
					continue;
				}
				r += sh_in.sh[ci * 3u + 0u] * w;
				g += sh_in.sh[ci * 3u + 1u] * w;
				b += sh_in.sh[ci * 3u + 2u] * w;
				weight_sum += w;
			}
		}
		if (weight_sum > 0.0) {
			r /= weight_sum;
			g /= weight_sum;
			b /= weight_sum;
		}
	}
	sh_out.sh[index * 3u + 0u] = r;
	sh_out.sh[index * 3u + 1u] = g;
	sh_out.sh[index * 3u + 2u] = b;
}

#endif

#ifdef MODE_STORE_COLOR

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 1) uniform texture2D color_buffer;
layout(set = 0, binding = 2) uniform texture2D depth_buffer;
layout(set = 0, binding = 3) uniform sampler nearest_sampler;
layout(set = 0, binding = 4, rgba16f) uniform restrict writeonly image2D last_color_image;

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (px.x >= int(params.width) || px.y >= int(params.height)) {
		return;
	}
	float depth = texelFetch(sampler2D(depth_buffer, nearest_sampler), px, 0).r;
	vec4 result = vec4(0.0);
	if (depth > 0.0) {
		vec3 color = texelFetch(sampler2D(color_buffer, nearest_sampler), px, 0).rgb;
		if (any(isnan(color)) || any(isinf(color))) {
			color = vec3(0.0);
		}
		vec3 view = view_position((vec2(px) + 0.5) / vec2(params.width, params.height), depth);
		result = vec4(clamp(color, vec3(0.0), vec3(65000.0)), -view.z);
	}
	imageStore(last_color_image, px, result);
}

#endif
