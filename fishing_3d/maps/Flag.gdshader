shader_type spatial;
render_mode cull_disabled;
// A cloth flag or banner on a pole at UV.x = 0. Waves travel out along the
// cloth, faster and bigger in the shared wind's gusts.
#include "res://maps/Wind.gdshaderinc"
uniform vec3 color_a : source_color = vec3(0.85, 0.12, 0.1);
uniform vec3 color_b : source_color = vec3(0.96, 0.94, 0.88);
uniform float stripes = 0.0;
uniform float hang = 0.0;
// How long it has flown: faded, frayed at the free edge, bellied by its own weight.
uniform float worn = 0.0;
varying vec2 cloth;
varying float fold;
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float g = mix(0.4, wind_gust(root, TIME), clamp(gust, 0.0, 1.0));
	float x = UV.x;
	float wave = sin(x * 7.0 - TIME * (3.0 + 4.0 * g) + root.x) * 0.6 + sin(x * 13.0 - TIME * (5.0 + 5.0 * g)) * 0.25;
	fold = wave;
	VERTEX.z += wave * x * (0.05 + 0.1 * g);
	// A banner (hang > 0) droops at the free end when the wind drops.
	VERTEX.y -= hang * x * x * (1.0 - g) * 0.3;
	cloth = UV;
	VERTEX.z += worn * x * 0.09 * sin(x * 9.0 + UV.y * 3.0 - TIME * (2.0 + 3.0 * g));
	VERTEX.y -= worn * x * (0.10 + 0.05 * sin(TIME * 1.7 + root.x));
	VERTEX.x *= 1.0 - worn * 0.14 * x;
}
void fragment() {
	float band = stripes > 0.0 ? step(0.5, fract(UV.y * stripes)) : 0.0;
	ALBEDO = mix(color_a, color_b, band) * (0.82 + 0.18 * fold);
	if (worn > 0.0) {
		float thread = fract(sin(dot(floor(cloth.yy * vec2(46.0, 46.0)), vec2(12.98, 78.23))) * 43758.5);
		if (cloth.x > 1.0 - worn * (0.03 + 0.15 * thread * thread)) discard;
		float stain = 0.5 + 0.5 * sin(cloth.x * 8.0 + 3.0 * sin(cloth.y * 5.0));
		ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.59, 0.11))) * vec3(1.06, 1.0, 0.90), worn * (0.30 + 0.25 * cloth.x));
		ALBEDO *= 0.62 + 0.14 * stain + 0.24 * fold * worn;
	}
	ROUGHNESS = 0.85;
	BACKLIGHT = vec3(0.25);
}
