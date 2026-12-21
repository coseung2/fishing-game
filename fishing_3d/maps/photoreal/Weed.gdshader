shader_type spatial;
// renderer: forward_plus
// Weeds and moss modelled leaf by leaf (tools/scenery/weeds): the plant's own
// pigment is its vertex colour, alpha how much light a leaf lets through.
// They root in the ground's real relief (GroundPatch.gd).
render_mode cull_disabled;
#include "res://maps/Wind.gdshaderinc"
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
// 1: every point lies on the ground under it (moss); 0: the plant stands.
uniform float creeping = 0.0;
uniform float stiffness = 1.6;
varying vec3 own;
varying flat float age;
varying vec3 wp;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (creeping > 0.0) {
		at.y = ground_base(at.xz) + ground_lift(at.xz, 3.5) + VERTEX.y * size - 0.006;
	} else {
		at.y += ground_lift(root.xz, 4.0);
		float up = max(VERTEX.y, 0.0) * size;
		vec2 push = wind_push(root, TIME, stiffness) * up * up * 0.5;
		float g = wind_gust(root, TIME);
		at.xz += push + vec2(sin(TIME * 4.1 + dot(at, vec3(11.0, 7.0, 9.0)))) * up * 0.012 * gust * (0.3 + g);
	}
	wp = at;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	own = COLOR.rgb;
	age = rand(floor(root.xz * 11.0));
}

void fragment() {
	vec3 c = own;
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	// Late in the year: duller, and every few plants yellowing.
	c = mix(vec3(grey), c, 0.82);
	c = mix(c, grey * vec3(1.75, 1.25, 0.42), smoothstep(0.62, 1.0, age) * 0.6 * (1.0 - creeping));
	float fine = rand(floor(wp.xz * 900.0) + floor(wp.y * 700.0));
	ALBEDO = c * (0.62 + 0.22 * fine) * mix(0.9, 0.7, creeping);
	BACKLIGHT = c * COLOR.a * 0.55;
	ROUGHNESS = mix(0.62, 0.95, creeping);
	SPECULAR = 0.25;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
