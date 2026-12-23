shader_type spatial;
render_mode cull_back;
// Closed branches and keeled foliage sprays; the photographic tile shades the
// surface rather than cutting silhouettes out of a billboard.
global uniform float rain_wet;
uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D wood : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D foliage_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 canopy_dark : source_color = vec4(0.17, 0.25, 0.15, 1.0);
uniform vec4 canopy_light : source_color = vec4(0.34, 0.43, 0.22, 1.0);
varying flat float individual;
void vertex() {
	vec2 root = MODEL_MATRIX[3].xz;
	individual = fract(sin(dot(root, vec2(12.9871, 55.731))) * 12375.13);
}
void fragment(){
	float lit = COLOR.g;
	if (COLOR.r > 0.5) {
		vec3 flecks = texture(leaves, UV).rgb;
		float sample_luma = dot(flecks, vec3(0.24,0.61,0.15));
		vec3 leaf = mix(canopy_dark.rgb, canopy_light.rgb, clamp(0.67*lit + 0.27*COLOR.b + 0.15*individual - 0.12,0.0,1.0));
		ALBEDO = leaf * (0.80 + min(sample_luma * 1.85,0.70)) * mix(1.0,0.86,rain_wet);
		NORMAL_MAP = texture(foliage_relief, UV).rgb;
		NORMAL_MAP_DEPTH = 0.20;
		ROUGHNESS = mix(0.87,0.68,rain_wet);
		SPECULAR = 0.06 * rain_wet;
		AO = mix(0.74,1.0,lit);
		BACKLIGHT = ALBEDO * vec3(.42,.56,.33);
	} else {
		ALBEDO = texture(wood, UV).rgb * mix(.82,1.03,individual) * mix(1.0,.76,rain_wet);
		ROUGHNESS = mix(.91,.73,rain_wet);
		SPECULAR = .12;
		AO = mix(.80,.98,lit);
	}
	AO_LIGHT_AFFECT = .16;
}
