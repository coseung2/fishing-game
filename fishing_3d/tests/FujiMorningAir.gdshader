shader_type fog;
// renderer: forward_plus
// Original Fuji south-forecourt atmosphere study. No sky, light or water edits.
// Keep the three broad shapes spatially fixed: this is moisture, not smoke.

float lobe(vec2 p, vec2 center, vec2 radii) {
	vec2 d = p - center;
	vec2 q = vec2(dot(d, vec2(0.958, -0.287)), dot(d, vec2(0.287, 0.958))) / radii;
	return 1.0 - smoothstep(0.05, 1.0, dot(q, q));
}

float bell(float v) {
	return exp(-v * v);
}

// Signed in metres. Mirrors the admitted FujiLake. Previous dry bounds,
// shrine island and causeway are padded below, not extended onto the stone.
float stock_shore(vec2 xz) {
	vec2 v = (xz - vec2(0.0, -74.0)) / vec2(100.0, 84.0);
	float a = dot(v, v) > 0.000001 ? atan(v.y, v.x) : 0.0;
	float lake_edge = 1.0 + 0.06 * sin(a * 3.0 + 1.1) + 0.04 * sin(a * 5.0 + 0.2);
	return (length(v) - lake_edge) * 84.0;
}

void fog() {
	vec2 p = WORLD_POSITION.xz;
	float h = WORLD_POSITION.y;
	float height_mask = smoothstep(0.03, 0.40, h) * (1.0 - smoothstep(2.0, 3.15, h));
	if (height_mask > 0.0) {
		// Long, broken waterline pockets; a finer receding veil behind them.
		float left_bay = lobe(p, vec2(-35.0, -25.0), vec2(36.0, 21.0));
		float right_bay = lobe(p, vec2(10.0, -31.0), vec2(35.0, 26.0));
		float receding = lobe(p, vec2(8.0, -67.0), vec2(53.0, 26.0));
		float surface_layer = bell((h - 0.62) / 0.68);
		float shoulder_layer = bell((h - 1.07) / 0.89);
		float distance_layer = bell((h - 1.49) / 1.09);
		float near_density = 0.024 * left_bay * surface_layer + 0.022 * right_bay * shoulder_layer;
		float far_density = 0.008 * receding * distance_layer;

		float wet = 1.0 - smoothstep(-11.0, -2.0, stock_shore(p));
		float island_clearance = smoothstep(8.5, 14.0, length(p - vec2(34.0, -18.0)));
		float pier_x = smoothstep(1.7, 4.0, abs(p.x - 30.0));
		float pier_z = smoothstep(-14.0, -7.0, p.y);
		float causeway_clearance = mix(1.0, pier_x, pier_z);
		// Broaden the natural gap along the summit/reflection sightline.
		float reflection_x = -10.0 + 0.093 * (p.y - 23.0);
		float open_water = mix(0.36, 1.0, smoothstep(4.0, 12.0, abs(p.x - reflection_x)));
		float support = height_mask * wet * island_clearance * causeway_clearance * open_water;
		DENSITY = min(near_density + far_density, 0.029) * support;
		// Cool, translucent water scattering; stock sun supplies the warm response.
		ALBEDO = mix(vec3(0.76, 0.84, 0.89), vec3(0.94, 0.96, 0.98), smoothstep(0.4, 2.4, h));
		EMISSION = vec3(0.0);
	} else {
		DENSITY = 0.0;
		ALBEDO = vec3(0.0);
		EMISSION = vec3(0.0);
	}
}
