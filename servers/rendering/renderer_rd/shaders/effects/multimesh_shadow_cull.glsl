#[compute]

#version 450

#VERSION_DEFINES

// Mariner E14b: the instances of an indirect MultiMesh that a shadow pass needs. The generator (a compute shader of
// the game) writes its instances and their count (instance count of the first surface's command) as for the camera;
// for each shadow pass (a cascade, a spot light, a face of an omni light) the instances whose bounding sphere touches
// the pass are copied into a section of their own, with draw commands of their own.

layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

layout(set = 0, binding = 0, std430) restrict readonly buffer Source {
	vec4 data[];
}
source;

layout(set = 0, binding = 1, std430) restrict writeonly buffer Dest {
	vec4 data[];
}
dest;

layout(set = 0, binding = 2, std430) restrict readonly buffer SourceCommands {
	uint data[];
}
source_commands;

layout(set = 0, binding = 3, std430) restrict coherent buffer Counters {
	uint data[];
}
counters;

layout(set = 0, binding = 4, std430) restrict writeonly buffer DestCommands {
	uint data[];
}
dest_commands;

layout(push_constant, std430) uniform Params {
	vec4 planes[4]; // Side planes of the pass in the multimesh's space (normalized), inside: dot >= 0.
	vec4 sphere; // Bounding sphere of the mesh: center, radius.
	uint stride; // Floats per instance.
	uint source_offset; // Instances.
	uint section;
	uint capacity; // Instances per section.
	uint mode;
	uint surface_count;
	uint sections;
	uint pad;
}
params;

#define MODE_CULL 0
#define MODE_COMMANDS 1
#define COMMAND_STRIDE 5

void main() {
	uint index = gl_GlobalInvocationID.x;

	if (params.mode == MODE_COMMANDS) {
		// One thread per section and surface: the source command with the section's instance count.
		if (index >= params.sections * params.surface_count) {
			return;
		}
		uint section = index / params.surface_count;
		uint surface = index % params.surface_count;
		for (uint k = 0; k < COMMAND_STRIDE; k++) {
			dest_commands.data[index * COMMAND_STRIDE + k] = source_commands.data[surface * COMMAND_STRIDE + k];
		}
		dest_commands.data[index * COMMAND_STRIDE + 1] = counters.data[section];
		return;
	}

	uint count = min(source_commands.data[1], params.capacity);
	if (index >= count) {
		return;
	}
	uint vec4s = params.stride / 4;
	uint base = (params.source_offset + index) * vec4s;
	// 3D transform: three rows.
	vec4 r0 = source.data[base + 0];
	vec4 r1 = source.data[base + 1];
	vec4 r2 = source.data[base + 2];
	vec4 c = vec4(params.sphere.xyz, 1.0);
	vec3 center = vec3(dot(r0, c), dot(r1, c), dot(r2, c));
	float scale = max(length(vec3(r0.x, r1.x, r2.x)), max(length(vec3(r0.y, r1.y, r2.y)), length(vec3(r0.z, r1.z, r2.z))));
	float radius = params.sphere.w * scale;
	for (uint p = 0; p < 4; p++) {
		if (dot(params.planes[p].xyz, center) + params.planes[p].w < -radius) {
			return;
		}
	}
	uint slot = atomicAdd(counters.data[params.section], 1);
	uint dst = (params.section * params.capacity + slot) * vec4s;
	for (uint k = 0; k < vec4s; k++) {
		dest.data[dst + k] = source.data[base + k];
	}
}
