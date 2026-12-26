shader_type spatial;
// renderer: forward_plus
// SprayShade.gdshader for broad-leaved trees whose shadow meshes are few and
// large: whole, each throws a diamond a metre wide on the white sand. Here
// they are pierced leaf by leaf, and once for all where the sun gets through.
render_mode cull_disabled, unshaded;
#include "res://maps/Wind.gdshaderinc"
uniform float model_height = 20.0;
uniform float lean = 0.075;
uniform float stiffness = 9.2;
// The gaps run down every crown in one line from the sun, so that some of it
// reaches the floor of a closed wood.
uniform sampler2D gaps : filter_linear, repeat_enable, hint_default_black;
varying vec3 spot;
varying vec2 across; // metres across the light, the same for every crown on a ray

float speck(vec3 c) {
	return fract(sin(dot(c, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	spot = VERTEX * length(MODEL_MATRIX[1].xyz) + root * 3.7;
	if (lean > 0.0) {
		float tall = model_height * length(MODEL_MATRIX[1].xyz);
		float u = clamp(VERTEX.y / model_height, 0.0, 1.0);
		vec2 sway = wind_sway(root, tall, TIME, stiffness) * min(tall * lean, 1.45) * u * u;
		VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(sway.x, -dot(sway, sway) * 0.12, sway.y);
	}
	// Only ever cast, never seen (SHADOWS_ONLY): the view here is the light's and
	// turns only with the sun. Drawn for the eye it would follow the eye about.
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	across = vec2(dot(at, INV_VIEW_MATRIX[0].xyz), dot(at, INV_VIEW_MATRIX[1].xyz));
	across += vec2(sin(TIME * 0.7 + root.x), sin(TIME * 0.9 + root.z)) * 0.05;
}

void fragment() {
	// A gap of a few paces, its flecks and leafy edges: canopy_gaps.py.
	if (textureLod(gaps, across / 40.0, 0.0).r > 0.5) discard;
	// Blots the size of a leaf, longer than they are wide, a third of them light.
	vec3 q = spot * vec3(11.0, 8.0, 11.0) + vec3(0.0, spot.x * 3.0, spot.y * 4.0);
	vec3 c = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	float low = mix(mix(speck(c), speck(c + vec3(1, 0, 0)), f.x), mix(speck(c + vec3(0, 1, 0)), speck(c + vec3(1, 1, 0)), f.x), f.y);
	float up = mix(mix(speck(c + vec3(0, 0, 1)), speck(c + vec3(1, 0, 1)), f.x), mix(speck(c + vec3(0, 1, 1)), speck(c + vec3(1, 1, 1)), f.x), f.y);
	if (mix(low, up, f.z) > 0.56) discard;
	ALBEDO = vec3(0.0);
}
