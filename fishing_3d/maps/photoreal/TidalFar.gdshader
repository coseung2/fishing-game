shader_type spatial;
// renderer: forward_plus
// Hills and islands kilometres off across the flats: hardly more than their
// outline, wooded, standing in the same air as the sky behind them.
render_mode unshaded, fog_disabled, cull_back;
#include "res://maps/photoreal/TidalAir.gdshaderinc"
global uniform vec4 far_air;
// Share of the air between, at the foot and at the crest.
uniform vec2 air = vec2(0.75, 0.55);
uniform float crest = 60.0;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 dir = normalize(wp - CAMERA_POSITION_WORLD);
	dir.y = max(dir.y, 0.004);
	vec3 behind = weathered(open_air(normalize(vec3(dir.x, dir.y * 0.6 + 0.012, dir.z))) * energy, dir);
	float wood = n3(vec3(wp.xz * 0.045, wp.y * 0.09)) * 0.6 + n3(vec3(wp.xz * 0.16, wp.y * 0.3)) * 0.4;
	float canopy = n3(vec3(wp.xz * 0.42, wp.y * 0.6)) * 0.55 + n3(vec3(wp.xz * 1.15, wp.y * 1.3)) * 0.45;
	float lit = clamp(dot(normalize(wn), sun_to) * 0.5 + 0.5, 0.0, 1.0);
	// Near ridges read as forest in the haze: a dark grey-green (#5F6368 and
	// darker in the hollows), its canopy uneven row on row.
	vec3 near_c = mix(vec3(0.042, 0.055, 0.058), vec3(0.128, 0.142, 0.156), wood);
	near_c *= 0.72 + 0.56 * canopy;
	near_c *= (0.55 + 0.85 * lit) * energy;
	// Broad day: a cooler blue-grey for the wooded ridges (not a bright
	// yellow-green or pale mint), and clearer air so the near hills keep their
	// body instead of washing into the pale day sky.
	near_c = mix(near_c, near_c * vec3(1.07, 1.10, 1.26), noon);
	near_c *= mix(1.0, 0.25, dark);
	float share = mix(air.x, air.y, clamp(wp.y / crest, 0.0, 1.0)) * mix(1.0, 0.42, noon);
	ALBEDO = mix(near_c, behind, share);
	// Rain and sea fog take them back into the sky altogether.
	ALPHA = 1.0 - smoothstep(0.0, 0.92, far_air.w);
}
