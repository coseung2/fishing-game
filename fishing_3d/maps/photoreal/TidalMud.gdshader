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
// A scan of real mud, for the grain no function has.
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 wet_mud : source_color = vec3(0.300, 0.324, 0.326);
uniform vec3 dry_mud : source_color = vec3(0.585, 0.555, 0.528);
uniform vec3 diatoms : source_color = vec3(0.420, 0.340, 0.215);
uniform vec3 seepweed : source_color = vec3(0.330, 0.135, 0.130);
// Toward the evening sun as the sky paints it, and its light on wet mud.
uniform vec3 sun_to = vec3(0.2, 0.17, -0.96);
uniform vec3 sun_glint = vec3(0.0);
uniform vec3 sky_fill = vec3(0.0);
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
uniform float close_reach = 0.0;
// How much of the mud lies under plants, posts and hulls (TidalMud.stand()).
uniform sampler2D stands : hint_default_black, filter_linear_mipmap, repeat_disable;
// 0 the terrain, 0.75 the patch under the eye, 1 to 4 the meshes round the eye, 5 the flats far out.
instance uniform float part = 0.0;

varying vec3 wp;
varying vec3 form;
varying float edge_d;
varying float marsh;
varying float bare; // The ground's own height, before anything written on it.

// The flats run on past the terrain mesh: long low banks and pans with the
// sea between them.
float far_height(vec2 p) {
	float out_x = max(abs(p.x) - 118.0, 0.0), out_z = max(max(-p.y - 118.0, p.y - 118.0), 0.0);
	float t = smoothstep(0.0, 46.0, max(out_x, out_z));
	float y = tidal_height(p, 1.5);
	if (p.y > 30.0) return y;
	// Beyond the terrain the flats go on as shoals between winding tidal
	// channels: a main lane out from the creek's mouth and two forks, joined
	// by smaller runnels, with no raised plateaus lying like stray patches.
	float meander = 26.0 * sin(p.y * 0.011 + 1.4) + 12.0 * sin(p.y * 0.031 + 0.3);
	float lane = abs(p.x - meander);
	float lane2 = abs(p.x - meander - 34.0 - p.y * 0.10) * 1.35;
	float lane3 = abs(p.x - meander + 42.0 + p.y * 0.075) * 1.45;
	float chan = min(lane / (15.0 + 6.0 * sin(p.y * 0.037 + 2.0)), min(lane2 / 10.0, lane3 / 9.0));
	float shoal = n(vec2(p.x * 0.0075 + 11.0, p.y * 0.011 + 3.0)) * 0.55 + n(vec2(p.x * 0.022 + 4.0, p.y * 0.031 + 17.0)) * 0.30 + n(vec2(p.x * 0.06 + 9.0, p.y * 0.05 + 2.0)) * 0.15;
	float runnel = 1.0 - smoothstep(0.0, 0.085, abs(n(vec2(p.x * 0.014 + 31.0, p.y * 0.017 + 7.0)) - 0.5));
	float sea = (shoal - 0.48) * 1.55;
	sea -= 0.34 * smoothstep(0.30, 1.0, chan);
	sea -= 0.20 * runnel;
	sea += (n(vec2(p.x * 0.09 + 3.0, p.y * 0.07 + 8.0)) - 0.5) * 0.06;
	return mix(y, sea, t * (1.0 - smoothstep(19.0, 21.5, p.y)));
}

float lay(vec2 p) {
	if (part > 4.5) return far_height(p);
	return tidal_height(p, part < 0.5 || part > 3.5 ? 1.4 : (part > 2.5 ? 0.5 : (part > 1.5 ? 0.36 : (part > 0.9 ? 0.17 : 0.0))));
}

// The broad lumps the nearest meshes carry themselves.
// Along the water's line the mud is broken small, so the water ends on it in
// a sharp line that never runs straight.
float lumps(vec2 p, float y) {
	float line = 1.0 - smoothstep(0.03, 0.14, abs(y));
	float r = (n(p * 0.55 + vec2(21.0, 3.0)) - 0.5) * 0.075 + (n(p * 1.27 + vec2(5.0, 62.0)) - 0.5) * 0.048;
	r += (n(p * 2.9 + 13.0) - 0.5) * 0.022 + (n(p * 4.3 + 7.0) - 0.5) * 0.011;
	return r + (line > 0.0 ? line * ((n(p * 6.1 + n(p * 2.0) * 2.0) - 0.5) * 0.036 + (n(p * 14.0 + 3.0) - 0.5) * 0.016) : 0.0);
}

