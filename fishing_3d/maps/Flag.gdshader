shader_type spatial;
render_mode cull_disabled;
// A cloth flag or banner on a pole at UV.x = 0. Waves travel out along the
// cloth, faster and bigger in the shared wind's gusts.
#include "res://maps/Wind.gdshaderinc"
uniform vec3 color_a : source_color = vec3(0.85, 0.12, 0.1);
uniform vec3 color_b : source_color = vec3(0.96, 0.94, 0.88);
uniform float stripes = 0.0;
uniform float hang = 0.0;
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
}
void fragment() {
	float band = stripes > 0.0 ? step(0.5, fract(UV.y * stripes)) : 0.0;
	ALBEDO = mix(color_a, color_b, band) * (0.82 + 0.18 * fold);
	ROUGHNESS = 0.85;
	BACKLIGHT = vec3(0.25);
}
