shader_type spatial;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
// renderer: forward_plus
// Scanned boulders (tools/scenery/trees/rocks.py): the scan's own colour,
// relief and roughness, soaked and dark where the stone stands in the water,
// with a film of algae at the line and dust settled in the lee.
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float saturation = 1.0;
uniform float water_y = 0.0;
uniform float soak = 0.22;
varying vec3 wp;
// A scan stood up many times its size is part of a crag (BankFace.crag).
varying flat float crag;
varying flat float size;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	size = length(MODEL_MATRIX[0].xyz);
	crag = smoothstep(1.45, 1.9, size);
}
float h3(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + 1.0), f.x), f.y), f.z);
}
// How near a point is to the joints of one set: planes across the whole crag,
// unevenly spaced, wandering, and closed for part of their length.
float joint(vec3 p, vec3 across, float apart, float wide, float own) {
	float x = dot(p, across) / apart + 0.35 * n3(p * 0.45 + own) + 0.06 * n3(p * 3.1 + own);
	float near = abs(fract(x) - 0.5) * apart;
	// Now a hairline, now a hand wide, ragged along both lips.
	float gape = wide * (0.35 + 2.4 * pow(n3(p * 1.3 + own * 3.0), 3.0)) * (0.7 + 0.6 * n3(p * 9.0));
	return (1.0 - smoothstep(gape * 0.2, gape + 0.03, near)) * smoothstep(0.40, 0.62, n3(p * 0.5 + floor(x) * 7.0 + own));
}
void fragment() {
	// The mirror looks up from under the water (it lacks the eye's own layer,
	// ScanTrees.EYE_LAYER): what stands below the surface is not in it.
	if ((CAMERA_VISIBLE_LAYERS & 4u) == 0u && wp.y < water_y - 0.02) discard;
	vec3 c = texture(colour, UV).rgb;
	vec3 a = texture(arm, UV).rgb;
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, saturation) * tint;
	vec3 bump = texture(relief, UV).rgb;
	float open = 1.0;
	if (crag > 0.0) {
		// Its grain again at its true size, over the enlarged one.
		vec2 fine_uv = UV * size * 1.7;
		vec3 grain = texture(colour, fine_uv).rgb;
		c *= mix(1.0, clamp(dot(grain, vec3(0.3, 0.59, 0.11)) * 3.4, 0.55, 1.5), 0.55 * crag);
		bump = mix(bump, normalize((bump * 2.0 - 1.0) * vec3(0.55, 0.55, 1.0) + (texture(relief, fine_uv).rgb * 2.0 - 1.0) * vec3(0.8, 0.8, 0.0)) * 0.5 + 0.5, crag);
		// One rock: the same joints run through all its pieces.
		float split = max(joint(wp, normalize(vec3(0.25, 0.93, 0.28)), 1.9, 0.034, 3.0), joint(wp, normalize(vec3(0.62, 0.12, 0.78)), 3.1, 0.028, 11.0));
		split = max(split, 0.6 * joint(wp, normalize(vec3(-0.7, 0.45, 0.55)), 4.6, 0.022, 23.0));
		open = 1.0 - 0.62 * split * crag;
		// Black water marks down its face, pale and rusted ground between, and
		// moss where it holds water.
		float run = n3(vec3(wp.x * 1.5, wp.y * 0.13, wp.z * 1.5));
		c *= mix(1.0, 0.42, crag * smoothstep(0.54, 0.74, run));
		c *= mix(vec3(1.0), mix(vec3(0.80, 0.86, 0.90), vec3(1.16, 1.0, 0.80), n3(wp * 0.55 + 40.0)), crag);
		vec3 up = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float moss = crag * smoothstep(0.35, 0.8, up.y + 0.9 * (n3(wp * 2.3) - 0.5) + 0.5 * split);
		c = mix(c, vec3(0.085, 0.10, 0.035) * (0.6 + 0.8 * n3(wp * 21.0)), moss * 0.8);
	}
	float ragged = water_y + soak * (0.65 + 0.6 * sin(wp.x * 5.1 + sin(wp.z * 7.3)) * 0.5 + a.r * 0.4);
	float wet = 1.0 - smoothstep(ragged - 0.05, ragged + 0.07, wp.y);
	float film = wet * smoothstep(water_y - 0.5, water_y + 0.05, wp.y);
	c = mix(c, c * vec3(0.5, 0.62, 0.32), film * 0.45);
	ALBEDO = c * mix(1.0, 0.5, wet) * open;
	NORMAL_MAP = bump;
	NORMAL_MAP_DEPTH = mix(1.15, 0.7, wet);
	ROUGHNESS = mix(a.g, 0.42, wet);
	SPECULAR = 0.35;
	AO = a.r * open;
	AO_LIGHT_AFFECT = 0.3;
	ALBEDO *= mix(1.0, 0.62, rain_wet);
	ROUGHNESS = mix(ROUGHNESS, 0.36, rain_wet);
}
