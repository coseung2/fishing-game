shader_type spatial;
// renderer: forward_plus
// SprayShade.gdshader for broad-leaved trees whose shadow meshes are few and
// large: whole, each throws a diamond a metre wide on the white sand. Here
// they are pierced leaf by leaf, still without reading a texture.
render_mode cull_disabled, unshaded;
#include "res://maps/Wind.gdshaderinc"
uniform float model_height = 20.0;
uniform float lean = 0.075;
uniform float stiffness = 9.2;
varying vec3 spot;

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
}

void fragment() {
	// Blots the size of a leaf, longer than they are wide, a third of them light.
	vec3 q = spot * vec3(11.0, 8.0, 11.0) + vec3(0.0, spot.x * 3.0, spot.y * 4.0);
	vec3 c = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	float low = mix(mix(speck(c), speck(c + vec3(1, 0, 0)), f.x), mix(speck(c + vec3(0, 1, 0)), speck(c + vec3(1, 1, 0)), f.x), f.y);
	float up = mix(mix(speck(c + vec3(0, 0, 1)), speck(c + vec3(1, 0, 1)), f.x), mix(speck(c + vec3(0, 1, 1)), speck(c + vec3(1, 1, 1)), f.x), f.y);
	if (mix(low, up, f.z) > 0.56) discard;
	ALBEDO = vec3(0.0);
}
