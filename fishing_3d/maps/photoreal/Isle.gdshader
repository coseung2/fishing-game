shader_type spatial;
// renderer: forward_plus
// An island a kilometre and more away (OffshoreRock.island). COLOR.r is how
// wooded it is, COLOR.g how light its rock. One air-perspective rule for every
// island: the distance sets how much of it is left and the rest is the sky's
// horizon colour (brighter and yellower toward the sun). Rock and forest are
// projected on the three faces so cliffs never show stretched vertical grain.
render_mode specular_schlick_ggx, cull_disabled, fog_disabled;
global uniform vec4 far_air;
global uniform vec3 day_light;
uniform vec3 sun_way = vec3(0.0, 0.6, 0.8);
varying vec3 wp;
varying vec3 wn;

float h1(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h1(i), h1(i + vec3(1, 0, 0)), f.x), mix(h1(i + vec3(0, 1, 0)), h1(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h1(i + vec3(0, 0, 1)), h1(i + vec3(1, 0, 1)), f.x), mix(h1(i + vec3(0, 1, 1)), h1(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
// Triplanar projection of a three-dimensional noise field (x: zy, y: xz, z: xy).
float tri3(vec3 p, float freq, vec3 w) {
	return n3(vec3(p.z * freq, p.y * freq, p.x * freq * 0.37 + 2.0)) * w.x
		+ n3(vec3(p.x * freq + 7.0, p.y * freq * 0.37, p.z * freq)) * w.y
		+ n3(vec3(p.x * freq, p.z * freq + 4.0, p.y * freq * 0.37 + 9.0)) * w.z;
}
// Bedded rock on a side face: qx along the face, qy up it. The strata are
// warped and never drawn out in long vertical streaks.
float strata(float qx, float qy) {
	float warp = n3(vec3(qx * 0.023, qy * 0.045, 4.0)) - 0.5;
	float y = qy + 3.2 * warp;
	return n3(vec3(qx * 0.070, y * 0.24, qx * 0.024 + 3.0)) * 0.62
		+ n3(vec3(qx * 0.205, y * 0.60, qx * 0.070 + 11.0)) * 0.38;
}
// Share of the island's own colour left at distance: 65% at 0.8 km, 45% at
// 1.5 km, 22% at 3 km, 10% from 5 km on; the rest is horizon air.
float contrast_at(float km) {
	if (km <= 0.3) return 0.85;
	if (km < 0.8) return mix(0.85, 0.65, smoothstep(0.3, 0.8, km));
	if (km < 1.5) return mix(0.65, 0.45, smoothstep(0.8, 1.5, km));
	if (km < 3.0) return mix(0.45, 0.22, smoothstep(1.5, 3.0, km));
	if (km < 5.0) return mix(0.22, 0.10, smoothstep(3.0, 5.0, km));
	return 0.10;
}

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// A ragged evergreen fringe: clumps of crowns a few metres tall break the
	// smooth ridge line.
	float wood = smoothstep(0.24, 0.64, COLOR.r);
	float clump = n3(at * vec3(0.24, 0.10, 0.24) + 4.0) - 0.5;
	float sprig = n3(at * vec3(0.62, 0.28, 0.62) + 13.0) - 0.5;
	VERTEX.y += (clump * 4.2 + sprig * 1.6) * wood;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 nn = normalize(wn);
	vec3 w = pow(abs(nn), vec3(4.0));
	w /= (w.x + w.y + w.z);
	float px = max(length(fwidth(wp)), 0.05);
	float km = distance(CAMERA_POSITION_WORLD, wp) * 0.001;

	float near = 1.0 - smoothstep(0.10, 0.55, px);
	float big = n3(vec3(wp.x * 0.011, wp.z * 0.011, 17.0));

	// Rock: bedded strata on top and sides, pale grey-brown blocks and cracks.
	float bed = w.x * strata(wp.z, wp.y) + w.z * strata(wp.x, wp.y)
		+ w.y * (n3(vec3(wp.x * 0.055, wp.z * 0.055, 5.0)) * 0.58 + n3(vec3(wp.x * 0.16, wp.z * 0.16, 3.0)) * 0.42);
	float block = tri3(wp, 0.12, w) * 0.6 + tri3(wp, 0.37, w) * 0.4;
	vec3 rock = vec3(0.262, 0.226, 0.166) * mix(0.76, 1.10, COLOR.g);
	rock *= mix(1.0, mix(0.80, 1.08, bed) * mix(0.88, 1.10, block), 0.35 + 0.65 * near);
	rock *= 0.86 + 0.28 * big;
	// The bare rock band at the waterline: its height changes all round the
	// shore, so its width is never a level rule.
	float shore_low = n3(vec3(wp.x * 0.032, wp.z * 0.032, 11.0)) * 0.6 + n3(vec3(wp.x * 0.09, wp.z * 0.09, 27.0)) * 0.4;
	float shore_mid = tri3(wp, 0.14, w);
	float band_h = mix(2.5, 15.0, smoothstep(0.25, 0.78, shore_low));
	float band = 1.0 - smoothstep(band_h * 0.52, band_h, wp.y + 5.5 * (shore_mid - 0.5));
	rock *= mix(0.92, 1.14, band);
	float joint = smoothstep(0.62, 0.69, tri3(wp, 0.21, w) * 0.55 + tri3(wp, 0.55, w) * 0.45);
	rock *= mix(1.0, 0.80, joint * (0.25 + 0.75 * near));

	// Forest: irregular stands of crowns and dark gaps. Broad low-frequency
	// patches, warped so the clumps never line up in a grid, and no pale ribs
	// repeating along the ridge.
	vec3 warp = vec3(n3(wp * 0.023 + vec3(0.0, 0.0, 31.0)), 0.0, n3(wp * 0.023 + vec3(31.0, 0.0, 0.0))) - 0.5;
	float clump = tri3(wp + warp * 7.0, 0.085, w) * 0.62 + tri3(wp + warp * 4.0, 0.21, w) * 0.38;
	float stand = tri3(wp + warp * 5.0, 0.036, w) * 0.65 + tri3(wp + warp * 3.0, 0.085, w) * 0.35;
	float gran = n3(wp * vec3(0.9, 0.55, 0.9) + 5.0) * 0.55 + n3(wp * vec3(2.2, 1.4, 2.2) + 9.0) * 0.45;
	vec3 forest = mix(vec3(0.009, 0.016, 0.008), vec3(0.027, 0.044, 0.020), clump);
	forest = mix(forest, vec3(0.062, 0.082, 0.040), smoothstep(0.50, 0.82, clump) * 0.58);
	forest *= 0.78 + mix(0.16, 0.48, near) * gran;
	forest *= 0.82 + 0.36 * stand;
	forest *= 0.84 + 0.30 * big;
	float wood = smoothstep(0.20, 0.58, COLOR.r + 0.24 * (clump - 0.5) + 0.22 * (stand - 0.5));
	wood *= 1.0 - smoothstep(0.10, 0.80, band) * 0.96;
	wood *= mix(0.72, 1.0, smoothstep(0.32, 0.66, stand));
	vec3 col = mix(rock, forest, wood);
	// Dark wet rock at the irregular foot.
	float wetline = 1.0 - smoothstep(0.0, 1.5 + 1.2 * n3(vec3(wp.x * 0.3, wp.z * 0.3, 2.0)), wp.y + 0.7 * (shore_mid - 0.5));
	col *= mix(1.0, 0.62, wetline);

	// One air-perspective rule for all islands: contrast drops with distance,
	// and the rest is the sky's horizon colour, warmer toward the sun.
	float c = contrast_at(km);
	vec3 hz = far_air.rgb;
	// At night the fog's own colour falls almost to zero; the islands still sit
	// in the night sky's horizon, not in pure black.
	float air = dot(hz, vec3(1.0));
	float dayness = smoothstep(0.6, 1.8, dot(day_light, vec3(1.0)));
	if (air < 0.02) hz = mix(vec3(0.014, 0.020, 0.030), vec3(0.26, 0.32, 0.38), dayness);
	hz *= vec3(1.10, 1.01, 0.89);
	vec2 to_frag = normalize(wp.xz - CAMERA_POSITION_WORLD.xz + vec2(1e-4));
	vec2 to_sun = normalize(sun_way.xz + vec2(1e-4));
	float sunside = max(dot(to_frag, to_sun), 0.0);
	hz *= 1.0 + 0.20 * sunside;
	hz = mix(hz, hz * vec3(1.07, 1.04, 0.88), sunside * 0.65);
	ALBEDO = col * c;
	EMISSION = hz * (1.0 - c);
	ROUGHNESS = 1.0;
	SPECULAR = 0.03;
}