// Branching rills 3 to 20 cm wide, a couple of centimetres deep: the zero
// lines of two winding fields fork and join as a rill network does.
float rills(vec2 p, float y, float px) {
	float mask = smoothstep(0.32, 0.56, n(p * 0.19 + vec2(73.0, 21.0))) * smoothstep(0.04, 0.14, y);
	if (mask <= 0.0) return 0.0;
	float a = n(p * 1.05 + vec2(13.0, 7.0)) - 0.5;
	float b = n(p * 2.35 + vec2(31.0, 57.0)) - 0.5;
	float w = 0.012 + 0.058 * smoothstep(0.30, 0.86, n(p * 0.31 + vec2(19.0, 67.0)));
	float g = exp(-pow(a / w, 2.0)) * 0.85;
	g = max(g, exp(-pow(b / (w * 2.1), 2.0)) * 0.60 * smoothstep(0.38, 0.60, n(p * 0.83 + 7.0)));
	return -0.038 * g * mask * (1.0 - smoothstep(0.010, 0.055, px));
}

// Burrows 1 to 5 cm across, elliptical and ragged. Each stays well inside its
// cell (so no edge ever cuts it square) and its mouth is bitten out of round.
// x: how much of a hole is here, y: metres from its edge, z: its radius.
vec3 burrows(vec2 p, float per, vec2 size, float crowd, float seed) {
	vec2 q = p * per;
	vec2 c = floor(q);
	float own = h(c + seed);
	if (own > crowd) return vec3(0.0, 9.0, 0.0);
	vec2 at = fract(q) - 0.5 - (vec2(h(c + seed + 3.0), h(c + seed + 71.0)) - 0.5) * 0.36;
	float turn = h(c + seed + 17.0) * 6.2832;
	at = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * at;
	at.y /= 1.0 + 0.75 * h(c + seed + 5.0);
	float r = mix(size.x, size.y, pow(h(c + seed + 29.0), 2.2));
	float bitten = r * (0.80 + 0.45 * n(at * per / max(r, 0.001) * 1.3 + c * 7.0));
	float across = length(at) / per;
	return vec3(1.0 - smoothstep(bitten * 0.62, bitten * 1.12, across), across - bitten, r);
}

// Clods of mud 0.5 to 4 cm across, each well inside its cell, irregular and
// rounded over rather than a faceted half-ball.
// x: its height in metres here, y: nothing, z: 1 where a clod lies.
vec3 clods(vec2 p, float per, float crowd, float seed) {
	vec2 q = p * per;
	vec2 c = floor(q);
	if (h(c + seed) > crowd) return vec3(0.0);
	vec2 at = fract(q) - 0.5 - (vec2(h(c + seed + 3.0), h(c + seed + 11.0)) - 0.5) * 0.36;
	float rad = mix(0.085, 0.25, pow(h(c + seed + 23.0), 1.7));
	if (length(at) > rad * 1.4) return vec3(0.0);
	float turn = h(c + seed + 47.0) * 6.2832;
	vec2 r2 = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * at;
	r2.y /= 1.0 + 0.75 * h(c + seed + 31.0);
	float a = atan(r2.y, r2.x);
	float lobe = 0.84 + 0.16 * sin(a * 3.0 + h(c + seed + 5.0) * 6.2832) + 0.10 * sin(a * 5.0 + h(c + seed + 7.0) * 6.2832);
	float r = length(r2) / (rad * lobe);
	if (r >= 1.0) return vec3(0.0);
	float top = sqrt(1.0 - r * r) * (1.0 - smoothstep(0.70, 1.0, r));
	float size = rad / per;
	float hgt = top * size * 0.85 * (0.7 + 0.5 * h(c + seed + 13.0));
	return vec3(hgt, r, 1.0);
}

