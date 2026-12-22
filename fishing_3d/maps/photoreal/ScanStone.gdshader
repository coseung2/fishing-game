shader_type spatial;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
// renderer: forward_plus
// Scanned boulders (tools/scenery/trees/rocks.py): the scan's own colour,
// relief and roughness, soaked and dark where the stone stands in the water,
// with a film of algae at the line and dust settled in the lee.
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float saturation = 1.0;
uniform float water_y = 0.0;
uniform float soak = 0.22;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// The mirror looks up from under the water (it lacks the eye's own layer,
	// ScanTrees.EYE_LAYER): what stands below the surface is not in it.
	if ((CAMERA_VISIBLE_LAYERS & 4u) == 0u && wp.y < water_y - 0.02) discard;
	vec3 c = texture(colour, UV).rgb;
	vec3 a = texture(arm, UV).rgb;
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, saturation) * tint;
	float ragged = water_y + soak * (0.65 + 0.6 * sin(wp.x * 5.1 + sin(wp.z * 7.3)) * 0.5 + a.r * 0.4);
	float wet = 1.0 - smoothstep(ragged - 0.05, ragged + 0.07, wp.y);
	float film = wet * smoothstep(water_y - 0.5, water_y + 0.05, wp.y);
	c = mix(c, c * vec3(0.5, 0.62, 0.32), film * 0.45);
	ALBEDO = c * mix(1.0, 0.5, wet);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = mix(1.15, 0.7, wet);
	ROUGHNESS = mix(a.g, 0.42, wet);
	SPECULAR = 0.35;
	AO = a.r;
	AO_LIGHT_AFFECT = 0.3;
	ALBEDO *= mix(1.0, 0.62, rain_wet);
	ROUGHNESS = mix(ROUGHNESS, 0.36, rain_wet);
}
