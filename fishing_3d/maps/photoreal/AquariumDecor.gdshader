shader_type spatial;
// The player's placeable plants, stones and driftwood: their own painted
// shades, grained with a photographed rock or bark, under the tank's caustics.
render_mode cull_disabled;

#include "res://maps/photoreal/AquariumCaustics.gdshaderinc"

uniform sampler2D grain_map : source_color, hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
// How often the scan repeats per metre; 0 for leaves, which use drawn veins.
uniform float grain_scale = 0.0;
uniform float grain_level = 3.0;

varying vec3 pigment;
varying vec3 local_pos;
varying vec3 local_normal;
varying vec3 tank_pos;

void vertex() {
	pigment = COLOR.rgb;
	local_pos = VERTEX;
	local_normal = NORMAL;
	tank_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 color = pow(pigment, vec3(2.2));
	if (grain_scale > 0.0) {
		vec3 w = pow(abs(normalize(local_normal)), vec3(4.0));
		w /= w.x + w.y + w.z;
		vec3 grain = texture(grain_map, local_pos.zy * grain_scale).rgb * w.x
			+ texture(grain_map, local_pos.xz * grain_scale).rgb * w.y
			+ texture(grain_map, local_pos.xy * grain_scale).rgb * w.z;
		color *= grain * grain_level;
		ROUGHNESS = 0.82;
		SPECULAR = 0.3;
	} else {
		float vein = 1.0 - smoothstep(0.05, 0.25,
			abs(sin(local_pos.y * 150.0 + sin(local_pos.x * 90.0 + local_pos.z * 70.0) * 1.5)));
		color *= 1.0 - vein * 0.18;
		ROUGHNESS = 0.55;
		SPECULAR = 0.35;
		BACKLIGHT = color * 0.5;
	}
	float light = caustic(tank_pos.xz + vec2(tank_pos.y * 0.45, 0.0), TIME * 0.9);
	float up = clamp(dot(normalize(local_normal), vec3(0.0, 1.0, 0.0)) * 0.7 + 0.5, 0.0, 1.0);
	ALBEDO = color;
	EMISSION = color * (0.05 + light * 0.45 * up);
}
