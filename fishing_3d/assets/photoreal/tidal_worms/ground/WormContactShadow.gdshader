shader_type spatial;
// Soft dark contact patch under a clod; vertex colour alpha is the falloff.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float strength = 0.55;
varying float edge_a;

void vertex() {
	edge_a = COLOR.a;
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = pow(clamp(edge_a, 0.0, 1.0), 1.6) * strength;
}
