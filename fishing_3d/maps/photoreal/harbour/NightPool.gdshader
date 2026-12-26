shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Baked warm pool on flat ground under a lamp already modelled above it.
// Used only after dark on geometry that draws no shadow or light cost.
uniform vec4 pool_color : source_color = vec4(1.0, .74, .44, 1.0);
uniform float strength = 0.40;
uniform float wall_mode = 0.0;
varying vec3 pool_world;
varying vec2 pool_wall;
float pool_h(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float pool_vn(vec2 p) {
	vec2 c = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(pool_h(c), pool_h(c + vec2(1, 0)), f.x),
		mix(pool_h(c + vec2(0, 1)), pool_h(c + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	pool_world = w;
	vec3 nw = normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz);
	vec3 tangent = normalize(cross(vec3(0., 1., 0.), nw) + vec3(1e-4, 0., 0.));
	pool_wall = vec2(dot(w, tangent), w.y);
}
void fragment() {
	vec2 d = UV * 2. - 1.;
	float r = length(d);
	float radial = pow(clamp(1. - r, 0., 1.), 1.55);
	// Continuous value noise: only the hash inputs are integer cell corners.
	// Walls use the face's horizontal tangent + height, never world XZ, so a
	// vertical wash has no cell-wide stripes or square ground tiles.
	vec2 p = wall_mode > .5 ? pool_wall : pool_world.xz;
	float broad = pool_vn(p * 2.3 + 1.7);
	float grit = pool_vn(p * 17.0 + 5.1);
	float v = radial * mix(.82, 1.0, broad) * mix(.92, 1.0, grit);
	ALBEDO = pool_color.rgb * strength * v * 1.45;
	ALPHA = clamp(v * 1.15, 0., 1.);
}
