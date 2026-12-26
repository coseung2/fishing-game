shader_type spatial;
// Wet worm-colony stain: darkens the mud already on screen (multiply) instead
// of covering it with a flat colour, so the grain and cracks stay visible.
// Vertex colour alpha carries the distance-to-edge feather (0 outer, 1 inner);
// world-space noise makes both the darkening strength and the 3-8 cm edge bleed
// uneven.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float dark_min = 0.45;
uniform float dark_max = 0.60;
uniform vec3 dark_tint = vec3(1.0, 0.97, 0.92);
uniform float mottle = 0.85;
uniform float edge_break = 0.62;
uniform float alpha_base = 0.98;
varying vec3 world_pos;
varying float edge_a;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	edge_a = COLOR.a;
}

void fragment() {
	vec2 p = world_pos.xz;
	float n1 = vnoise(p * 4.5 + vec2(13.0, 7.0));
	float n2 = vnoise(p * 15.0 + vec2(3.0, 19.0));
	float n3 = vnoise(p * 47.0 + vec2(41.0, 5.0));
	float n4 = vnoise(p * 150.0 + vec2(7.0, 31.0));
	// Darker and lighter wet patches inside the stain, kept within 0.45-0.60x.
	float t = 0.55 * n1 + 0.30 * n2 + 0.15 * n3;
	t = mix(0.5, t, mottle);
	t = clamp((t - 0.22) / 0.56, 0.0, 1.0);
	t = mix(t, smoothstep(0.0, 1.0, t), 0.65);
	t = clamp(t + (n4 - 0.5) * 0.20, 0.0, 1.0);
	float dark = clamp(mix(dark_min, dark_max, t), dark_min, dark_max);
	vec3 factor = dark_tint * dark;
	float ragged = clamp(edge_a * 1.30 + (n2 - 0.5) * edge_break + (n1 - 0.5) * edge_break * 0.55, 0.0, 1.0);
	float weight = smoothstep(0.03, 0.93, ragged) * alpha_base;
	vec3 under = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	ALBEDO = under * factor;
	ALPHA = weight;
}
