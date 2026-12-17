shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Fireflies (blink > 0) or dust motes in sunlight (blink = 0). Each instance
// wanders on its own sum of slow sines around where it was placed.
uniform vec3 color : source_color = vec3(1.0, 0.86, 0.36);
uniform float size = 0.05;
uniform float wander = 1.2;
uniform float rise = 0.5;
uniform float blink = 1.0;
uniform float strength = 1.0;
varying float light;
float hh(float x) { return fract(sin(x * 91.7) * 43758.5453); }
void vertex() {
	float id = float(INSTANCE_ID);
	float r1 = hh(id + 0.13), r2 = hh(id * 1.7 + 3.1), r3 = hh(id * 2.9 + 7.7);
	vec3 base = MODEL_MATRIX[3].xyz;
	float t = TIME;
	vec3 centre = base + vec3(
		sin(t * 0.31 * (1.0 + r1) + id) * wander + sin(t * 0.83 + r2 * 6.0) * wander * 0.3,
		sin(t * 0.47 + r3 * 6.0) * rise,
		cos(t * 0.27 * (1.0 + r2) + id * 1.7) * wander + cos(t * 0.71 + r1 * 6.0) * wander * 0.3);
	float pulse = pow(max(0.0, sin(t * (0.6 + 0.8 * r1) + r2 * 40.0)), 6.0);
	light = mix(0.55 + 0.45 * sin(t * 0.7 + r3 * 6.0), pulse, blink);
	vec3 world = centre + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}
void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.0, 1.0, d);
	ALBEDO = color * light * core * core * strength;
}
