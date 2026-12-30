shader_type spatial;
// renderer: forward_plus
// Cast lead (Sinker.gd): dull grey, a little mottled, with a few scratches
// where it has been dragged over stones.
varying vec3 at;

void vertex() {
	at = VERTEX;
}

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = vec4(0.0, 1.0, 57.0, 58.0) + dot(i, vec3(1.0, 57.0, 113.0));
	vec4 low = fract(sin(h) * 43758.5453);
	vec4 high = fract(sin(h + 113.0) * 43758.5453);
	vec4 a = mix(low, high, f.z);
	vec2 b = mix(a.xz, a.yw, f.x);
	return mix(b.x, b.y, f.y);
}

// Thin streaks along one direction: noise drawn out long, cut near its top.
float scratches(vec3 p, vec3 along) {
	vec3 q = p - along * dot(p, along) * 0.93;
	return smoothstep(0.80, 0.88, grain(q * 2600.0)) * smoothstep(0.52, 0.70, grain(p * 210.0 + along * 7.0));
}

void fragment() {
	float mottle = grain(at * 320.0) * 0.6 + grain(at * 1400.0) * 0.4;
	float bright = max(scratches(at, normalize(vec3(0.8, 0.5, 0.2))), scratches(at, normalize(vec3(-0.3, 0.9, 0.4))));
	vec3 lead = vec3(0.17, 0.18, 0.20) * (0.82 + 0.36 * mottle);
	ALBEDO = mix(lead, vec3(0.42, 0.43, 0.45), bright);
	METALLIC = mix(0.55, 0.85, bright);
	ROUGHNESS = mix(0.66 + 0.12 * (mottle - 0.5), 0.38, bright);
}
