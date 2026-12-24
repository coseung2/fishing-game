shader_type spatial;
// renderer: forward_plus
// The fine spray over a splash (Splash.gd): each particle is a loose handful
// of droplets with a little haze between, never a soft white ball. Many lie
// over one another, so each covers very little by itself.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float haze = 0.045;
varying flat vec2 own;
varying float fade;
float h(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + 1.0), f.x), f.y); }
void vertex() {
	own = vec2(float(INSTANCE_ID % 61), float((INSTANCE_ID * 7) % 53));
	fade = COLOR.a;
	float turn = own.x * 1.7;
	float size = length(MODEL_MATRIX[0].xyz);
	vec2 at = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
	vec4 middle = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	middle.xy += at;
	VERTEX = (inverse(MODELVIEW_MATRIX) * middle).xyz;
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// A ragged outline, thinner on one side than the other.
	float body = smoothstep(1.0, 0.1, r + 0.55 * (n(p * 2.3 + own) - 0.5) + 0.25 * (n(p * 6.0 - own) - 0.5));
	// Droplets: one to a cell, most cells empty, each its own size.
	vec2 q = p * 15.0 + own * 3.0;
	vec2 cell = floor(q);
	float pick = h(cell + own);
	vec2 off = fract(q) - 0.5 - 0.6 * (vec2(h(cell + 7.1), h(cell + 3.7)) - 0.5);
	float dot_r = mix(0.05, 0.20, h(cell + 11.3) * h(cell + 19.9));
	float edge = max(fwidth(q.x), 0.02);
	// Under a pixel they keep their share of light and not their outline.
	float bead = (1.0 - smoothstep(dot_r, dot_r + edge, length(off))) * step(0.55, pick) * min(1.0, dot_r * 2.0 / edge);
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float room = smoothstep(0.0, 0.12, VERTEX.z - behind.z / behind.w);
	ALBEDO = vec3(0.86, 0.90, 0.92);
	ROUGHNESS = 1.0;
	ALPHA = clamp(body * (haze * n(p * 4.0 + own * 2.0) * 1.05 + bead * 0.12), 0.0, 1.0) * fade * room;
}
