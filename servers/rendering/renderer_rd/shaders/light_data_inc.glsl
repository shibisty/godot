#define LIGHT_BAKE_DISABLED 0
#define LIGHT_BAKE_STATIC 1
#define LIGHT_BAKE_DYNAMIC 2

struct LightData { //this structure needs to be as packed as possible
	vec3 position;
	float inv_radius;

	vec3 direction;
	float size;

	vec3 color;
	float attenuation;

	mediump vec3 area_width;
	float cone_attenuation; // area lights: 1 / (range + diagonal/2)

	mediump vec3 area_height;
	float cone_angle; // area lights: max mipmaps

	float specular_amount;
	float shadow_opacity;
	float restir; // Mariner E20: 1.0 if the opaque pass gets this light from ReSTIR DI (it skips it).
	float clip; // Mariner G3: 1.0 if the light is clipped to its box (clip_x, clip_y, clip_z).

	vec4 atlas_rect; // rect in the shadow atlas
	mat4 shadow_matrix;
	float shadow_bias;
	float shadow_normal_bias;
	float transmittance_bias;
	float soft_shadow_size; // for spot, it's the size in uv coordinates of the light, for omni it's the span angle
	float soft_shadow_scale; // scales the shadow kernel for blurrier shadows
	uint mask;
	float volumetric_fog_energy;
	uint bake_mode;
	vec4 projector_rect; //projector rect in srgb decal atlas
	// Mariner G3: the clip box (Light3D.clip_volume_*) in view space: the box coordinate along axis i (-1 .. 1 inside) is
	// dot(clip_i.xyz, vertex) + clip_i.w.
	vec4 clip_x;
	vec4 clip_y;
	vec4 clip_z;
};

// Mariner G3: whether a point (view space) is inside the light's clip box (true without a box).
bool light_clip_inside(vec4 p_clip_x, vec4 p_clip_y, vec4 p_clip_z, float p_clip, vec3 p_vertex) {
	if (p_clip < 0.5) {
		return true;
	}
	vec3 local = vec3(dot(p_clip_x.xyz, p_vertex) + p_clip_x.w, dot(p_clip_y.xyz, p_vertex) + p_clip_y.w, dot(p_clip_z.xyz, p_vertex) + p_clip_z.w);
	return all(lessThanEqual(abs(local), vec3(1.0)));
}

#define REFLECTION_AMBIENT_DISABLED 0
#define REFLECTION_AMBIENT_ENVIRONMENT 1
#define REFLECTION_AMBIENT_COLOR 2

struct ReflectionData {
	vec3 box_extents;
	float index;
	vec3 box_offset;
	uint mask;
	vec3 ambient; // ambient color
	float intensity;
	float blend_distance;
	bool exterior;
	bool box_project;
	uint ambient_mode;
	float exposure_normalization;
	float pad0;
	float pad1;
	float pad2;
	//0-8 is intensity,8-9 is ambient, mode
	mat4 local_matrix; // up to here for spot and omni, rest is for directional
	// notes: for ambientblend, use distance to edge to blend between already existing global environment
};

struct DirectionalLightData {
	vec3 direction;
	float energy; // needs to be highp to avoid NaNs being created with high energy values (i.e. when using physical light units and over-exposing the image)
	vec3 color;
	float size;
	float specular;
	uint mask;
	float softshadow_angle;
	float soft_shadow_scale;
	bool blend_splits;
	float shadow_opacity;
	float fade_from;
	float fade_to;
	uint sscs_index;
	uint pad;
	uint bake_mode;
	float volumetric_fog_energy;
	vec4 shadow_bias;
	vec4 shadow_normal_bias;
	vec4 shadow_transmittance_bias;
	vec4 shadow_z_range;
	vec4 shadow_range_begin;
	vec4 shadow_split_offsets;
	mat4 shadow_matrix1;
	mat4 shadow_matrix2;
	mat4 shadow_matrix3;
	mat4 shadow_matrix4;
	vec2 uv_scale1;
	vec2 uv_scale2;
	vec2 uv_scale3;
	vec2 uv_scale4;
	mat4 object_shadow_matrix; // Mariner E10b: view space -> object shadow map.
	vec4 object_shadow_params; // Mariner E10b: x enabled, y bias, z normal bias, w pixel size.
	vec4 contact_shadow_params; // Mariner E11: x reads the contact shadow mask; E20b: y channel of the ray traced shadow (index + 1); E20d: z traced only beyond the shadow maps.
	mat4 translucent_shadow_matrix; // Mariner E21: view space -> translucent shadow map (uv, distance / far).
	vec4 translucent_shadow_params; // Mariner E21: x enabled, y far distance, z bias, w texel size.
};
