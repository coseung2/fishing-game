shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Mud-clod skin: the same TidalMud scan albedo/normal (world triplanar, near
// ground scale + 3.2x detail) and same sky-fill emission as the surrounding
// flat. UV2 x/y masks only choose inner cut (0.56) vs outer skin (0.85).
#include "res://assets/photoreal/tidal_worms/ground/TidalMudSkin.gdshaderinc"
uniform sampler2D mud_fields : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 soil_wp;
varying vec3 soil_wn;
void vertex() {
	soil_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	soil_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 f = texture(mud_fields, UV).rgb;
	float cut = clamp(UV2.x, 0.0, 1.0);
	float skin = clamp(UV2.y * (0.74 + 0.50 * f.b), 0.0, 1.0);
	vec3 pert;
	float steep;
	vec3 gcol = skin_ground_mud(soil_wp, soil_wn, pert, steep);
	float fac = mix(0.56, 0.85, skin);
	ALBEDO = skin_tint(gcol, fac);
	EMISSION = skin_sky_emission(ALBEDO, steep);
	vec3 wn = normalize(soil_wn + pert * 0.85);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	// Ground matte on the outer skin; gloss only on a freshly cut face.
	ROUGHNESS = clamp(mix(0.70, 0.42, cut) + (f.g - 0.5) * 0.10, 0.36, 0.92);
	SPECULAR = mix(0.12, 0.28, cut);
	METALLIC = 0.0;
	AO = 1.0 - 0.18 * cut;
}
