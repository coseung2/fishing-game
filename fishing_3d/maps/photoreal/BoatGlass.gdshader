shader_type spatial;
// renderer: forward_plus
// Wheelhouse panes: tinted sheet glass one sees through square on and that
// turns to a mirror of the sky at a slant, with salt dried on it.
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, specular_schlick_ggx;
uniform vec3 tint : source_color = vec3(0.05, 0.09, 0.09);
uniform float dark = 0.52;
varying vec3 p;
float h1(vec2 q) { vec3 a = fract(q.xyx * 0.1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
float n2(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + 1.0), f.x), f.y);
}
void vertex() { p = VERTEX; }
void fragment() {
	vec2 at = vec2(p.x + p.z, p.y);
	float drops = smoothstep(0.62, 0.80, n2(at * 46.0) * 0.6 + n2(at * 17.0) * 0.4);
	float runs = smoothstep(0.55, 0.85, n2(vec2(at.x * 38.0, at.y * 2.2)));
	vec2 rim = smoothstep(vec2(0.0), vec2(0.16), UV) * smoothstep(vec2(0.0), vec2(0.16), 1.0 - UV);
	float salt = clamp(0.035 * drops + 0.04 * runs + 0.22 * (1.0 - rim.x * rim.y) * (0.4 + n2(at * 21.0)), 0.0, 0.5);
	float cover = clamp(dark + salt, 0.0, 1.0);
	ALBEDO = mix(tint * dark, vec3(0.62, 0.64, 0.64), salt) ;
	ALPHA = cover;
	ROUGHNESS = mix(0.03, 0.45, salt);
	SPECULAR = 0.6;
	METALLIC = 0.0;
}
