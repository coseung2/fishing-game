shader_type spatial;

uniform float eye_roughness = 0.42;
uniform float eye_metallic = 0.0;
uniform float eye_specular = 0.5;

vec3 linear_to_srgb(vec3 linear_rgb) {
	return mix(linear_rgb * 12.92,
		1.055 * pow(max(linear_rgb, vec3(0.0)), vec3(1.0 / 2.4)) - vec3(0.055),
		step(vec3(0.0031308), linear_rgb));
}

void fragment() {
	ALBEDO = OUTPUT_IS_SRGB ? linear_to_srgb(COLOR.rgb) : COLOR.rgb;
	ROUGHNESS = eye_roughness;
	METALLIC = eye_metallic;
	SPECULAR = eye_specular;
}
