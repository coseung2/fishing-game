shader_type spatial;
// Fuji small shingle: exact scan meshes, independent from shared stones.
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
// renderer: forward_plus
// Loose stones lying on the ground's real relief (GroundPatch.gd): each one a
// scanned, water-worn stone in its own rock's colour (the instance colour),
// bedded in the soil, with dirt up its foot and soaked near the water.
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float water_y = 0.0;
uniform float soak = 0.2;
varying vec3 wp;
varying float above;
varying vec3 rock;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Each small stone conforms to the exact rendered patch level,
	// matching the nearby ground's fine/coarse ring and camera fade.
	float d=max(abs(root.x-ground_eye.x),abs(root.z-ground_eye.z));
	float lod=mix(2.3,5.2,smoothstep(4.83,5.12,d));
	float up=(1.-smoothstep(20.8,21.,d))*(.004+ground_lift(root.xz,lod));
	above = at.y - ground_base(at.xz);
	at.y += up;
	wp = at;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	rock = pow(COLOR.rgb, vec3(2.2));
	above /= max(size, 0.005);
}

void fragment() {
	vec3 a = texture(arm, UV).rgb;
	float grain = dot(texture(colour, UV).rgb, vec3(0.3, 0.59, 0.11));
	vec3 c = rock * clamp(grain * 2.3 + 0.12, 0.25, 1.9);
	// Soil washed against the foot, and the shade in the gap it sits in.
	float foot = 1.0 - smoothstep(0.02, 0.3, above + (grain - 0.4) * 0.12);
	c = mix(c, vec3(0.105, 0.078, 0.052), foot * 0.75);
	float ragged = water_y + soak * (0.65 + 0.3 * sin(wp.x * 5.1 + sin(wp.z * 7.3)));
	float wet = 1.0 - smoothstep(ragged - 0.05, ragged + 0.06, wp.y);
	c = mix(c, c * vec3(0.55, 0.66, 0.36), wet * smoothstep(water_y - 0.6, water_y, wp.y) * 0.4);
	ALBEDO = c * mix(1.0, 0.52, wet) * mix(1.0, 0.55, foot);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = .55;
	ROUGHNESS = mix(max(a.g, 0.72), 0.34, wet);
	SPECULAR = mix(.078,.18,wet);
	AO = a.r * mix(1.0, 0.45, foot);
	AO_LIGHT_AFFECT = 0.35;
	ALBEDO *= mix(1.0, 0.6, rain_wet);
	ROUGHNESS = mix(ROUGHNESS, 0.3, rain_wet);
}
