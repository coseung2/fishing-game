shader_type spatial;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
global uniform vec3 day_light; // WeatherLook.gd
uniform float night_lift = 0.0;
// Place-set option (0 keeps the original shader; EstuaryBreakwater sets 1):
// darken pale twig bark at night so thin branches stay inside the crown.
uniform float twig_night_w = 0.0;
uniform float near_fade = 0.0;
// Place-set option (0 keeps the original shader): hide low pine boughs in the
// walking eye band while keeping the trunk and the root flare. pine scans
// carry thick bare lower branches, flat and pipe-like at arm's length.
uniform float prune_lo = 0.0;
uniform float prune_hi = 0.0;
uniform float prune_stub = 0.20;
// Height-indexed stem centre (raw x,z) and trunk radius, from StemProfile.gd.
uniform sampler2D stem_lut : filter_linear, repeat_disable;
// renderer: forward_plus
// Photoscanned trees (tools/scenery/trees): the scan's own bark on the near
// mesh, moving with the sprays of TreeScan.gdshader.

#include "res://maps/Wind.gdshaderinc"
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float piece_height = 10.0;
// An old trunk's plated bark over a young scan's smooth one (0 leaves it),
// laid from the sides at `plate_scale` repeats a metre, on the trunk alone.
uniform float plated = 0.0;
// How far the butt swells into its roots (0: as scanned).
uniform float flare = 0.0;
uniform float plate_scale = 0.62;
uniform sampler2D plate_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plate_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 grown;
varying vec3 side;
varying vec3 bark_wp;
varying float prune_h;
varying float prune_radial;
varying float prune_keep;

void vertex() {
	if (flare > 0.0) {
		// Saplings were scanned; a grown tree widens into its roots, in ridges
		// that run out and down into the soil on every side but not evenly.
		float tall_m = length(MODEL_MATRIX[1].xyz);
		float up = max(VERTEX.y * tall_m - 0.3, 0.0);
		float turn = atan(VERTEX.z, VERTEX.x);
		float own = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.283;
		float ridge = pow(0.5 + 0.5 * sin(turn * 4.0 + own + 0.8 * sin(turn * 2.0 + own * 1.7)), 2.0);
		float trunk = 1.0 - smoothstep(0.05, 0.12, COLOR.g);
		VERTEX.xz *= 1.0 + flare * trunk * (exp(-up / 0.42) * 0.35 + exp(-up / 0.15) * (0.25 + 1.5 * ridge));
	}
	grown = VERTEX * length(MODEL_MATRIX[1].xyz);
	side = NORMAL;
	vec3 root = MODEL_MATRIX[3].xyz;
	float along = clamp(VERTEX.y / piece_height, 0.0, 1.0);
	float tall = piece_height * length(MODEL_MATRIX[1].xyz);
	vec2 push = wind_sway(root, tall, TIME, 5.0) * along * along * tall * 0.10;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bough = wind_bough(at, COLOR.b, root, TIME) * COLOR.g * 0.055 * min(1.0, tall * 0.2);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(push.x, bough - dot(push, push) * 0.4, push.y);
	bark_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (prune_hi > 0.0) {
		float t = clamp(VERTEX.y / max(piece_height, 0.01), 0.0, 1.0);
		vec4 stem = texture(stem_lut, vec2(t, 0.5));
		vec3 cw = (MODEL_MATRIX * vec4(stem.r, VERTEX.y, stem.g, 1.0)).xyz;
		vec3 wp0 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		prune_radial = length(vec2(wp0.x - cw.x, wp0.z - cw.z));
		float hs = sqrt(length(MODEL_MATRIX[0].xyz) * length(MODEL_MATRIX[2].xyz));
		prune_keep = stem.b * hs + prune_stub;
		prune_h = wp0.y - MODEL_MATRIX[3].y;
	} else {
		prune_radial = 0.0;
		prune_keep = 1.0e9;
		prune_h = 0.0;
	}
}

void fragment() {
	if (prune_hi > 0.0 && prune_h > prune_lo && prune_h < prune_hi && prune_radial > prune_keep) discard;
	if (near_fade > 0.0) {
		float fd = length(CAMERA_POSITION_WORLD - bark_wp);
		float fade = smoothstep(near_fade * 0.72, near_fade, fd);
		float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (dither > fade) discard;
	}
	vec3 bark = texture(colour, UV).rgb;
	vec3 bump = texture(relief, UV).rgb;
	float old = plated * (1.0 - smoothstep(0.05, 0.13, COLOR.g));
	if (old > 0.0) {
		vec2 w = pow(abs(side.xz) + 0.001, vec2(4.0));
		w /= w.x + w.y;
		vec2 a = grown.zy * plate_scale;
		vec2 b = grown.xy * plate_scale + 0.37;
		vec3 plate = texture(plate_colour, a).rgb * w.x + texture(plate_colour, b).rgb * w.y;
		// Plates grey and deepen toward the foot, and flake off orange above.
		plate = mix(plate * vec3(0.82, 0.8, 0.8), plate * vec3(1.16, 0.92, 0.72), smoothstep(2.0, 7.0, grown.y));
		bark = mix(bark, plate, old);
		bump = mix(bump, texture(plate_relief, a).rgb * w.x + texture(plate_relief, b).rgb * w.y, old);
	}
	// The foot stands in damp soil: darker, mossy, and in its own shade.
	float foot = 1.0 - smoothstep(0.1, 0.75 + 0.35 * sin(side.x * 5.0 + grown.x * 9.0), grown.y);
	bark = mix(bark, bark * vec3(0.52, 0.6, 0.34), foot * 0.75);
	bark *= mix(0.35, 1.0, smoothstep(0.2, 0.5, grown.y));
	ALBEDO = bark * mix(0.45, 1.0, COLOR.r);
	NORMAL_MAP = bump;
	NORMAL_MAP_DEPTH = mix(1.2, 1.9, old);
	ROUGHNESS = 0.92;
	SPECULAR = 0.06;
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.2;
	ALBEDO *= mix(1.0, 0.66, rain_wet);
	ROUGHNESS = mix(ROUGHNESS, 0.6, rain_wet);
	float night_lift_mix = 1.0 - smoothstep(0.22, 0.70, dot(day_light, vec3(0.333333)));
	// Twig bark is far paler than the leaf plates; at night it must sit inside
	// the crown instead of reading as pale lines. Trunks keep their silhouette.
	float twig = smoothstep(0.045, 0.14, COLOR.g);
	float twig_dim = mix(1.0, mix(1.0, 0.30, twig), twig_night_w);
	ALBEDO *= mix(1.0, twig_dim, night_lift_mix);
	EMISSION = bark * vec3(0.56, 0.68, 0.88) * night_lift_mix * night_lift * twig_dim;
}
