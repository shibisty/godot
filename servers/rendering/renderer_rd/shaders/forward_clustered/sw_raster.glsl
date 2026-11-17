#[compute]

#version 450

#VERSION_DEFINES

// Mariner V5: software rasterizer of small triangles (MultiMesh.software_raster), after the hierarchical scheme of
// Laine & Karras 2011 / Nanite 2021 (bins -> tiles -> pixels by triangle size; written for Godot). One invocation per
// triangle of an instance: the triangle is transformed, culled (behind the camera, outside the screen, too large for
// this path) and its pixels walked with edge functions. Two passes over the same triangles:
//   MODE_DEPTH    atomicMax of the depth (reverse Z: larger is nearer) into the visibility depth;
//   MODE_PAYLOAD  where the triangle's depth is the stored one, its object, instance and triangle into the payload.
// 32-bit atomics only (Vulkan and Direct3D 12 alike).

#define MAX_PIXELS_ACROSS 32 // Larger triangles are not drawn by this path.

layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

layout(set = 0, binding = 0, std430) restrict readonly buffer Vertices {
	uint data[];
}
vertices;

layout(set = 0, binding = 1, std430) restrict readonly buffer Indices {
	uint data[];
}
indices;

layout(set = 0, binding = 2, std430) restrict readonly buffer Instances {
	float data[];
}
instances;

layout(set = 0, binding = 3, std430) restrict readonly buffer Commands {
	uint data[]; // Indirect multimesh: [1] is the instance count of the first surface.
}
commands;

layout(set = 0, binding = 4, r32ui) uniform restrict uimage2D depth_image;
layout(set = 0, binding = 5, rg32ui) uniform restrict uimage2D payload_image;
layout(set = 0, binding = 6, r32ui) uniform restrict uimage2D stats_image; // Triangles drawn, pixels, too large, near.

layout(push_constant, std430) uniform Params {
	mat4 view_projection; // Camera projection * view * the multimesh node's transform.
	vec4 position_scale; // Compressed positions: AABB size (xyz).
	vec4 position_offset; // AABB position (xyz).
	uint instance_count; // 0xFFFFFFFF: from the indirect command.
	uint stride; // Floats per instance.
	uint base_offset; // Floats to the first instance of this frame.
	uint object_id; // Upper 8 bits of the payload's instance word.
	uint width;
	uint height;
	uint triangle_count;
	uint flags;
}
params;

#define FLAG_INDEX_16 1u
#define FLAG_COMPRESSED 2u

vec3 vertex_position(uint i) {
	if ((params.flags & FLAG_COMPRESSED) != 0u) {
		uint a = vertices.data[i * 2u];
		uint b = vertices.data[i * 2u + 1u];
		vec3 n = vec3(float(a & 0xFFFFu), float(a >> 16u), float(b & 0xFFFFu)) / 65535.0;
		return n * params.position_scale.xyz + params.position_offset.xyz;
	}
	return vec3(uintBitsToFloat(vertices.data[i * 3u]), uintBitsToFloat(vertices.data[i * 3u + 1u]), uintBitsToFloat(vertices.data[i * 3u + 2u]));
}

uint vertex_index(uint i) {
	if ((params.flags & FLAG_INDEX_16) != 0u) {
		uint word = indices.data[i >> 1u];
		return (i & 1u) != 0u ? word >> 16u : word & 0xFFFFu;
	}
	return indices.data[i];
}

float edge(vec2 a, vec2 b, vec2 p) {
	return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x);
}

