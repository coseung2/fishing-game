shader_type spatial;
// renderer: forward_plus
// Photoscanned trees (tools/scenery/trees): the scan's own bark on the near
// mesh, moving with the sprays of TreeScan.gdshader.

#include "res://maps/Wind.gdshaderinc"
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float piece_height = 10.0;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float along = clamp(VERTEX.y / piece_height, 0.0, 1.0);
	float tall = piece_height * length(MODEL_MATRIX[1].xyz);
	vec2 push = wind_push(root, TIME, 5.0) * along * along * tall * 0.10;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float g = wind_gust(root, TIME);
	float phase = dot(at, vec3(0.9, 1.3, 0.7)) + COLOR.b * 6.283;
	float bough = sin(TIME * (1.3 + g) + phase) * COLOR.g * 0.055 * gust * (0.4 + g);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(push.x, bough - dot(push, push) * 0.4, push.y);
}

void fragment() {
	ALBEDO = texture(colour, UV).rgb * mix(0.45, 1.0, COLOR.r);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.2;
}
