shader_type spatial;
// The tank's substrate from a photographed sand scan, with the lamp's
// caustics crawling over the top. Vertex colour red: 1 on the bed's surface,
// 0 on the cut face seen through the glass.
render_mode cull_back;

#include "res://maps/photoreal/AquariumCaustics.gdshaderinc"

uniform sampler2D albedo_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float scale = 0.62;
uniform vec3 tint : source_color = vec3(1.0, 0.91, 0.74);
uniform float phase = 0.0;

varying vec3 model_pos;
varying float surface_top;

void vertex() {
	model_pos = VERTEX;
	surface_top = COLOR.r;
}

void fragment() {
	vec3 albedo = texture(albedo_map, UV * scale).rgb * tint;
	vec3 arm = texture(arm_map, UV * scale).rgb;
	// Darker where the glass meets the bed.
	float corner = smoothstep(0.0, 0.22, 2.25 - abs(model_pos.x))
		* smoothstep(0.0, 0.30, model_pos.z + 1.10);
	albedo *= mix(0.55, 1.0, corner);
	float light = caustic(model_pos.xz * 1.45, TIME * 0.9 + phase);
	if (surface_top < 0.5) {
		albedo *= 0.62;
	}
	ALBEDO = albedo;
	NORMAL_MAP = texture(normal_map, UV * scale).rgb;
	NORMAL_MAP_DEPTH = 1.3;
	ROUGHNESS = clamp(arm.g, 0.55, 1.0);
	AO = arm.r;
	EMISSION = albedo * light * surface_top * 0.13 * corner;
}
