shader_type spatial;
render_mode cull_disabled;
// Reeds and grass that lean with the shared wind. The blade is a cone of
// height 1 centred on its origin, so (VERTEX.y + 0.5) runs root to tip.
#include "res://maps/Wind.gdshaderinc"
uniform vec3 color : source_color = vec3(0.56, 0.51, 0.28);
uniform vec3 tip_color : source_color = vec3(0.78, 0.72, 0.45);
uniform float stiffness = 1.0;
varying float along;
void vertex() {
	along = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 root = (MODEL_MATRIX * vec4(0.0, -0.5, 0.0, 1.0)).xyz;
	float tall = max(0.1, wp.y - root.y);
	vec2 push = wind_sway(root, length(MODEL_MATRIX[1].xyz), TIME, stiffness) * along * along * tall * 0.22;
	// Bending also lowers the tip a little, so a blade keeps its length.
	vec3 moved = wp + vec3(push.x, -dot(push, push) * 0.6, push.y);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(moved, 1.0)).xyz;
}
void fragment() {
	ALBEDO = mix(color, tip_color, along * along);
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.18, 0.2, 0.08);
}
