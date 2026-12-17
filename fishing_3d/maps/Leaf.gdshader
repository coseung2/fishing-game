shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Falling leaves or petals. Every instance of the MultiMesh is one leaf whose
// whole life runs in this shader: it drops from fall_height, swings like a
// pendulum, tumbles (the card narrows as it turns edge-on), drifts downwind
// and starts again, each on its own hashed timing.
#include "res://maps/Wind.gdshaderinc"
uniform vec3 color_a : source_color = vec3(0.78, 0.36, 0.12);
uniform vec3 color_b : source_color = vec3(0.86, 0.66, 0.18);
uniform float fall_height = 9.0;
uniform float fall_speed = 0.55;
uniform float size = 0.07;
uniform float swing = 0.6;
varying float shade;
float hh(float x) { return fract(sin(x * 91.7) * 43758.5453); }
void vertex() {
	float id = float(INSTANCE_ID);
	float r1 = hh(id + 0.13), r2 = hh(id * 1.7 + 3.1), r3 = hh(id * 2.9 + 7.7);
	vec3 base = MODEL_MATRIX[3].xyz;
	float t = TIME * fall_speed * (0.7 + 0.6 * r1) + r2 * fall_height;
	float dropped = mod(t, fall_height);
	float y = fall_height - dropped;
	vec2 drift = normalize(wind_dir) * (0.15 + gust * wind_gust(base, TIME)) * dropped * 0.5;
	float pend = sin(TIME * (1.1 + r3) + id) * swing;
	vec3 centre = base + vec3(pend + drift.x, y, cos(TIME * (0.8 + r1) + id * 2.0) * swing * 0.6 + drift.y);
	float spin = TIME * (1.8 + 3.0 * r2) + id;
	float life = smoothstep(0.0, 0.4, y) * smoothstep(fall_height, fall_height - 0.6, y);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 world = centre + (right * VERTEX.x * (0.25 + 0.75 * abs(cos(spin))) + up * VERTEX.y) * size * life;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * INV_VIEW_MATRIX[2].xyz);
	shade = r1;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// A pointed leaf: an ellipse pinched at both ends.
	if (p.x * p.x / max(0.05, 1.0 - p.y * p.y) > 0.36) discard;
	ALBEDO = mix(color_a, color_b, shade) * (0.85 + 0.15 * (1.0 - abs(p.x)));
	ROUGHNESS = 0.8;
	BACKLIGHT = vec3(0.3, 0.2, 0.05);
}
