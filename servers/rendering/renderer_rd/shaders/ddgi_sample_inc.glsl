// Mariner E12: sampling the DDGI probes (see ddgi_data_inc.glsl). The including shader declares the parameter block
// and the atlases and defines DDGI_PARAMS (a DDGIData), DDGI_IRRADIANCE, DDGI_DISTANCE, DDGI_PROBE_DATA (texture2D)
// and DDGI_SAMPLER (linear, clamp) before including this file.

// Irradiance (rgb, as ambient light, with the energy applied) and coverage (a: 0 outside the grid, or no probe data).
// r_inside: how far the point is inside the grid (0 outside, 1 more than a cell inside), with or without probe data.
vec4 ddgi_sample(vec3 p, vec3 n, vec3 to_eye, out float r_inside) {
	DDGIData d = DDGI_PARAMS;
	ivec3 count = d.probe_count.xyz;
	float spacing = d.spacing.x;
	vec3 biased = p + (n * 0.2 + to_eye * 0.8) * d.spacing.z;
	vec3 local = (biased - vec3(d.grid_min.xyz) * spacing) * d.spacing.y;

	// Fade out over the outermost cell of the grid.
	vec3 edge = min(local, vec3(count - 1) - local);
	float coverage = clamp(min(edge.x, min(edge.y, edge.z)), 0.0, 1.0);
	r_inside = coverage;
	if (coverage <= 0.0) {
		return vec4(0.0);
	}

	ivec3 base = clamp(ivec3(floor(local)), ivec3(0), count - 2);
	vec3 alpha = clamp(local - vec3(base), vec3(0.0), vec3(1.0));
	vec2 irradiance_uv_n = vec3_to_oct(n); // [0, 1]

	vec3 sum = vec3(0.0);
	float weight_sum = 0.0;
	for (int i = 0; i < 8; i++) {
		ivec3 offset = ivec3(i & 1, (i >> 1) & 1, (i >> 2) & 1);
		ivec3 cell = d.grid_min.xyz + base + offset;
		ivec3 slot = ddgi_cell_to_slot(cell, count);
		vec3 probe_pos = (vec3(cell) + texelFetch(sampler2D(DDGI_PROBE_DATA, DDGI_SAMPLER), ddgi_probe_texel(slot, count), 0).xyz) * spacing;

		// Smooth backface weight: probes behind the surface count less (but not zero, for thin geometry).
		vec3 to_probe = normalize(probe_pos - p);
		float wrap = (dot(to_probe, n) + 1.0) * 0.5;
		float weight = wrap * wrap + 0.2;

		// Chebyshev visibility from the distance moments of the probe in the direction of the (biased) point.
		vec3 probe_to_point = biased - probe_pos;
		float dist = length(probe_to_point);
		vec2 moments = textureLod(sampler2D(DDGI_DISTANCE, DDGI_SAMPLER), ddgi_atlas_uv(slot, count, probe_to_point / max(dist, 1e-4), DDGI_DISTANCE_TEXELS, d.atlas_inv_size.zw), 0.0).rg;
		float visibility = 1.0;
		if (dist > moments.x) {
			float variance = abs(moments.x * moments.x - moments.y);
			float delta = dist - moments.x;
			visibility = variance / (variance + delta * delta);
			visibility = visibility * visibility * visibility;
		}
		weight *= max(0.05, visibility);
		weight = max(1e-6, weight);
		// Crush tiny weights (light leaks through thin walls).
		const float crush = 0.2;
		if (weight < crush) {
			weight *= weight * weight / (crush * crush);
		}
		vec3 tri = mix(vec3(1.0) - alpha, alpha, vec3(offset));
		weight *= tri.x * tri.y * tri.z;

		vec2 px = vec2(ddgi_tile_origin(slot, count, DDGI_IRRADIANCE_TEXELS) + 1) + irradiance_uv_n * float(DDGI_IRRADIANCE_TEXELS);
		vec4 irradiance = textureLod(sampler2D(DDGI_IRRADIANCE, DDGI_SAMPLER), px * d.atlas_inv_size.xy, 0.0);
		weight *= irradiance.a; // Inactive probes (inside geometry) and probes without data yet.

		sum += irradiance.rgb * weight;
		weight_sum += weight;
	}
	if (weight_sum < 1e-5) {
		return vec4(0.0);
	}
	return vec4(sum / weight_sum * d.spacing.w, coverage);
}