// What the ebb and the crabs write on the mud, metres up or down.
// slope: 0 flat .. 1 bank.
float relief(vec2 p, float y, float slope, float px) {
	float r = lumps(p, y) + rills(p, y, px) * (1.0 - 0.85 * slope);
	float fine = 1.0 - smoothstep(0.010, 0.040, px);
	if (fine > 0.0) {
		// Ripple marks lie in patches with none between; their crests bend,
		// fork, run together and die out, here a finger apart and there a hand.
		float rippled = smoothstep(0.30, 0.78, n(p * 0.13 + 50.0) * 0.62 + n(p * 0.47 + 8.0) * 0.38) * (1.0 - slope) * smoothstep(0.06, 0.20, y);
		if (rippled > 0.0) {
			vec2 bent = p + (vec2(n(p * 0.9 + 3.0), n(p * 0.9 + 63.0)) - 0.5) * 0.8 + (vec2(n(p * 3.1), n(p * 3.1 + 21.0)) - 0.5) * 0.16;
			float ph = dot(bent, vec2(0.42, 0.91)) * 46.0 + n(p * 0.35 + 3.0) * 26.0;
			float crest = 0.5 + 0.5 * sin(ph);
			r += (crest * crest - 0.4) * 0.0105 * rippled * mix(0.35, 1.0, n(p * 1.9 + 12.0)) * fine;
		}
		// Torn and slumped on the banks, smooth and rough by turns elsewhere.
		float coarse = smoothstep(0.35, 0.75, n(p * 0.7 + 33.0));
		// Each octave turned against the last, so none lines up with a grid.
		vec2 q = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p;
		r += (n(q * 8.3 + n(p * 3.0) * 1.7) - 0.5) * mix(0.002, 0.009, max(coarse, slope)) * fine;
		r += (n(mat2(vec2(0.45, 0.89), vec2(-0.89, 0.45)) * p * 18.0 + n(q * 7.0) * 1.9) - 0.5) * mix(0.0004, 0.0032, max(coarse, slope)) * fine;
	}
	return r;
}

// And what lies on it that only shows close by: burrows, the pellets thrown
// out of them, bits of shell. `extra`: x a hole, y broken shell, z spoil.
float closeup(vec2 p, float y, float slope, float px, out vec3 extra) {
	extra = vec3(0.0);
	float r = 0.0;
	float close = 1.0 - smoothstep(0.0035, 0.012, px);
	if (close > 0.0 && y > -0.02) {
		// Crabs keep together: some ground is riddled and some has none.
		float crowd = smoothstep(0.34, 0.68, n(p * 0.47 + 14.0) * 0.7 + n(p * 1.7 + 2.0) * 0.3);
		vec3 big = burrows(p, 3.3, vec2(0.006, 0.025), 0.10 + 0.75 * crowd, 13.0);
		vec3 mid = burrows(p, 6.6, vec2(0.0035, 0.013), 0.62 * crowd + 0.08, 131.0);
		vec3 pin = burrows(p, 15.0, vec2(0.0015, 0.0045), 0.62 * smoothstep(0.45, 0.8, n(p * 1.1 + 70.0)), 57.0);
		float hole = max(big.x, max(mid.x, pin.x * 0.8));
		r -= (big.x * 0.018 + mid.x * 0.009 + pin.x * 0.003) * close;
		// The rim trodden down and ringed with the mud dug out of the hole, and
		// clods thrown to one side of it.
		float ring = exp(-max(big.y, 0.0) / (0.008 + big.z * 0.6)) * (1.0 - big.x) * step(big.y, 1.0);
		ring *= 0.55 + 0.9 * n(p * 19.0 + 8.0);
		r += ring * 0.005 * close;
		float spoil = max(ring, 0.9 * smoothstep(0.20, 0.64, n(p * 0.9 + 51.0) + 0.3 * (crowd - 0.5)));
		spoil *= (0.45 + 0.55 * crowd) * smoothstep(0.02, 0.10, y) * (1.0 - 0.9 * slope);
		vec3 c1 = clods(p, 11.0, 0.22 + 0.48 * spoil, 211.0);
		vec3 c2 = clods(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p + 3.0, 23.0, 0.26 + 0.64 * spoil, 307.0);
		float balls = max(c1.x, c2.x);
		r += (balls + ring * 0.004) * close;
		// A bit of broken shell now and then.
		vec2 sc = floor(p * 3.4);
		float sr = h(sc + 401.0);
		if (sr < 0.20) {
			vec2 at = (fract(p * 3.4) - 0.5 - (vec2(h(sc + 5.0), h(sc + 9.0)) - 0.5) * 0.7) / 3.4;
			float turn = sr * 260.0;
			at = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * at;
			float size = mix(0.004, 0.017, pow(h(sc + 31.0), 1.8));
			float o = length(at * vec2(1.0, 1.0 + 0.8 * h(sc + 8.0))) / size;
			float bit = (1.0 - smoothstep(0.86, 1.0, o)) * smoothstep(-0.05, 0.05, at.x / size + 0.7 * (h(sc + 77.0) - 0.4) + 0.25 * n(at * 500.0));
			extra.y = bit;
			r += bit * size * 0.32 * sqrt(max(1.0 - o * o * 0.8, 0.0)) * close;
		}
		extra.x = hole * close;
		extra.z = step(0.0002, balls) * close;
	}
	return r;
}

