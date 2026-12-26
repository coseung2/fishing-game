shader_type spatial;
// The weir's foot: sand-mixed mud banked against the stones (mode 0), and the
// dark wet run a gap in the wall leaves down its outer face (mode 1).
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform float mode = 0.0;

varying vec3 wpos;

float hash(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + 1.0), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = wpos.xz;
	float n = noise(q * 7.0) * 0.55 + noise(q * 19.0) * 0.30 + noise(q * 53.0) * 0.15;
	float edge = sin(clamp(UV.x, 0.0, 1.0) * 3.14159265);
	if (mode < 0.5) {
		float grit = smoothstep(0.46, 0.72, n + 0.12 * noise(q * 3.3 + 4.0));
		vec3 mud = mix(vec3(0.13, 0.115, 0.09), vec3(0.25, 0.21, 0.15), noise(q * 2.7 + 1.7));
		vec3 sand = mix(vec3(0.30, 0.26, 0.19), vec3(0.44, 0.38, 0.29), smoothstep(0.3, 0.8, noise(q * 31.0)));
		float wet = 1.0 - smoothstep(0.03, 0.34, wpos.y);
		float patch = smoothstep(0.28, 0.68, noise(q * 1.9 + 6.0) * 0.7 + noise(q * 0.7 + 2.0) * 0.3);
		ALBEDO = mix(mud, sand, grit * 0.65) * (1.0 - 0.30 * wet);
		ROUGHNESS = mix(0.94, 0.46, wet);
		SPECULAR = mix(0.08, 0.30, wet);
		ALPHA = clamp(edge * (0.30 + 0.36 * n) * (0.45 + 0.55 * patch), 0.0, 1.0);
	} else {
		float streak = noise(vec2(UV.x * 9.0 + 3.0, UV.y * 20.0)) * 0.55 + noise(vec2(UV.x * 3.0 + 11.0, UV.y * 8.0)) * 0.45;
		ALBEDO = mix(vec3(0.085, 0.080, 0.065), vec3(0.16, 0.15, 0.12), streak);
		ROUGHNESS = mix(0.16, 0.42, UV.y);
		SPECULAR = 0.58;
		float along = smoothstep(0.0, 0.10, UV.y) * (1.0 - smoothstep(0.78, 1.0, UV.y));
		ALPHA = clamp(edge * along * (0.55 + 0.35 * streak), 0.0, 1.0) * 0.9;
	}
}
