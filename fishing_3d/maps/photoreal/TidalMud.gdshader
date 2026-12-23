shader_type spatial;
// renderer: forward_plus
// West Sea mud at mid tide on a clear evening. The shape is the mudflat's own
// (TidalShape.gdshaderinc), worked out at every vertex of the meshes that
// follow the eye (TidalMud.gd) and again at every pixel farther off; on it lie
// what the ebb leaves: ripple marks, soft lumps, drainage grooves down the
// banks, crab burrows with their spoil, and in every hollow a film of water
// that holds the sky. Behind the dike's foot it turns to gravel and turf.
render_mode cull_disabled;
global uniform float rain_wet;
#include "res://maps/Swell.gdshaderinc"
#include "res://maps/Swash.gdshaderinc"
#include "res://maps/photoreal/TidalShape.gdshaderinc"

uniform sampler2D gravel_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 wet_mud : source_color = vec3(0.262, 0.250, 0.238);
uniform vec3 dry_mud : source_color = vec3(0.480, 0.462, 0.432);
uniform vec3 diatoms : source_color = vec3(0.420, 0.340, 0.215);
uniform vec3 seepweed : source_color = vec3(0.330, 0.135, 0.130);
// Toward the evening sun as the sky paints it, and its light on wet mud.
uniform vec3 sun_to = vec3(0.2, 0.17, -0.96);
uniform vec3 sun_glint = vec3(0.0);
// What MapBase sets on every ground: the mirror's clip, the wet rim, the laps.
uniform float mirror_level = -10000.0;
uniform float wet_level = 0.0;
uniform float wet_edge = 0.022;
uniform float wet_gloss = 0.34;
uniform float swash = 0.0;
uniform float swash_rest = 0.0;
// Where the fine meshes lie, and how far they reach (TidalMud.gd).
uniform vec2 eye_at = vec2(1.0e5);
uniform vec4 reaches = vec4(0.0);
// 0 the terrain, 1 to 4 the meshes round the eye, 5 the flats far out.
instance uniform float part = 0.0;

varying vec3 wp;
varying vec3 form;
varying float edge_d;
varying float marsh;

// The flats run on past the terrain mesh: long low banks and pans with the
// sea between them.
float far_height(vec2 p) {
	float out_x = max(abs(p.x) - 118.0, 0.0), out_z = max(max(-p.y - 118.0, p.y - 118.0), 0.0);
	float t = smoothstep(0.0, 46.0, max(out_x, out_z));
	float y = tidal_height(p, 0.5);
	if (p.y > 30.0) return y;
	float bank = n(vec2(p.x * 0.006 + 40.0, p.y * 0.019)) * 0.62 + n(vec2(p.x * 0.021, p.y * 0.055 + 9.0)) * 0.38;
	float open = smoothstep(120.0, 900.0, length(p));
	float sea = (bank - mix(0.40, 0.60, open)) * 1.5;
	return mix(y, clamp(sea, -0.8, 0.5), t);
}

float lay(vec2 p) {
	if (part > 4.5) return far_height(p);
	return tidal_height(p, part < 0.5 || part > 3.5 ? 0.5 : (part > 2.5 ? 0.2 : 0.0));
}

