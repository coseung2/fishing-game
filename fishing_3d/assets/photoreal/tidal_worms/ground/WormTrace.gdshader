shader_type spatial;
// Ragworm cast ring: outer diameter 14-28 mm, central dark hole 4-8 mm.
// Uses the same TidalMud scan skin and sky-fill emission as the surrounding mud;
// one ring colour scalar and one dark-hole scalar are the only tints.
#include "res://assets/photoreal/tidal_worms/ground/TidalMudSkin.gdshaderinc"
uniform float hole_ratio = 0.25;
uniform float ring_factor = 0.62;
uniform float center_factor = 0.08;
uniform float roughness_center = 0.36;
uniform float roughness_rim = 0.84;
uniform float specular = 0.16;
varying vec3 trace_wp;
varying vec3 trace_wn;
varying float trace_t;

void vertex() {
	trace_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	trace_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	trace_t = clamp(UV.x, 0.0, 1.0);
}

void fragment() {
	vec3 pert;
	float steep;
	vec3 g = skin_ground_mud(trace_wp, trace_wn, pert, steep);
	float hole = 1.0 - smoothstep(hole_ratio - 0.015, hole_ratio + 0.05, trace_t);
	vec3 col = skin_tint(g, mix(ring_factor, center_factor, hole));
	ALBEDO = max(col, vec3(0.0));
	EMISSION = skin_sky_emission(ALBEDO, steep);
	vec3 wn = normalize(trace_wn + pert * 0.85);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ROUGHNESS = clamp(mix(roughness_rim, roughness_center, hole), 0.18, 0.92);
	METALLIC = 0.0;
	SPECULAR = mix(specular * 0.55, specular, hole);
}
