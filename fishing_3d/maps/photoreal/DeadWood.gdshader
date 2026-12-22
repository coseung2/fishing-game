shader_type spatial;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
// renderer: forward_plus
// Wood that has lain in the water for years (SunkenTree.gd): silver grey and
// checked where it dries, black and slimed where it is wet.
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float water_y = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// Only what stands over the water is in the mirror (ScanStone.gdshader).
	if ((CAMERA_VISIBLE_LAYERS & 4u) == 0u && wp.y < water_y - 0.02) discard;
	vec3 bark = texture(colour, UV).rgb;
	float light = dot(bark, vec3(0.3, 0.59, 0.11));
	vec3 grey = mix(bark, light * vec3(1.12, 1.06, 0.98), 0.72) * 1.05;
	float line = water_y + 0.10 + 0.05 * sin(wp.x * 9.0 + sin(wp.z * 13.0));
	float wet = 1.0 - smoothstep(line, line + 0.12, wp.y);
	float slime = wet * smoothstep(water_y - 1.6, water_y, wp.y);
	vec3 c = mix(grey, bark * vec3(0.42, 0.40, 0.32), wet);
	c = mix(c, light * vec3(0.42, 0.50, 0.20), slime * 0.5);
	ALBEDO = c * mix(0.5, 1.0, COLOR.r) * mix(1.0, 0.62, rain_wet);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 1.6;
	ROUGHNESS = mix(mix(0.93, 0.45, wet), 0.5, rain_wet);
	SPECULAR = mix(0.08, 0.35, wet);
}