void main() {
	uint id = (gl_WorkGroupID.y * gl_NumWorkGroups.x + gl_WorkGroupID.x) * 64u + gl_LocalInvocationID.x;
	uint instance = id / params.triangle_count;
	uint triangle = id % params.triangle_count;
	uint count = params.instance_count == 0xFFFFFFFFu ? commands.data[1] : params.instance_count;
	if (instance >= count) {
		return;
	}
	uint base = params.base_offset + instance * params.stride;
	// Godot's 3D multimesh layout: the three rows of the 3x4 transform.
	vec4 r0 = vec4(instances.data[base + 0u], instances.data[base + 1u], instances.data[base + 2u], instances.data[base + 3u]);
	vec4 r1 = vec4(instances.data[base + 4u], instances.data[base + 5u], instances.data[base + 6u], instances.data[base + 7u]);
	vec4 r2 = vec4(instances.data[base + 8u], instances.data[base + 9u], instances.data[base + 10u], instances.data[base + 11u]);

	vec4 clip[3];
	for (uint k = 0u; k < 3u; k++) {
		vec4 p = vec4(vertex_position(vertex_index(triangle * 3u + k)), 1.0);
		vec4 w = vec4(dot(r0, p), dot(r1, p), dot(r2, p), 1.0);
		clip[k] = params.view_projection * w;
	}
	if (min(clip[0].w, min(clip[1].w, clip[2].w)) <= 1e-4) {
#ifdef MODE_DEPTH
		imageAtomicAdd(stats_image, ivec2(3, 0), 1u);
#endif
		return; // Crosses the near plane: the hardware path draws such objects (V5-T3).
	}
	vec2 size = vec2(params.width, params.height);
	vec2 s0 = (clip[0].xy / clip[0].w * 0.5 + 0.5) * size;
	vec2 s1 = (clip[1].xy / clip[1].w * 0.5 + 0.5) * size;
	vec2 s2 = (clip[2].xy / clip[2].w * 0.5 + 0.5) * size;
	vec3 z = vec3(clip[0].z / clip[0].w, clip[1].z / clip[1].w, clip[2].z / clip[2].w);
	float area = edge(s0, s1, s2);
	if (abs(area) < 1e-8) {
		return;
	}
	if (area < 0.0) { // Either winding (no back face culling): the depth test keeps the front.
		vec2 t = s1;
		s1 = s2;
		s2 = t;
		z = z.xzy;
		area = -area;
	}
	vec2 lo = floor(min(s0, min(s1, s2)) - 0.5);
	vec2 hi = ceil(max(s0, max(s1, s2)) - 0.5);
	lo = max(lo, vec2(0.0));
	hi = min(hi, size - 1.0);
	if (any(greaterThan(lo, hi))) {
		return; // Off screen.
	}
	if (hi.x - lo.x >= float(MAX_PIXELS_ACROSS) || hi.y - lo.y >= float(MAX_PIXELS_ACROSS)) {
#ifdef MODE_DEPTH
		imageAtomicAdd(stats_image, ivec2(2, 0), 1u);
#endif
		return;
	}
	if (max(z.x, max(z.y, z.z)) <= 0.0) {
		return; // Beyond the far plane.
	}
	float inv_area = 1.0 / area;
	uint pixels = 0u;
	for (float y = lo.y; y <= hi.y; y += 1.0) {
		for (float x = lo.x; x <= hi.x; x += 1.0) {
			vec2 p = vec2(x, y) + 0.5;
			float w0 = edge(s1, s2, p);
			float w1 = edge(s2, s0, p);
			float w2 = edge(s0, s1, p);
			if (w0 < 0.0 || w1 < 0.0 || w2 < 0.0) {
				continue;
			}
			float d = (w0 * z.x + w1 * z.y + w2 * z.z) * inv_area;
			if (d <= 0.0 || d > 1.0) {
				continue;
			}
			ivec2 px = ivec2(x, y);
			uint du = floatBitsToUint(d);
#ifdef MODE_DEPTH
			imageAtomicMax(depth_image, px, du);
			pixels++;
#else
			if (imageLoad(depth_image, px).r == du) {
				imageStore(payload_image, px, uvec4((params.object_id << 24u) | (instance & 0xFFFFFFu), triangle, 0u, 0u));
			}
#endif
		}
	}
#ifdef MODE_DEPTH
	imageAtomicAdd(stats_image, ivec2(0, 0), 1u);
	imageAtomicAdd(stats_image, ivec2(1, 0), pixels);
#endif
}