// What the ebb writes on the mud, metres up or down. slope: 0 flat .. 1 bank.
float relief(vec2 p, float d, float slope, float px, out float hole) {
	hole = 0.0;
	float r = (n(p * 1.7) - 0.5) * 0.030;
	float fade = 1.0 - smoothstep(0.05, 0.25, px);
	if (fade <= 0.0) return r;
	r += (n(p * 4.3 + 7.0) - 0.5) * 0.020 * fade;
	float fine = 1.0 - smoothstep(0.012, 0.045, px);
	if (fine > 0.0) {
		// Ripple marks: bent crests a hand apart that fork and die out.
		float ph = dot(p, vec2(0.42, 0.91)) * 58.0 + n(p * 0.55 + 3.0) * 15.0 + n(p * 2.6) * 4.0;
		float crest = 0.5 + 0.5 * sin(ph);
		float runs = smoothstep(0.40, 0.60, n(p * 0.27 + 50.0) * 0.7 + n(p * 1.1 + 8.0) * 0.3) * (1.0 - slope);
		r += (crest * crest - 0.4) * 0.0095 * runs * fine;
		// Water has run down the banks in thin grooves.
		float g = abs(n(vec2(p.y * 4.6 + n(p * 1.1) * 2.0, d * 0.9 + 70.0)) - 0.5) * 2.0;
		r -= (1.0 - smoothstep(0.0, 0.22, g)) * 0.020 * slope * fine;
		r += (n(p * 13.0) - 0.5) * 0.0085 * fine;
	}
	float close = 1.0 - smoothstep(0.004, 0.014, px);
	if (close > 0.0) {
		r += ((n(p * 31.0) - 0.5) * 0.0042 + (n(p * 83.0) - 0.5) * 0.0016) * close;
		// Pricked all over by worms and by the air going out of it.
		r -= smoothstep(0.80, 0.93, n(p * 47.0 + 5.0)) * 0.0045 * close;
		// Crab burrows and the pellets thrown out round them.
		vec2 c = floor(p * 3.1);
		float own = h(c + 13.0);
		if (own > 0.60 - 0.18 * slope) {
			vec2 at = fract(p * 3.1) - 0.5 - (vec2(h(c + 3.0), h(c + 71.0)) - 0.5) * 0.55;
			at.y *= 0.8 + 0.4 * own;
			float across = length(at) / 3.1;
			float size = 0.007 + 0.014 * h(c + 29.0);
			hole = 1.0 - smoothstep(size * 0.75, size * 1.15, across);
			r -= hole * 0.03;
			float ring = smoothstep(size, size * 1.7, across) * (1.0 - smoothstep(size * 2.2, size * 5.5, across));
			r += ring * (0.003 + 0.009 * n(p * 120.0) * n(p * 61.0)) * close;
		}
	}
	return r;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	edge_d = tidal_shore(wp.xz);
	form = vec3(0.0, 1.0, 0.0);
	if (part > 0.5) {
		float y = lay(wp.xz);
		if (part < 4.5) {
			float e = part < 1.5 ? 0.03 : (part < 2.5 ? 0.06 : 0.14);
			form = normalize(vec3(y - lay(wp.xz + vec2(e, 0.0)), e, y - lay(wp.xz + vec2(0.0, e))));
			if (part < 2.5) {
				float hole;
				float slope = smoothstep(0.04, 0.16, 1.0 - form.y) + 0.4 * (1.0 - smoothstep(4.0, 9.0, edge_d));
				y += relief(wp.xz, edge_d, clamp(slope, 0.0, 1.0), part < 1.5 ? 0.012 : 0.03, hole);
			}
			// Each mesh tucks its rim under the next one out.
			vec2 off = abs(wp.xz - eye_at);
			float reach = part < 1.5 ? reaches.x : (part < 2.5 ? reaches.y : (part < 3.5 ? reaches.z : reaches.w));
			if (max(off.x, off.y) > reach - 0.02) y -= 0.06;
		}
		VERTEX.y = y - MODEL_MATRIX[3].y;
		wp.y = y;
		NORMAL = form;
	}
	marsh = tidal_marsh(wp.xz, edge_d);
}

