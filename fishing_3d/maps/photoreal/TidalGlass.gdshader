shader_type spatial;
// renderer: forward_plus
// A wheelhouse light: dark clear glass that gives back more of the sky the
// flatter it is looked at, filmed with dried salt toward its edges.
render_mode cull_back, depth_draw_never;
varying vec3 at;

float hash(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + 1.0), f.x), f.y);
}

void vertex() { at = VERTEX; }

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float back = 0.06 + 0.94 * pow(1.0 - face, 4.0);
	float salt = smoothstep(0.35, 0.85, noise(at.xy * 9.0 + at.z * 7.0) * 0.6 + noise(at.zy * 41.0 + at.x * 30.0) * 0.4);
	ALBEDO = mix(vec3(0.012, 0.018, 0.018), vec3(0.42, 0.41, 0.38), salt * 0.5);
	ROUGHNESS = mix(0.05, 0.45, salt);
	SPECULAR = 0.75;
	ALPHA = clamp(0.34 + back * 0.5 + salt * 0.22, 0.0, 0.94);
}