float land_near(float z) { return smoothstep(21.6, 22.9, z); }

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	edge_d = tidal_shore(wp.xz);
	form = vec3(0.0, 1.0, 0.0);
	bare = wp.y;
	if (part > 0.5) {
		float y = lay(wp.xz);
		bare = y;
		if (part < 4.5) {
			float e = part < 1.5 ? 0.03 : (part < 2.5 ? 0.06 : 0.14);
			form = normalize(vec3(y - lay(wp.xz + vec2(e, 0.0)), e, y - lay(wp.xz + vec2(0.0, e))));
			vec2 off = abs(wp.xz - eye_at);
			if (part < 0.9) {
				float slope = smoothstep(0.02, 0.14, 1.0 - form.y);
				float whole = 1.0 - smoothstep(0.70, 0.97, max(off.x, off.y) / close_reach);
				// Burrows and clods are drawn by the pixel shader alone: the cells
				// are too coarse to cut them round.
				y += mix(lumps(wp.xz, bare), relief(wp.xz, bare, slope, 0.0035), whole);
				float pool = tidal_pool(wp.xz) - 0.006;
				if (pool > y) y = pool; // Water lies flat over what is under it.
			} else if (part < 2.5) y += lumps(wp.xz, bare);
			// Each mesh tucks its rim under the next one out.
			float reach = part < 0.9 ? close_reach : part < 1.5 ? reaches.x : (part < 2.5 ? reaches.y : (part < 3.5 ? reaches.z : reaches.w));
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
		if (part > 3.5 && part < 4.5 && away < reaches.z - 1.1) discard;
		if (part > 2.5 && part < 3.5 && away < reaches.y - 0.65) discard;
		if (part > 1.5 && part < 2.5 && away < reaches.x - 0.26) discard;
		if (part > 0.9 && part < 1.5 && away < close_reach - 0.13) discard;
	}
	if (part > 4.5 && max(abs(p.x), abs(p.y)) < 119.8) discard;
	if (part > 4.5 && part < 5.5 && p.y > 20.0 && p.y < 48.0) discard; // The dike's own strip.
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
	float slope = smoothstep(0.02, 0.14, 1.0 - macro.y);
	vec3 extra;
	float e = clamp(px * 0.8, 0.0025, 0.08);
	float m0 = relief(p, bare, slope, px);
	// Worked out once: the slope of relief and burrows is read off the
	// neighbouring pixels instead of working each one out twice more.
	float small = closeup(p, bare, slope, px, extra);
	float hole = extra.x;
	m0 += small;
	vec2 jx = dFdx(p), jy = dFdy(p);
	float jac = jx.x * jy.y - jx.y * jy.x;
	vec2 rise = vec2(dFdx(m0), dFdy(m0));
	vec2 tilt = vec2(0.0);
	if (abs(jac) > 1e-12) tilt = -clamp(vec2(jy.y * rise.x - jx.y * rise.y, jx.x * rise.y - jy.x * rise.x) / jac, vec2(-1.4), vec2(1.4));
	// Two lays of the scan, turned and scaled apart, one giving way to the other.
	vec2 pa = p * 0.62, pb = mat2(vec2(0.53, 0.85), vec2(-0.85, 0.53)) * p * 0.91 + 0.37;
	float lay_b = smoothstep(0.42, 0.58, n(p * 0.8 + 15.0) * 0.7 + n(p * 3.7) * 0.3);
	vec2 ga = texture(mud_normal, pa).rg * 2.0 - 1.0, gb = texture(mud_normal, pb).rg * 2.0 - 1.0;
	gb = mat2(vec2(0.53, -0.85), vec2(0.85, 0.53)) * gb;
	float crumb = mix(0.12, 0.50, smoothstep(0.30, 0.72, n(p * 0.7 + 33.0) * 0.6 + n(p * 2.9 + 4.0) * 0.4 + 0.35 * slope));
	tilt += mix(ga, gb, lay_b) * vec2(1.0, -1.0) * crumb;
	float grit = dot(mix(texture(mud_albedo, pa).rgb, texture(mud_albedo, pb).rgb, lay_b), vec3(0.3, 0.59, 0.11)) / 0.10;

	// How much water still lies about: most by the creek and in the pans of
	// the flat, little on the marsh. The film stands to one level in a hollow.
	float pan = n(p * 0.075 + 21.0) * 0.55 + n(p * 0.24 + 2.0) * 0.45;
	float drained = smoothstep(0.52, 0.84, wp.y) * (0.45 + 0.55 * smoothstep(-20.0, 12.0, p.y));
	float soaked = clamp(1.15 - 1.05 * drained + (pan - 0.5) * 1.5, 0.0, 1.0);
	float soft = 0.0012 + 0.16 * px;
	// Pools lie dead level, at the height their lowest rim lets them; where the
	// ground tilts nothing stands but the wet in its smallest hollows.
	float top = bare + m0;
	float deep = tidal_pool(p) - 0.006 - top;
	float level = mix(-0.018, 0.0042, smoothstep(0.30, 1.0, soaked)) - 0.030 * smoothstep(0.0006, 0.005, 1.0 - macro.y);
	// Nor on the banks: the crown of a hump is level too, and drains first.
	level -= 0.040 * (1.0 - smoothstep(8.0, 15.0, d)) + 0.040 * smoothstep(0.004, 0.02, tidal_cut(p, 2.0));
	float film = max(smoothstep(0.0, 0.012 + soft, deep), smoothstep(-soft, soft, level - m0) * (1.0 - 0.75 * marsh)) * (1.0 - hole * step(deep, 0.0));
	// Under the creek nothing shines: the water over it does that.
	float drowned = 1.0 - smoothstep(-0.008, 0.004, wp.y);
	film *= 1.0 - drowned;
	// The mud round a pool stays dark a good way up from it.
	float seep = exp(-max(-deep, 0.0) * 55.0) * step(-1.0, deep);
	film = max(film, rain_wet * smoothstep(-0.004, 0.004, 0.002 - m0) * 0.8);
	// Gravel under the riprap, turf over the dike and the reclaimed land.
	float land = smoothstep(22.2, 23.5, p.y + (n(p * 1.9) - 0.5) * 1.4);
	// The last tide left a wet margin up the bank: dark at the water and drying
	// by degrees over a hand to a forearm of mud, not a line drawn round the shore.
	float shore_up = wp.y + 0.045 * (n(p * 1.3 + 9.0) - 0.5) + 0.020 * (n(p * 5.1 + 2.0) - 0.5) - wet_level;
	float shore_wet = (1.0 - smoothstep(0.01, 0.15 + 0.06 * n(p * 0.55 + 31.0), shore_up)) * (1.0 - land_near(p.y));
	// Under the riprap at the dike's foot the mud lies wet.
	float foot = smoothstep(21.35, 21.95, p.y) * (1.0 - smoothstep(22.25, 22.95, p.y));
	float wet_base = max(shore_wet, 0.85 * foot);
	float damp = max(max(soaked, max(0.95 * seep, wet_base)), rain_wet);
	// Bands of damp ground lying wet in patches over a third of the flat.
	float patch_moist = smoothstep(0.47, 0.58, n(p * 0.17 + 17.0) * 0.55 + n(p * 0.62 + 4.0) * 0.30 + n(p * 2.1 + 9.0) * 0.15 + 0.10 * (soaked - 0.5));
	damp = max(damp, 0.92 * patch_moist);

	float patchy = n(p * 0.31 + 4.0) * 0.5 + n(p * 1.23) * 0.3 + n(p * 5.1) * 0.2;
	// It dries in patches with a ragged edge: a skin gone pale and matt on the
	// crowns, dark ground between, and the last sheets of water below.
	float dried = smoothstep(0.47, 0.60, n(p * 0.42 + 91.0) * 0.50 + n(p * 1.7 + 17.0) * 0.27 + n(p * 6.3 + 6.0) * 0.13 + n(p * 19.0) * 0.10 + 3.0 * clamp(m0, -0.02, 0.02) + 0.10 * drained - 0.06 * seep) * (1.0 - rain_wet) * smoothstep(0.10, 0.30, wp.y);
	damp = mix(max(damp, 0.62), damp * 0.35, dried);
	damp = max(damp, wet_base);
	vec3 mud = mix(dry_mud * 1.22, wet_mud * 0.92, clamp(0.08 + 0.92 * damp, 0.0, 1.0));
	mud *= (0.82 + 0.36 * patchy) * mix(1.0, clamp(grit, 0.45, 1.7), 0.45 + 0.30 * crumb);
	mud = mix(mud, diatoms * (0.75 + 0.4 * patchy), 0.34 * smoothstep(0.52, 0.72, n(p * 0.17 + 80.0)) * (1.0 - film));
	// Crests dry first and pale; hollows keep the dark.
	mud *= 1.0 + clamp(m0 * 16.0, -0.22, 0.20) * (1.0 - smoothstep(0.02, 0.10, px));
	// Freshly torn mud on a bank's face is greyer, in faint beds as it was laid.
	float steep = smoothstep(0.03, 0.18, 1.0 - macro.y);
	float beds = n(vec2(wp.y * 34.0 + 3.0 * n(p * 1.1), n(p * 0.4) * 5.0));
	mud = mix(mud, wet_mud * vec3(0.98, 1.01, 1.06) * (0.80 + 0.45 * beds) * (0.8 + 0.4 * patchy), 0.65 * steep);
	// Clods dry a little paler; a burrow is dark inside.
	mud = mix(mud, dry_mud * (0.85 + 0.35 * n(p * 61.0)), 0.10 * extra.z * (1.0 - film));
	mud = mix(mud, mud * 0.42, hole);
	mud = mix(mud, mix(vec3(0.62, 0.60, 0.56), vec3(0.34, 0.33, 0.34), h(floor(p * 3.4) + 2.0)), extra.y * 0.85);
	// Under and between the seepweed, and the whole patch from far away.
	float red = marsh * mix(0.05, 0.80, smoothstep(30.0, 90.0, eye_distance));
	mud = mix(mud, seepweed * (0.55 + 0.75 * patchy), red);

	// Slick here and matt there, as it has drained.
	float rough = mix(0.72, 0.38, clamp(damp + 0.55 * (n(p * 2.3 + 60.0) - 0.5) + 0.35 * (n(p * 11.0) - 0.5), 0.0, 1.0));
	rough = mix(rough, 0.85, extra.z * 0.7);
	float shine = mix(0.22, 0.46, damp);
	vec3 up = normalize(macro + vec3(tilt.x, 0.0, tilt.y));
	// The film lies level and hides the relief under it.
	float still = (n(p * 7.0 + 0.4 * swell_time * vec2(0.3, 0.1)) - 0.5) * 0.010;
	vec3 flat_up = normalize(mix(macro, vec3(0.0, 1.0, 0.0), 0.7) + vec3(still, 0.0, still));
	vec3 world_n = normalize(mix(up, flat_up, film));
	// Through the film the mud shows, dark and clouded where silt has settled.
	// deeper pools hold cloudier water.
	mud *= mix(1.0, 0.50 + 0.42 * patchy + clamp(m0 * 9.0, -0.16, 0.16), film);
	mud = mix(mud, wet_mud * vec3(1.02, 0.99, 0.93), film * smoothstep(0.01, 0.12, deep) * 0.75);
	rough = mix(rough, 0.035 + clamp(px * 0.5, 0.0, 0.16), film);
	shine = mix(shine, 0.5, film);

	// Wet at the water's edge: smooth gloss and a dark toe that dries up the
	// bank instead of a band cut along the shore.
	mud *= 1.0 - 0.14 * wet_base * (1.0 - land);
	rough = mix(rough, min(rough, wet_gloss), wet_base * 0.85);
	shine = mix(shine, 0.5, wet_base);
	if (swash > 0.0) {
		vec2 last = swash_last(p, swell_time);
		float now = swash_rest + swash * swash_height(p, swell_time);
		float top = swash_rest + swash * last.x;
		float run = (1.0 - smoothstep(top - 0.003, top + 0.003, wp.y)) * smoothstep(now - 0.002, now + 0.004, wp.y) * exp(-last.y / SWASH_DRY);
		mud *= 1.0 - 0.16 * run;
		rough = mix(rough, 0.07, run);
	}

	if (land > 0.0) {
		float turf = smoothstep(28.6, 30.4, p.y + (n(p * 1.1) - 0.5) * 2.0);
		vec3 stones = texture(gravel_albedo, p * 0.8).rgb;
		stones = mix(vec3(dot(stones, vec3(0.3, 0.59, 0.11))), stones, 0.25) * vec3(0.46, 0.47, 0.50) * (0.45 + 0.9 * n(p * 6.0)) * (0.7 + 0.6 * n(p * 0.9));
		vec3 grass = texture(turf_albedo, p * 0.22).rgb;
		float grey = dot(grass, vec3(0.3, 0.59, 0.11));
		grass = mix(grass, grey * vec3(1.28, 1.16, 0.80), 0.70 + 0.25 * patchy) * (0.7 + 0.5 * n(p * 0.23));
		mud = mix(mud, mix(stones, grass, turf), land);
		vec3 nm = mix(texture(gravel_normal, p * 0.8).rgb, texture(turf_normal, p * 0.22).rgb, turf) * 2.0 - 1.0;
		world_n = normalize(mix(world_n, normalize(macro + vec3(nm.x, 0.0, nm.y) * 0.8), land));
		rough = mix(rough, 0.95, land);
		shine = mix(shine, 0.12, land);
	}

	// Under plants, round posts and against a hull it is dark and damp.
	float under = textureLod(stands, (p - RUNS_AT) / RUNS_SPAN, clamp(log2(max(px / 0.2, 1.0)), 0.0, 5.0)).r;
	mud *= 1.0 - 0.62 * under;
	rough = mix(rough, 0.62, under * 0.6);
	rough = mix(rough, 1.0, drowned);
	shine *= 1.0 - drowned;
	world_n = normalize(mix(world_n, vec3(0.0, 1.0, 0.0), 0.55 * drowned));
	ALBEDO = mud;
	ROUGHNESS = rough;
	SPECULAR = shine;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	AO = (1.0 - 0.35 * hole) * (1.0 - 0.5 * under);

	// The low sun on wet mud, from the sun as it is painted: the lamp that
	// casts the shadows stands higher than an evening sun does.
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 hv = normalize(v + sun_to);
	float a2 = pow(clamp(rough + 0.05, 0.05, 1.0), 4.0);
	float nh = max(dot(world_n, hv), 0.0);
	float lobe = a2 / (3.1416 * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0));
	float fresnel = 0.02 + 0.98 * pow(1.0 - max(dot(v, hv), 0.0), 5.0);
	float seen = max(dot(world_n, sun_to), 0.0) / max(4.0 * max(dot(world_n, v), 0.08) * max(dot(world_n, sun_to), 0.08), 0.02);
	// A runnel's shaded wall is lit by the open sky over it and by the bright
	// mud across from it, which the ambient light alone leaves out.
	EMISSION = mud * sky_fill * (0.35 + 0.65 * steep) * (1.0 - 0.8 * hole) * (1.0 - film) * (1.0 - land);
	EMISSION += sun_glint * min(lobe * fresnel * seen, 14.0) * (1.0 - land) * (1.0 - 0.8 * marsh) * (1.0 - drowned) * (1.0 - 0.7 * under);
}
