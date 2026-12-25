shader_type spatial;
// renderer: forward_plus
// The clear hard glass of a lamp: one looks through it at the burner inside,
// but for its edges, where it takes the sky, and a bloom of salt low down.
// `lit`: how brightly it burns.
render_mode blend_premul_alpha, depth_draw_opaque, cull_back, specular_schlick_ggx;
uniform float lit = 0.0;
uniform vec3 light : source_color = vec3(0.87, 0.94, 1.0);
varying vec3 p;

float h1(vec2 q) { vec3 a = fract(q.xyx * 0.1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
float n2(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + 1.0), f.x), f.y);
}

void vertex() { p = VERTEX; }

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float salt = 0.10 * smoothstep(0.45, 0.8, n2(vec2((p.x + p.z) * 90.0, p.y * 70.0)));
	float cover = clamp(0.07 + 0.62 * edge + salt, 0.0, 1.0);
	ALBEDO = mix(vec3(0.16, 0.19, 0.19), vec3(0.55), salt * 4.0) * cover;
	EMISSION = light * lit;
	ALPHA = clamp(cover + lit * 0.6, 0.0, 1.0);
	ROUGHNESS = 0.06 + salt * 2.0;
	SPECULAR = 0.7;
}
