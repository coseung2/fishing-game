shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Baked warm pool on flat ground under a lamp already modelled above it.
// Used only after dark on geometry that draws no shadow or light cost.
uniform vec4 pool_color : source_color = vec4(1.0, .74, .44, 1.0);
uniform float strength = 0.40;
varying vec3 pool_world;
float pool_h(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
void vertex() {
	pool_world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}
void fragment() {
	vec2 d = UV * 2. - 1.;
	float r = length(d);
	float radial = pow(clamp(1. - r, 0., 1.), 1.55);
	// World position snapped to 1/512 m before the cell floor: stable cells,
	// no per-pixel salt from tiny interpolation drift.
	vec2 wq = floor(pool_world.xz * 512.0 + .5) / 512.0;
	float broad = pool_h(floor(wq * 2.3) + 1.7);
	float grit = pool_h(floor(wq * 17.0) + 5.1);
	float v = radial * (.82 + .18 * broad) * (.92 + .08 * grit);
	ALBEDO = pool_color.rgb * strength * v * 1.45;
	ALPHA = clamp(v * 1.15, 0., 1.);
}
