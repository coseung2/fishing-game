shader_type spatial;
// Shallow water in the outer foot of the weir (mode 0) and the thin bright
// trickle sliding down the face through a gap (mode 1).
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
	if (mode < 0.5) {
		vec2 c = UV * 2.0 - 1.0;
		float ang = atan(c.y, c.x);
		float r = length(c) + 0.13 * sin(ang * 5.0 + 1.7) + 0.07 * sin(ang * 9.0 + 0.4);
		float a = 1.0 - smoothstep(0.66, 0.96, r);
		float damp = 0.75 + 0.25 * noise(wpos.xz * 5.0);
		ALBEDO = mix(vec3(0.065, 0.075, 0.068), vec3(0.14, 0.15, 0.13), noise(wpos.xz * 2.8 + 3.0)) * damp;
		ROUGHNESS = 0.085;
		SPECULAR = 0.60;
		METALLIC = 0.05;
		ALPHA = a * 0.70;
	} else {
		float flow = fract(UV.y * 4.2 - TIME * 0.85 + sin(UV.x * 6.283 + TIME * 1.4) * 0.10);
		float glint = smoothstep(0.34, 0.54, flow) * (1.0 - smoothstep(0.54, 0.82, flow));
		float edge = sin(clamp(UV.x, 0.0, 1.0) * 3.14159265);
		float ends = smoothstep(0.0, 0.10, UV.y) * (1.0 - smoothstep(0.82, 1.0, UV.y));
		ALBEDO = vec3(0.60, 0.70, 0.72);
		ROUGHNESS = 0.10;
		SPECULAR = 0.65;
		ALPHA = clamp(edge * ends * (0.10 + 0.38 * glint), 0.0, 1.0);
	}
}