void fragment() {
	bool mirrored = CAMERA_POSITION_WORLD.y < mirror_level;
	if (mirrored && wp.y < mirror_level) discard;
	vec2 p = wp.xz;
	vec2 off = abs(p - eye_at);
	float away = max(off.x, off.y);
	if (!mirrored) {
		// The coarser mesh leaves a hole where a finer one lies.
		if (part < 0.5 && away < reaches.w - 0.5) discard;
		if (part > 3.5 && part < 4.5 && away < reaches.z - 0.3) discard;
		if (part > 2.5 && part < 3.5 && away < reaches.y - 0.25) discard;
		if (part > 1.5 && part < 2.5 && away < reaches.x - 0.1) discard;
	}
	if (part > 4.5 && max(abs(p.x), abs(p.y)) < 119.8) discard;
	float px = max(length(fwidth(p)), 0.0004);
	float eye_distance = distance(wp, CAMERA_POSITION_WORLD);

	vec3 macro = normalize(form);
	if (part < 0.5 || part > 3.5) { // Finer than their cells.
		float e = clamp(px * 0.7, 0.05, 1.2);
		float y0 = lay(p);
		macro = normalize(vec3(y0 - lay(p + vec2(e, 0.0)), e, y0 - lay(p + vec2(0.0, e))));
		macro = normalize(mix(macro, vec3(0.0, 1.0, 0.0), smoothstep(0.4, 3.0, px)));
	}
	float d = edge_d;
	float slope = clamp(smoothstep(0.04, 0.16, 1.0 - macro.y) + 0.4 * (1.0 - smoothstep(4.0, 9.0, d)), 0.0, 1.0);
	float hole, spare;
	float e = clamp(px * 0.8, 0.0025, 0.08);
	float m0 = relief(p, d, slope, px, hole);
	vec2 tilt = vec2(m0 - relief(p + vec2(e, 0.0), d, slope, px, spare), m0 - relief(p + vec2(0.0, e), d, slope, px, spare)) / e;
	tilt = clamp(tilt, vec2(-1.4), vec2(1.4));

	// How much water still lies about: most by the creek and in the pans of
	// the flat, little on the marsh. The film stands to one level in a hollow.
	float pan = n(p * 0.075 + 21.0) * 0.55 + n(p * 0.24 + 2.0) * 0.45;
	float drained = smoothstep(0.52, 0.84, wp.y) * (0.45 + 0.55 * smoothstep(-20.0, 12.0, p.y));
	float soaked = clamp(1.15 - 1.05 * drained + (pan - 0.5) * 1.5, 0.0, 1.0);
	float level = mix(-0.021, -0.0015, smoothstep(0.30, 1.0, soaked)) - 0.030 * smoothstep(0.004, 0.05, 1.0 - macro.y);
	float soft = 0.0012 + 0.16 * px;
	float film = smoothstep(-soft, soft, level - m0) * (1.0 - hole) * (1.0 - 0.75 * marsh);
	film = max(film, rain_wet * smoothstep(-0.004, 0.004, 0.002 - m0) * 0.8);
	float damp = max(soaked, rain_wet);

	float patchy = n(p * 0.31 + 4.0) * 0.5 + n(p * 1.23) * 0.3 + n(p * 5.1) * 0.2;
	vec3 mud = mix(dry_mud, wet_mud, clamp(0.30 + 0.70 * damp, 0.0, 1.0));
	mud *= 0.80 + 0.42 * patchy;
	mud = mix(mud, diatoms * (0.75 + 0.4 * patchy), 0.34 * smoothstep(0.52, 0.72, n(p * 0.17 + 80.0)) * (1.0 - film));
	// Crests dry first and pale; hollows keep the dark.
	mud *= 1.0 + clamp(m0 * 16.0, -0.22, 0.20) * (1.0 - smoothstep(0.02, 0.10, px));
	// Freshly torn mud on a bank's face is darker, almost blue.
	mud = mix(mud, wet_mud * vec3(0.80, 0.84, 0.90), 0.6 * smoothstep(0.03, 0.18, 1.0 - macro.y) * (1.0 - smoothstep(24.0, 60.0, eye_distance)));
	mud = mix(mud, mud * 0.18, hole);
	// Under and between the seepweed, and the whole patch from far away.
	float red = marsh * mix(0.22, 0.86, smoothstep(26.0, 85.0, eye_distance));
	mud = mix(mud, seepweed * (0.55 + 0.75 * patchy), red);

	float rough = mix(0.62, 0.40, damp);
	float shine = mix(0.22, 0.46, damp);
	vec3 up = normalize(macro + vec3(tilt.x, 0.0, tilt.y));
	// The film lies level and hides the relief under it.
	float still = (n(p * 7.0 + 0.4 * swell_time * vec2(0.3, 0.1)) - 0.5) * 0.010;
	vec3 flat_up = normalize(mix(macro, vec3(0.0, 1.0, 0.0), 0.7) + vec3(still, 0.0, still));
	vec3 world_n = normalize(mix(up, flat_up, film));
	// Through the film the mud shows, dark and clouded where silt has settled.
	mud *= mix(1.0, 0.50 + 0.42 * patchy + clamp(m0 * 9.0, -0.16, 0.16), film);
	rough = mix(rough, 0.035 + clamp(px * 0.5, 0.0, 0.16), film);
	shine = mix(shine, 0.5, film);

	// The rim the creek keeps soaked, and the film its last lap left.
	float rim = 1.0 - smoothstep(wet_level, wet_level + wet_edge + 0.05, wp.y);
	mud *= mix(1.0, 0.72, rim);
	rough = mix(rough, min(rough, wet_gloss), rim);
	if (swash > 0.0) {
		vec2 last = swash_last(p, swell_time);
		float now = swash_rest + swash * swash_height(p, swell_time);
		float top = swash_rest + swash * last.x;
		float run = (1.0 - smoothstep(top - 0.003, top + 0.003, wp.y)) * smoothstep(now - 0.002, now + 0.004, wp.y) * exp(-last.y / SWASH_DRY);
		mud *= 1.0 - 0.16 * run;
		rough = mix(rough, 0.07, run);
	}

	// Gravel under the riprap, turf over the dike and the reclaimed land.
	float land = smoothstep(21.6, 22.9, p.y + (n(p * 1.9) - 0.5) * 1.6);
	if (land > 0.0) {
		float turf = smoothstep(28.6, 30.4, p.y + (n(p * 1.1) - 0.5) * 2.0);
		vec3 stones = texture(gravel_albedo, p * 0.8).rgb;
		stones = stones * stones * vec3(0.30, 0.31, 0.33) * (0.55 + 0.9 * n(p * 6.0));
		vec3 grass = texture(turf_albedo, p * 0.22).rgb;
		float grey = dot(grass, vec3(0.3, 0.59, 0.11));
		grass = mix(grass, grey * vec3(1.75, 1.36, 0.78), 0.70 + 0.25 * patchy);
		mud = mix(mud, mix(stones, grass, turf), land);
		vec3 nm = mix(texture(gravel_normal, p * 0.45).rgb, texture(turf_normal, p * 0.22).rgb, turf) * 2.0 - 1.0;
		world_n = normalize(mix(world_n, normalize(macro + vec3(nm.x, 0.0, nm.y) * 0.8), land));
		rough = mix(rough, 0.95, land);
		shine = mix(shine, 0.12, land);
	}

	ALBEDO = mud;
	ROUGHNESS = rough;
	SPECULAR = shine;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	AO = 1.0 - 0.5 * hole;

	// The low sun on wet mud, from the sun as it is painted: the lamp that
	// casts the shadows stands higher than an evening sun does.
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 hv = normalize(v + sun_to);
	float a2 = pow(clamp(rough + 0.05, 0.05, 1.0), 4.0);
	float nh = max(dot(world_n, hv), 0.0);
	float lobe = a2 / (3.1416 * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0));
	float fresnel = 0.02 + 0.98 * pow(1.0 - max(dot(v, hv), 0.0), 5.0);
	float seen = max(dot(world_n, sun_to), 0.0) / max(4.0 * max(dot(world_n, v), 0.08) * max(dot(world_n, sun_to), 0.08), 0.02);
	EMISSION = sun_glint * min(lobe * fresnel * seen, 14.0) * (1.0 - land) * (1.0 - 0.8 * marsh) * smoothstep(-0.05, 0.015, wp.y);
}
