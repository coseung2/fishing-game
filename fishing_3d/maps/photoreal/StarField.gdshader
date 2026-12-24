shader_type spatial;
// renderer: forward_plus
// The stars of a clear night (WeatherLook.gd), one card over the whole view and
// behind everything. Not part of the sky, because the water's mirror takes the
// sky's picture: stars are too faint to come back off ripples, and there they
// were a scatter of white grains. The mirror does not see this card's layer.
render_mode unshaded, blend_add, fog_disabled, depth_draw_never, shadows_disabled, cull_disabled;
uniform float stars = 0.0;
varying vec3 way;

float h1(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }

void vertex() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 1.0, 1.0);
	way = mat3(INV_VIEW_MATRIX) * (v.xyz / v.w);
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}

void fragment() {
	vec3 dir = normalize(way);
	vec3 q = dir * 210.0;
	vec3 cell = floor(q);
	float d = length(fract(q) - 0.5);
	ALBEDO = vec3(0.9, 0.95, 1.0) * step(0.9965, h1(cell)) * smoothstep(0.42, 0.05, d) * (0.25 + 0.75 * h1(cell + 7.0)) * stars * smoothstep(0.0, 0.25, dir.y);
}
