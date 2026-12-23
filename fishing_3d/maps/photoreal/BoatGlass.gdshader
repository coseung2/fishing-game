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
	// Spray dries in fine spots, thick here and thin there; a sleeve has been
	// over the middle of it.
	vec2 cell = floor(at * 120.0);
	vec2 in_cell = fract(at * 120.0) - 0.3 - 0.4 * vec2(h1(cell), h1(cell + 7.0));
	float size = 0.05 + 0.24 * pow(h1(cell + 3.0), 3.0);
	float spots = (1.0 - smoothstep(size * 0.7, size, length(in_cell))) * step(0.45, h1(cell + 11.0)) * smoothstep(0.35, 0.75, n2(at * 5.0) * 0.6 + n2(at * 13.0) * 0.4);
	float haze_ = n2(at * 3.1 + 4.0) * 0.6 + n2(at * vec2(17.0, 21.0)) * 0.4;
	vec2 rim = smoothstep(vec2(0.0), vec2(0.16), UV) * smoothstep(vec2(0.0), vec2(0.16), 1.0 - UV);
	float salt = clamp(0.16 * spots + 0.05 * haze_ + 0.20 * (1.0 - rim.x * rim.y) * (0.4 + n2(at * 21.0)), 0.0, 0.5);
	float cover = clamp(dark + salt, 0.0, 1.0);
	ALBEDO = mix(tint * dark, vec3(0.62, 0.64, 0.64), salt) ;
	ALPHA = cover;
	ROUGHNESS = mix(0.03, 0.45, salt);
	SPECULAR = 0.6;
	METALLIC = 0.0;
}
