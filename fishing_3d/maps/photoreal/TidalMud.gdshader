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
uniform vec3 wet_mud : source_color = vec3(0.315, 0.305, 0.290);
uniform vec3 dry_mud : source_color = vec3(0.575, 0.555, 0.520);
uniform vec3 diatoms : source_color = vec3(0.400, 0.345, 0.245);
uniform vec3 seepweed : source_color = vec3(0.330, 0.135, 0.130);
// Toward the evening sun as the sky paints it, and its light on wet mud.
uniform vec3 sun_to = vec3(0.2, 0.17, -0.96);
uniform vec3 sun_glint = vec3(0.0);
uniform vec3 sky_fill = vec3(0.0);
uniform float night_wet = 0.0;
uniform vec3 sky_horizon = vec3(0.80, 0.50, 0.30);
uniform vec3 sky_zenith = vec3(0.25, 0.33, 0.55);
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
// Baked horizontal distance to the standing wall stones' feet (make_wall.py
// write_dist_map / TidalMud.WEIR_DIST): r=0 under or at a stone, 1 at 8 cm
// away, world-aligned over 21 m round Weir.SITE. Fallen stones use the
// per-slot shade decals in TidalWeir instead.
uniform sampler2D weir_dist : hint_default_white, filter_linear, repeat_disable;
const vec2 WEIR_DIST_AT = vec2(2.5, -20.5);
const float WEIR_DIST_SPAN = 21.0;
vec2 weir_dist_uv(vec2 p) { return (p - WEIR_DIST_AT) / WEIR_DIST_SPAN; }
// Fine branching rills and footprints for the flats round the sluice (TidalShape.rills_made).
uniform sampler2D rills_map : hint_default_black, filter_linear_mipmap, repeat_disable;
// Continuous pool level field, metres, 10 cm cells (TidalShape pools_made).
uniform sampler2D pool_map : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D ground_map : hint_default_black, filter_linear, repeat_disable;
// Smooth base-height gradient (TidalShape.flat_n_made), one tap for the macro normal.
uniform sampler2D flat_n_map : hint_default_black, filter_linear_mipmap, repeat_disable;
// 0 the terrain, 0.75 the patch under the eye, 1 to 4 the meshes round the eye, 5 the flats far out.
instance uniform float part = 0.0;
// How far the tide has lowered the whole flat (metres): the drawn meshes
// move down with the ground, so heights relative to the water plane (y=0)
// are the shaped height less this.
uniform float tide_rise = 0.0;
// How far the hour has gone from evening to broad day (0 dusk .. 1 day): by
// day the open sky is bright, so wet faces keep their sky reflection only as
// the view rakes across them (TidalFlat._tell).
uniform float day_k = 0.0;
uniform float gcap_day = 1.4;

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
	// The far-field mix has no weight in the inner square or past the dike.
	if (t == 0.0 || p.y >= 21.5) return y;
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

// A close mesh of 1.25 cm cells holds the runnel lip at 0.30; the 4 cm ring
// beyond it uses 0.17 so its lips are not smeared across whole triangles.
float lay(vec2 p) {
	// Past z=30 the dike is at least 1 m; all mud terms together are <0.56 m.
	// Creek/rill cuts and the weir are out of support here, so max() selects this.
	if (p.y >= 30.0) return smoothstep(22.0, 30.0, p.y) * DIKE_TOP - smoothstep(38.0, 44.0, p.y) * (DIKE_TOP - 1.0);
	if (part > 4.5) return far_height(p);
	return tidal_height(p, 0.30);
}

// The broad lumps the nearest meshes carry themselves.
// Along the water's line the mud is broken small, so the water ends on it in
// a sharp line that never runs straight.
float lumps(vec2 p, float y) {
	// Only the broad lumps go into the mesh; the finer wrinkles are left to
	// the pixel normal, or the 3-5 cm mesh grid turns them into sawtooth.
	return (n(p * 0.55 + vec2(21.0, 3.0)) - 0.5) * 0.032 + (n(p * 1.27 + vec2(5.0, 62.0)) - 0.5) * 0.024;
}

// Flow-made rills and pools baked for the flats (x rill depth / 0.20 m,
// y pool level ((m + 0.12) / 0.60), z pool mask). The height (depth) is read
// with a smooth bicubic B-spline so thin rills never stair-step.
const vec2 RILL_AT = vec2(-52.0, -46.0);
const vec2 RILL_SPAN = vec2(104.0, 78.0);
const vec2 RILL_TEX = vec2(2080.0, 1560.0);
vec2 rill_uv(vec2 p) {
	return (p - RILL_AT) / RILL_SPAN;
}
float rill_lod(float px) {
	return clamp(log2(max(px * 20.0, 1e-4)), 0.0, 6.0);
}
float rill_at(vec2 p, float px) {
	vec2 uv = rill_uv(p);
	if (uv.x < 0.004 || uv.y < 0.004 || uv.x > 0.996 || uv.y > 0.996) return 0.0;
	float lod = rill_lod(px);
	vec2 tc = uv * RILL_TEX - 0.5;
	vec2 b = floor(tc);
	vec2 f = tc - b;
	vec4 wx = vec4((1.0 - f.x) * (1.0 - f.x) * (1.0 - f.x), 3.0 * f.x * f.x * f.x - 6.0 * f.x * f.x + 4.0, -3.0 * f.x * f.x * f.x + 3.0 * f.x * f.x + 3.0 * f.x + 1.0, f.x * f.x * f.x) / 6.0;
	vec4 wy = vec4((1.0 - f.y) * (1.0 - f.y) * (1.0 - f.y), 3.0 * f.y * f.y * f.y - 6.0 * f.y * f.y + 4.0, -3.0 * f.y * f.y * f.y + 3.0 * f.y * f.y + 3.0 * f.y + 1.0, f.y * f.y * f.y) / 6.0;
	float sx0 = wx.x + wx.y, sx1 = wx.z + wx.w;
	float sy0 = wy.x + wy.y, sy1 = wy.z + wy.w;
	float qx0 = b.x - 1.0 + wx.y / max(sx0, 1e-5);
	float qx1 = b.x + 1.0 + wx.w / max(sx1, 1e-5);
	float qy0 = b.y - 1.0 + wy.y / max(sy0, 1e-5);
	float qy1 = b.y + 1.0 + wy.w / max(sy1, 1e-5);
	vec2 c00 = clamp((vec2(qx0, qy0) + 0.5) / RILL_TEX, vec2(0.001), vec2(0.999));
	vec2 c01 = clamp((vec2(qx0, qy1) + 0.5) / RILL_TEX, vec2(0.001), vec2(0.999));
	vec2 c10 = clamp((vec2(qx1, qy0) + 0.5) / RILL_TEX, vec2(0.001), vec2(0.999));
	vec2 c11 = clamp((vec2(qx1, qy1) + 0.5) / RILL_TEX, vec2(0.001), vec2(0.999));
	float sum = sx0 * sy0 * textureLod(rills_map, c00, lod).r + sx0 * sy1 * textureLod(rills_map, c01, lod).r
		+ sx1 * sy0 * textureLod(rills_map, c10, lod).r + sx1 * sy1 * textureLod(rills_map, c11, lod).r;
	float edge = smoothstep(0.0, 0.05, min(min(uv.x, uv.y), min(1.0 - uv.x, 1.0 - uv.y)));
	return max(sum, 0.0) * 0.20 * edge;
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
	float bitten = r * (0.80 + 0.45 * n(at / per / max(r, 0.001) * 0.9 + c * 7.0));
	float across = length(at) / per;
	return vec3(1.0 - smoothstep(bitten * 0.62, bitten * 1.12, across), across - bitten, r);
}

// A heap of crab pellets: crumbs of mud rolled and dropped by the burrows, 3 to
// 7 mm across, round and a little flattened on top.
float pellet_layer(vec2 p, float per, float heap, float seed) {
	vec2 q = p * per;
	vec2 c = floor(q);
	// Each cell rolls its own chance of holding a pellet, and the pellet
	// wanders well off the cell centre: no rows of beads on a grid.
	if (h(c + seed) > heap * (0.50 + 0.50 * h(c + seed + 41.0))) return 0.0;
	vec2 at = fract(q) - 0.5 - (vec2(h(c + seed + 3.0), h(c + seed + 11.0)) - 0.5) * 0.40;
	float rad = mix(0.20, 0.36, h(c + seed + 23.0));
	float qn = length(at) / rad;
	if (qn >= 1.0) return 0.0;
	return sqrt(1.0 - qn * qn) * (rad / per) * (0.55 + 0.45 * h(c + seed + 5.0));
}

// Ripple marks an inch or two high, a few centimetres apart, in patches. They
// show only within a pace or two of the eye; farther away they would only
// shimmer into a grid of dots on the water film.
float ripples(vec2 p, float y, float slope, float px) {
	float fade = 1.0 - smoothstep(0.0012, 0.0030, px);
	if (fade <= 0.0) return 0.0;
	float rippled = smoothstep(0.34, 0.72, n(p * 0.19 + 50.0)) * (1.0 - slope) * smoothstep(0.06, 0.20, y);
	if (rippled <= 0.0) return 0.0;
	vec2 bent = p + (vec2(n(p * 0.9 + 3.0), n(p * 0.9 + 63.0)) - 0.5) * 0.9 + (vec2(n(p * 2.4), n(p * 2.4 + 21.0)) - 0.5) * 0.09;
	// Each patch lies at its own angle and spacing, so no comb of straight lines
	// marches across the mud.
	float ang = (n(p * 0.27 + 14.0) - 0.5) * 2.2;
	vec2 dir = vec2(cos(0.42 + ang), sin(0.42 + ang));
	float ph = dot(bent, dir) * (74.0 + 44.0 * n(p * 0.31 + 3.0)) + n(p * 0.35 + 3.0) * 30.0;
	float crest = 0.5 + 0.5 * sin(ph);
	return (crest * crest - 0.4) * 0.0032 * rippled * mix(0.45, 1.0, n(p * 1.9 + 12.0)) * fade;
}

// Clods and small mud banks 14 to 55 cm across, thrown up in patches and on
// the banks: the roughness between the broad lumps and the fine grain, so the
// mud stays broken from a pace out to where the scan's own grain mips away.
// f1..f3 fade each octave (by pixel footprint in the fragment, by cell size
// in the mesh).
float clods(vec2 p, float slope, float f1, float f2, float f3) {
	if (f1 <= 0.001) return 0.0;
	float patch = smoothstep(0.30, 0.72, n(p * 0.78 + vec2(23.0, 7.0)));
	float rough = max(patch, 0.50 * slope);
	vec2 q = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p;
	float h = (n(p * 1.85 + vec2(11.0, 4.0)) - 0.5) * 0.032 * f1;
	if (f2 > 0.001) h += (n(q * 3.7 + vec2(3.0, 29.0)) - 0.5) * 0.020 * f2;
	if (f3 > 0.001) h += (n(mat2(vec2(0.45, 0.89), vec2(-0.89, 0.45)) * p * 7.3 + vec2(17.0, 5.0)) - 0.5) * 0.010 * f3;
	return h * rough;
}

// What the ebb and the crabs write on the mud, metres up or down.
// slope: 0 flat .. 1 bank.
float relief(vec2 p, float y, float slope, float px, out float soft_h) {
	float r = lumps(p, y) + ripples(p, y, slope, px);
	r += clods(p, slope, 1.0 - smoothstep(0.020, 0.060, px), 1.0 - smoothstep(0.011, 0.032, px), 1.0 - smoothstep(0.006, 0.017, px));
	float fine = 1.0 - smoothstep(0.005, 0.024, px);
	if (fine > 0.0) {
		// Torn and slumped on the banks, smooth and rough by turns elsewhere.
		float coarse = smoothstep(0.35, 0.75, n(p * 0.7 + 33.0));
		// Each octave turned against the last, so none lines up with a grid,
		// and each fades out before its wavelength comes down to a few pixels.
		vec2 q = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p;
		r += (n(q * 8.3 + n(p * 3.0) * 1.7) - 0.5) * mix(0.002, 0.009, max(coarse, slope)) * (1.0 - smoothstep(0.009, 0.024, px));
		if (px < 0.0115) {
			r += (n(mat2(vec2(0.45, 0.89), vec2(-0.89, 0.45)) * p * 18.0 + n(q * 7.0) * 1.9) - 0.5) * mix(0.0004, 0.0032, max(coarse, slope)) * (1.0 - smoothstep(0.0045, 0.0115, px));
		}
	}
	soft_h = r;
	return r;
}

// And what lies on it that only shows close by: burrows, the pellets thrown
// out of them, bits of shell. `extra`: x a hole, y broken shell, z spoil.
float closeup(vec2 p, float y, float slope, float px, out vec3 extra) {
	// Scattered shader burrows and pellets read as stickers; the readable
	// clusters are real MultiMesh groups in TidalNear instead.
	extra = vec3(0.0);
	return 0.0;
}

float land_near(float z) { return smoothstep(21.6, 22.9, z); }

// The scan has no seamless wrap and its same broad blotch repeats every tile,
// so it is read as hex tiling: a triangular lattice whose corners take three
// copies of the scan turned 60 degrees apart, each slid by its own offset.
// Every copy gets the ground's own pixel footprint as its gradient, never the
// wrapped coordinate's, so turning it never changes its mip level and leaves
// no seam along the tile edge. Returns the colour and writes the normal,
// turned back into the ground's own x/z axes.
const float HEX_H = 0.8660254;
const mat2 HEX_TURN = mat2(vec2(0.891, 0.454), vec2(-0.454, 0.891));
vec3 hex_scan(int k, vec2 q, vec2 dqx, vec2 dqy) {
	float th = float(k) * 1.0471976 + 0.35;
	float c = cos(th), s = sin(th);
	mat2 R = mat2(vec2(c, s), vec2(-s, c));
	vec2 off = k == 0 ? vec2(0.0) : (k == 1 ? vec2(0.37, 0.19) : vec2(0.71, 0.63));
	vec2 u = R * q + off;
	return textureGrad(mud_albedo, u, R * dqx, R * dqy).rgb;
}

// Low irregular mud humps inside the pools: break a flat sheet into shallow
// pans and bars (no regular stripes or grid).
float pool_undulation(vec2 p) {
	// Leave the rills (deep R) untouched so the creek's branches stay joined.
	vec2 uv = clamp((p - RILL_AT) / RILL_SPAN, vec2(0.0), vec2(1.0));
	float rd = textureLod(rills_map, uv, 0.0).r * 0.20;
	float broad = smoothstep(0.018, 0.045, textureLod(rills_map, uv, 4.0).r * 0.20);
	float rw = max(1.0 - smoothstep(0.010, 0.035, rd), broad);
	float a = n(p * vec2(0.57, 0.61) + vec2(17.0, 4.0));
	float b = n(p * vec2(1.43, 1.27) + vec2(3.0, 29.0));
	float c = n(p * vec2(2.85, 2.41) + vec2(41.0, 11.0));
	// Low irregular mud bars: only lower the sheet, never flood the banks.
	float bar = smoothstep(0.26, 0.64, a * 0.62 + b * 0.28 + c * 0.10);
	return -bar * 0.34 * rw;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	edge_d = tidal_shore(wp.xz);
	form = vec3(0.0, 1.0, 0.0);
	bare = wp.y;
	if (part > 0.5) {
		float y = lay(wp.xz);
		bare = y;
		float wd = tidal_shore(wp.xz);
		float wfade = smoothstep(0.0, 0.28, wd);
		float wwob = (n(wp.xz * 0.7 + vec2(3.0, 5.0)) - 0.5) * 0.45 * wfade * (1.0 - smoothstep(0.28, 0.40, wd));
		float wpad = 1.0 - smoothstep(WEIR_SPILL_IN, WEIR_SPILL_OUT, length(wp.xz - WEIR_AT));
		float weir_pack = weir_packed(wp.xz) * max(smoothstep(0.0, 0.28, wd + wwob), wpad);
		if (part < 4.5) {
			float e = part < 1.5 ? 0.03 : (part < 2.5 ? 0.06 : 0.14);
			form = normalize(vec3(y - lay(wp.xz + vec2(e, 0.0)), e, y - lay(wp.xz + vec2(0.0, e))));
			vec2 off = abs(wp.xz - eye_at);
			// Cells are about 1.5 cm: only the broad lumps go into the
			// ground mesh; ripples, rills, holes and grain are drawn per
			// pixel, or the mesh itself would kink and its normals stipple.
			if (part < 2.5) y += lumps(wp.xz, bare) * (1.0 - weir_pack);
			// Drained rills are cut into the nearest meshes as real hollows, at
			// the same depth the baked rill map gives their colour and normal;
			// beyond a few paces the normal and colour carry them.
			if (part < 1.5) {
				vec2 ruv = (wp.xz - RILL_AT) / RILL_SPAN;
				if (ruv.x > 0.004 && ruv.y > 0.004 && ruv.x < 0.996 && ruv.y < 0.996) {
					float rd = textureLod(rills_map, ruv, 0.0).r * 0.20;
					float redge = smoothstep(0.0, 0.05, min(min(ruv.x, ruv.y), min(1.0 - ruv.x, 1.0 - ruv.y)));
					y -= min(rd * redge * 0.72, 0.10) * (1.0 - weir_pack);
				}
			}
			bool weir_patch = part > 0.55 && part < 0.65;
			float reach = weir_patch ? 1.0e5 : (part < 0.9 ? close_reach : part < 1.5 ? reaches.x : (part < 2.5 ? reaches.y : (part < 3.5 ? reaches.z : reaches.w)));
			if (max(off.x, off.y) > reach - 0.02) y -= 0.06;
			else {
				// Standing water is flat: the mesh is filled up to it. Left to its bed,
				// a runnel's steep sides showed as facets and the creek's own surface
				// came up through the deep ones in pale scraps.
				vec2 at = (wp.xz - RILL_AT) / RILL_SPAN;
				vec2 in_by = min(wp.xz - RILL_AT, RILL_AT + RILL_SPAN - wp.xz);
				if (min(in_by.x, in_by.y) > 4.0 && !weir_patch) {
					float stands_at = textureLod(pool_map, at, 0.0).r + pool_undulation(wp.xz);
					// Fill only up to the pool level itself; a fixed floor would
					// raise the whole shore into a lip above the creek sheet.
					y = mix(y, max(y, stands_at), smoothstep(0.5, 1.5, edge_d));
				}
			}
		}
		float wy = y - tide_rise;
		VERTEX.y = wy - MODEL_MATRIX[3].y;
		wp.y = wy;
		NORMAL = form;
	}
	marsh = tidal_marsh(wp.xz, edge_d);
}

void fragment() {
	bool mirrored = CAMERA_POSITION_WORLD.y < mirror_level;
	if (mirrored && wp.y < mirror_level) discard;
	// The weir's fine footing patch replaces every moving ring round the site,
	// in the mirror view too, so no two ground meshes fight for the same depth.
	bool weir_patch = part > 0.55 && part < 0.65;
	float weir_here = weir_packed(wp.xz);
	if (weir_here > 0.002) { if (!weir_patch) discard; }
	else if (weir_patch) discard;
	vec2 p = wp.xz;
	// Contact shadow at the weir stones' feet: only the fixed footing patch
	// draws there; 1 at a stone, fading to exactly 0 at 8 cm away.
	float weir_foot = 0.0;
	if (part > 0.55 && part < 0.65) {
		float wr = texture(weir_dist, weir_dist_uv(p)).r;
		weir_foot = smoothstep(0.0, 1.0, 1.0 - wr);
	}
	vec2 off = abs(p - eye_at);
	float away = max(off.x, off.y);
	if (!mirrored) {
		// The coarser mesh leaves a hole where a finer one lies; each finer mesh
		// meets it at the same edge so overlapping cells never fight for depth.
		if (part < 0.5 && away < reaches.w - 0.14) discard;
		if (part > 3.5 && part < 4.5 && away < reaches.z - 0.14) discard;
		if (part > 2.5 && part < 3.5 && away < reaches.y - 0.14) discard;
		if (part > 1.5 && part < 2.5 && away < reaches.x - 0.14) discard;
		if (part > 0.9 && part < 1.5 && away < close_reach - 0.14) discard;
	}
	if (part > 4.5 && max(abs(p.x), abs(p.y)) < 119.95) discard;
	if (part > 4.5 && part < 5.5 && p.y > 20.0 && p.y < 48.0) discard; // The dike's own strip.
	float px = max(length(fwidth(p)), 0.0004);
	float eye_distance = distance(wp, CAMERA_POSITION_WORLD);

	float y0 = lay(p) - tide_rise;
	// The weir pool's shallow wet fringe: mud just above the waterline stays
	// dark and damp over a hand's breadth, so the water does not end on a
	// crisp rim but fades into wet mud.
	float weir_pool_wet = 0.0;
	// The three lobes can shift the radius by no more than 0.37 m.
	if (distance(p, WEIR_POOL) < WEIR_POOL_OUT + 2.10 && y0 < 0.22) {
		float wpq = weir_pool_q(p);
		if (wpq < WEIR_POOL_OUT + 1.7) {
			float rim = 1.0 - smoothstep(WEIR_POOL_OUT - 0.35, WEIR_POOL_OUT + 1.7, wpq);
			weir_pool_wet = rim * (1.0 - smoothstep(0.030, 0.22, y0));
		}
	}
	vec2 weir_wc = weir_crescent(p);
	if (weir_wc.x > 0.0) weir_pool_wet = max(weir_pool_wet, smoothstep(0.0, 0.20, weir_wc.x) * (1.0 - smoothstep(0.030, 0.28, y0)));
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	// Broad normal from the smooth base ground (no runnel cut): the cut's thin
	// lips are finer than a pixel far off and stitched into dotted highlights.
	vec2 jx = dFdx(p), jy = dFdy(p);
	float jac = jx.x * jy.y - jx.y * jy.x;
	vec2 m_grad = vec2(0.0);
	vec2 nuv = (p - RILL_AT) / RILL_SPAN;
	if (nuv.x > 0.004 && nuv.y > 0.004 && nuv.x < 0.996 && nuv.y < 0.996) {
		vec2 ng = texture(flat_n_map, nuv).rg * 4.0 - 2.0;
		m_grad = vec2(ng.x, ng.y);
	}
	vec3 macro = normalize(vec3(-m_grad.x, 1.0, -m_grad.y));
	macro = normalize(mix(macro, vec3(0.0, 1.0, 0.0), smoothstep(0.4, 3.0, px)));
	float d = edge_d;
	float slope = smoothstep(0.02, 0.14, 1.0 - macro.y);
	vec3 extra;
	float e = clamp(px * 0.8, 0.0025, 0.08);
	float soft_h;
	float m0 = relief(p, y0, slope, px, soft_h);
	// Worked out once: the slope of the broad relief is read off the
	// neighbouring pixels instead of working each one out twice more.
	float small = closeup(p, y0, slope, px, extra);
	// Mid-distance grain: 2 to 5 cm crumbs of mud, in a small height that the
	// normal reads and in the albedo below, so the ground keeps the near grain
	// between the scan's mip fade and the clods, fading before a wavelength
	// turns into dots.
	float mid_h1 = 0.0;
	if (px < 0.015) mid_h1 = (n(p * 21.0 + vec2(9.0, 2.0)) - 0.5) * (1.0 - smoothstep(0.006, 0.015, px));
	float mid_h2 = 0.0;
	if (px < 0.008) mid_h2 = (n(mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p * 44.0 + vec2(3.0, 17.0)) - 0.5) * (1.0 - smoothstep(0.003, 0.008, px));
	if (mid_h1 != 0.0) small += mid_h1 * 0.0018;
	if (mid_h2 != 0.0) small += mid_h2 * 0.0009;
	// Within six metres of the eye: tiny wavelets 1 to 3 cm apart, loose
	// 3 to 8 mm mud grains, and hairline cracks where the skin is drying.
	float cam_near = 1.0 - smoothstep(4.2, 6.0, eye_distance);
	float n_grain = 0.0, n_crack = 0.0;
	if (cam_near > 0.0) {
		vec2 bq = p + (vec2(n(p * 0.9 + 3.0), n(p * 0.9 + 63.0)) - 0.5) * 0.35;
		float rmask = smoothstep(0.38, 0.78, n(p * 0.62 + 9.0)) * (1.0 - slope);
		float w1 = sin(dot(bq, vec2(0.83, 0.56)) * 250.0 + n(p * 1.3) * 13.0);
		float w2 = sin(dot(bq, vec2(-0.45, 0.89)) * 360.0 + n(p * 2.1 + 5.0) * 11.0);
		float n_wave = 0.0;
		if (px < 0.0085) {
			float gq = n(p * 92.0 + vec2(3.0, 7.0)) * 0.55 + n(mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p * 168.0 + 11.0) * 0.45;
			n_grain = smoothstep(0.57, 0.76, gq) * cam_near * (1.0 - smoothstep(0.0035, 0.0085, px));
		}
		if (px < 0.0070) {
			float cq = abs(n(p * 4.7 + vec2(31.0, 7.0)) - 0.5) + abs(n(p * 12.5 + vec2(3.0, 17.0)) - 0.5) * 0.32;
			// Hairline cracks come in broken patches, not a comb of parallel slivers.
			float crack_patch = smoothstep(0.30, 0.64, n(p * 1.13 + vec2(71.0, 5.0))) * (0.55 + 0.45 * n(p * 3.7 + 19.0));
			n_crack = (1.0 - smoothstep(0.010, 0.034, cq)) * crack_patch * cam_near * (1.0 - smoothstep(0.0030, 0.0070, px));
		}
		small += n_wave;
	}
	float hole = extra.x;
	float rill_raw = rill_at(p, px);
	// A rill narrower than 2.5 cells of the mesh drawing it is never carved
	// into the ground: it keeps only colour, wetness and a soft normal.
	float w_est = clamp(0.15 + 14.7 * (rill_raw - 0.06), 0.15, 1.40);
	float depth_soft = smoothstep(2.4 * max(px, 0.02), 3.4 * max(px, 0.02), w_est);
	float rill = rill_raw * depth_soft;
	float re = clamp(px * 2.5, 0.04, 0.35);
	float rgx = (rill_at(p + vec2(re, 0.0), px) - rill_raw) / re;
	float rgz = (rill_at(p + vec2(0.0, re), px) - rill_raw) / re;
	vec2 rgrad = clamp(vec2(rgx, rgz) * mix(0.15, 0.38, depth_soft), vec2(-.20), vec2(.20));
	float rill_w = smoothstep(0.020, 0.110, rill_raw);
	m0 -= rill * 0.36;
	float mh = soft_h + small;
	vec2 rise = vec2(dFdx(mh), dFdy(mh));
	vec2 tilt = vec2(0.0);
	if (abs(jac) > 1e-12) tilt = -clamp(vec2(jy.y * rise.x - jx.y * rise.y, jx.x * rise.y - jy.x * rise.x) / jac, vec2(-1.4), vec2(1.4));
	// The scan on a triangular lattice (hex tiling): three copies turned apart
	// read with the ground's own footprint. Close by the tiles are smaller so
	// the grain stays sharp.
	float sc = mix(1.0, 3.0, 1.0 - smoothstep(14.0, 36.0, eye_distance));
	float sf = 0.62 * sc;
	vec2 hq = HEX_TURN * (p * sf);
	vec2 hdx = HEX_TURN * (dFdx(p) * sf), hdy = HEX_TURN * (dFdy(p) * sf);
	// Position in the triangular lattice: n = hq.y / h, m = hq.x - n / 2.
	float hn = hq.y / HEX_H;
	float hm = hq.x - 0.5 * hn;
	float hi = floor(hn), hj = floor(hm);
	float hx = hm - hj, hy = hn - hi;
	// Barycentric weights inside the lattice triangle (the corners A=(0,0),
	// B=(1,0), C=(0,1) or B, C and D=(1,1)). Squared so each corner's copy
	// holds its own over more of the triangle while staying continuous.
	float w0, w1, w2;
	if (hx + hy < 1.0) { w0 = 1.0 - hx - hy; w1 = hx; w2 = hy; }
	else { w0 = hx + hy - 1.0; w1 = 1.0 - hy; w2 = 1.0 - hx; }
	w0 *= w0; w1 *= w1; w2 *= w2;
	float wsum = 1.0 / max(w0 + w1 + w2, 1e-5);
	w0 *= wsum; w1 *= wsum; w2 *= wsum;
	// Corner colour c = (m + 2n) mod 3: every triangle meets all three copies.
	int c0 = int(mod(hj + 2.0 * hi, 3.0));
	vec3 scan_c = hex_scan(c0, hq, hdx, hdy) * w0
		+ hex_scan(int(mod(float(c0 + 1), 3.0)), hq, hdx, hdy) * w1
		+ hex_scan(int(mod(float(c0 + 2), 3.0)), hq, hdx, hdy) * w2;
	// The normal map has no broad blotch or wrap seam that reads: one read
	// keeps it sharp at the same cost the two lays took before.
	vec2 scan_n = textureGrad(mud_normal, p * sf, dFdx(p) * sf, dFdy(p) * sf).rg * 2.0 - 1.0;
	float scan = 1.0;
	float crumb = mix(0.28, 0.82, smoothstep(0.32, 0.74, n(p * 1.5 + 33.0) + 0.30 * slope));
	// Only steep faces (35 degrees and up) leave the xz projection: there the
	// grain is mixed from the three world axes (top xz, x-facing zy, z-facing
	// xy), never from a screen-derivative tangent. Gentle ground keeps p as is.
	vec3 face_n = cross(dFdx(wp), dFdy(wp));
	float face_l = length(face_n);
	face_n = face_l > 1e-8 ? face_n / face_l : vec3(0.0, 1.0, 0.0);
	if (face_n.y < 0.0) face_n = -face_n;
	float steep_face = smoothstep(0.8192, 0.78, face_n.y);
	if (steep_face > 0.001) {
		vec3 tw = pow(abs(face_n), vec3(4.0));
		tw /= max(tw.x + tw.y + tw.z, 1e-4);
		vec2 qx = wp.zy * 0.62 * sc;
		vec2 qz = wp.xy * 0.62 * sc;
		vec3 tri_c = scan_c * tw.y + texture(mud_albedo, qx).rgb * tw.x + texture(mud_albedo, qz).rgb * tw.z;
		vec2 nx = texture(mud_normal, qx).rg * 2.0 - 1.0;
		vec2 nz = texture(mud_normal, qz).rg * 2.0 - 1.0;
		// Side planes have no z/x tangent here: keep the World x/z tilt parts.
		vec2 tri_n = scan_n * tw.y + vec2(0.0, -nx.x) * tw.x + vec2(nz.x, 0.0) * tw.z;
		scan_c = mix(scan_c, tri_c, steep_face);
		scan_n = mix(scan_n, tri_n, steep_face);
	}
	tilt += scan_n * vec2(1.0, -1.0) * crumb * scan;
	float grit = dot(scan_c, vec3(0.3, 0.59, 0.11)) / 0.10;
	grit = mix(1.0, grit, scan);

	// How much water still lies about: most by the creek and in the pans of
	// the flat, little on the high ground. Wetness follows height smoothly so
	// the grey dry crowns pass by degrees into dark damp mud and then water.
	float pan = n(p * 0.11 + 21.0);
	float drained = smoothstep(0.60, 1.45, y0 + (pan - 0.5) * 0.24) * (0.60 + 0.40 * smoothstep(-20.0, 12.0, p.y));	float soaked = clamp(1.05 - 1.00 * drained, 0.0, 1.0);
	// Pools lie dead level, at the height their lowest rim lets them, and only
	// in the flat's hollows: a tilt holds no sheet of water. The ground under
	// the film is read from the broad surface, so one pool keeps one height.
	// Continuous level field, bilinearly read at the same 10 cm cells it was
	// baked on; no painted edges or masks.
	vec2 puv = clamp((p - RILL_AT) / RILL_SPAN, vec2(0.0), vec2(1.0));
	float level = texture(pool_map, puv).r;
	float ground = texture(ground_map, puv).r;
	float pfbm = (n(p * 1.9 + vec2(7.0, 3.0)) - 0.5) * 0.007 + (n(p * 5.1 + vec2(2.0, 11.0)) - 0.5) * 0.003;
	vec2 wrel = p - RILL_AT;
	float wedge = min(min(wrel.x, RILL_SPAN.x - wrel.x), min(wrel.y, RILL_SPAN.y - wrel.y));
	float efade = smoothstep(0.0, 4.0, wedge);
	float base_pd = (mix(ground - 0.06, level, efade) - ground);
	// Bars only matter where there is water (or its wet rim) to break up;
	// dry mud never raises pdepth, so skip the noise there.
	float bar = base_pd > -0.012 ? pool_undulation(p) : 0.0;
	float pdepth = base_pd + bar + pfbm * efade;
	float wind = smoothstep(0.52, 0.76, n(p * 0.42 + 11.0) * 0.62 + n(p * 1.35 + 5.0) * 0.38);
	float night_k = 1.0 - 0.7 * night_wet;
	// Soft, wandering waterline: depth noise keeps shallow rims from cutting
	// crisp paper shapes or a hairline along the mud.
	float w_wob = (n(p * 2.3 + 19.0) - 0.5) * 0.016 + (n(p * 5.1 + 2.0) - 0.5) * 0.007;
	float wband = smoothstep(mix(-0.032, -0.060, night_wet), mix(0.014, 0.020, night_wet), pdepth + w_wob); // shallow wet rim below the waterline
	// 0-6 cm: the mud shows -> 0%; the mirror grows in over 2-6 cm. At night the
	// film starts shallower and softer, so the pans blend into the wet mud.
	float wfilm = smoothstep(mix(0.022, 0.006, night_wet), mix(0.076, 0.060, night_wet), pdepth + w_wob * 0.8);
	float refl_k = smoothstep(mix(0.030, -0.040, night_wet), mix(0.080, 0.070, night_wet), pdepth);
	float velev = clamp(dot(v, vec3(0.0, 1.0, 0.0)), 0.0, 1.0);
	float fres_film = 0.02 + 0.98 * pow(1.0 - velev, 5.0);
	fres_film = min(fres_film, mix(1.0, 0.25, smoothstep(0.35, 0.423, velev)));
	// Burrow mouths inside water are filled by the water.
	hole *= 1.0 - smoothstep(-0.004, 0.002, pdepth);
	float drowned = 1.0 - smoothstep(-0.008, 0.004, y0);
	// (A runnel's bed may lie below the creek's level and still hold its own water.)
	drowned *= 1.0 - wband * smoothstep(0.5, 1.5, edge_d);
	float film = wband * (1.0 - drowned);
	float film_alpha = film;
	float wet_pool = wband * (1.0 - smoothstep(-0.002, 0.002, pdepth));
	// Gravel under the riprap, turf over the dike and the reclaimed land.
	float land = smoothstep(22.2, 23.5, p.y + (n(p * 1.9) - 0.5) * 1.4);
	// The last tide left a wet margin up the bank: dark at the water and drying
	// by degrees over a hand to a forearm of mud, not a line drawn round the shore.
	float shore_aa = clamp(px * 0.7, 0.006, 0.06);
	float shore_wet;
	if (night_wet > 0.5) {
		float jag_w = (n(p * 0.61 + vec2(13.0, 7.0)) - 0.5) * 0.28 + (n(p * 1.45 + vec2(3.0, 11.0)) - 0.5) * 0.10;
		float shore_dj = edge_d + jag_w + (n(p * 3.1 + vec2(7.0, 19.0)) - 0.5) * 0.07;
		float band_w = 0.30 + 0.50 * (n(p * 0.37 + 31.0) * 0.62 + n(p * 1.1 + vec2(5.0, 17.0)) * 0.38);
		shore_wet = (1.0 - smoothstep(band_w + 0.12 - shore_aa, band_w + 0.12 + shore_aa, shore_dj)) * smoothstep(0.02, 0.14, shore_dj) * (1.0 - land_near(p.y));
		shore_wet *= 1.0 - 0.30 * smoothstep(0.015, 0.050, px);
	} else {
		float shore_up = y0 + 0.060 * (n(p * 1.5 + 9.0) - 0.5) - wet_level;
		float shore_band = 0.08 + 0.50 * n(p * 0.37 + 31.0);
		shore_wet = (1.0 - smoothstep(shore_band - shore_aa, shore_band + shore_aa, shore_up)) * (1.0 - land_near(p.y));
		shore_wet *= 1.0 - 0.35 * smoothstep(0.015, 0.050, px);
	}
	// Under the riprap at the dike's foot the mud lies wet.
	float foot = smoothstep(21.35, 21.95, p.y) * (1.0 - smoothstep(22.25, 22.95, p.y));
	float wet_base = max(max(shore_wet, 0.85 * foot), 0.70 * wet_pool);

	float patchy = n(p * 0.31 + 4.0) * 0.65 + n(p * 1.23) * 0.35;
	float dry_skin = smoothstep(0.42, 0.84, n(p * 0.42 + 91.0) * 0.65 + n(p * 1.7 + 17.0) * 0.35 + 2.2 * clamp(m0, -0.02, 0.02) + 0.08 * drained);
	float damp = clamp(soaked + 0.26 * (patchy - 0.5) + mix(0.50 * wet_pool, 0.46 * wband, night_wet) + 0.24 * smoothstep(0.0, 0.012, rill_raw), 0.0, 1.0);
	damp = max(damp, wet_base);
	damp = mix(damp, damp * 0.52, dry_skin * (1.0 - rain_wet) * smoothstep(0.18, 0.65, y0));
	damp = max(damp, 0.95 * weir_pool_wet);
	vec3 mud = mix(dry_mud * 1.08, wet_mud * 0.96, clamp(0.05 + 0.95 * damp, 0.0, 1.0));
	mud *= (0.88 + 0.26 * patchy) * mix(1.0, clamp(grit, 0.42, 1.75), 0.45 + 0.30 * crumb);
	mud = mix(mud, diatoms * (0.75 + 0.4 * patchy), 0.14 * smoothstep(0.52, 0.72, n(p * 0.17 + 80.0)) * (1.0 - film));
	// Damp sheets are a low uneven sheen, not a smooth plastic film: their edge
	// is wide, and the scan's grain and normal stay readable through them.
	float wet_sheet = smoothstep(0.39, 0.81, n(p * 0.075 + 13.0) * 0.62 + n(p * 0.22 + 5.0) * 0.38) * (1.0 - land);
	float sheet_var = clamp(0.78 + 0.34 * n(p * 1.9 + 3.0) + 0.14 * (clamp(grit, 0.45, 1.6) - 1.0), 0.55, 1.25);
	mud = mix(mud, mud * mix(0.90, 0.70, sheet_var), wet_sheet * 0.50);
	// Fine albedo grain that stays sharp past the scan's mip fade, so damp
	// flats and shallow beds between the lumps never turn into smooth ribbons.
	// (Each octave gives way before it drops under a few pixels, or the grain
	// would turn into a sparkle of aliased dots at middle distance.)
	float fine_grain = 1.0;
	if (px < 0.038) fine_grain += 0.22 * (n(p * 17.0 + 31.0) - 0.5) * (1.0 - smoothstep(0.014, 0.038, px));
	if (px < 0.018) fine_grain += 0.14 * (n(p * 43.0 + 7.0) - 0.5) * (1.0 - smoothstep(0.007, 0.018, px));
	if (px < 0.008) fine_grain += 0.06 * (n(p * 97.0 + 13.0) - 0.5) * (1.0 - smoothstep(0.003, 0.008, px));
	mud *= fine_grain;
	if (mid_h1 != 0.0 || mid_h2 != 0.0) mud *= 1.0 + 0.30 * mid_h1 + 0.20 * mid_h2;
	// Crests dry first and pale; hollows keep the dark.
	mud *= 1.0 + clamp(m0 * 16.0, -0.22, 0.20) * (1.0 - smoothstep(0.02, 0.10, px));
	// Freshly torn mud on a bank's face is greyer, in faint beds as it was laid.
	float steep = smoothstep(0.03, 0.18, 1.0 - macro.y);
	float beds = n(vec2(y0 * 34.0, p.x * 0.7 + p.y * 0.2) + 3.0);
	mud = mix(mud, wet_mud * (0.80 + 0.45 * beds) * (0.8 + 0.4 * patchy), 0.10 * steep);
	// Pellet heaps dry paler; a burrow is dark inside, its rim pale and pressed.
	mud *= 1.0 - 0.30 * n_crack * dry_skin * (1.0 - film);
	mud = mix(mud, dry_mud * 1.10, 0.10 * n_grain * (1.0 - film));
	mud = mix(mud, dry_mud * 0.80, 0.06 * n_grain * (1.0 - film) * (0.4 + 0.6 * (1.0 - damp)));
	mud = mix(mud, dry_mud * (0.80 + 0.30 * n(p * 61.0)), 0.09 * extra.z * (1.0 - film));
	mud = mix(mud, mud * 0.18, hole);
	// Gullies deeper than 5 cm hold a thin ribbon of water over the middle
	// half of their bed; their walls are wet slumped mud, no raised pale rim.
	float rill_water = 0.0; // rill water now comes from the depth field alone
	mud = mix(mud, wet_mud * 0.45, 0.50 * wet_pool * (1.0 - film));
	mud *= 1.0 - 0.18 * rill_w * (1.0 - film);
	// Wet runnel beds deepen the mud and keep its grain; never a flat pour of
	// one colour across the whole channel.
	float rill_var = 0.78 + 0.44 * clamp(grit, 0.45, 1.5) + 0.16 * sheet_var;
	mud = mix(mud, wet_mud * 0.70 * rill_var, 0.42 * rill_w * (1.0 - film));
	// Under and between the seepweed, and the whole patch from far away.
	float red = marsh * mix(0.05, 0.80, smoothstep(30.0, 90.0, eye_distance));
	mud = mix(mud, seepweed * (0.55 + 0.75 * patchy), red);

	// Slick in the water and where it has just drained; matt and pale dry.
	vec3 water_dark = vec3(0.012, 0.015, 0.020);
	// The stones' feet lie in their own contact shadow: dark, matt mud that
	// keeps little sky reflection. The baked distance ends it at 8 cm.
	float weir_refl = 1.0 - 0.88 * weir_foot;
	// Pool depth zones: -20..0 mm dark wet rim; 0..6 mm wet mud; 6..25 mm
	// shallow water showing the mud; 40 mm and deeper a mirror.
	vec3 base_mud = mud;
	// The bed is the same mud, seen wet through silty water: darker by degrees
	// with depth and blotched with algae, never a black hole when looked down on.
	if (wband != 0.0) {
		float organ = smoothstep(0.34, 0.66, n(p * 1.1 + 31.0) * 0.62 + n(p * 3.1 + 3.0) * 0.38);
		float sunk = 1.0 - exp(-max(pdepth, 0.0) / 0.075);
		vec3 pool_mud = base_mud * mix(0.96, 0.55, sunk);
		pool_mud *= mix(vec3(1.0), vec3(0.72, 0.72, 0.62), organ * smoothstep(0.015, 0.048, pdepth));
		// 1-3 cm: hold the shallow bed dark so the mud still reads through the rim.
		pool_mud *= mix(1.0, 0.84, smoothstep(0.010, 0.030, pdepth) * (1.0 - smoothstep(0.055, 0.095, pdepth)));
		mud = mix(mud, pool_mud, wband * 0.40);
	}
	// Wet ground keeps the scan's grain contrast: dark damp mud would otherwise
	// read as a flat pour of one colour, especially between relief lumps.
	float wetg = max(wband, smoothstep(0.55, 0.90, damp));
	mud *= mix(1.0, clamp(0.56 + 0.66 * clamp(grit, 0.45, 1.65), 0.70, 1.80), wetg);
	float rough = mix(0.90, 0.72, clamp(damp + 0.20 * (n(p * 2.3 + 60.0) - 0.5), 0.0, 1.0));
	rough = mix(rough, 0.85, extra.z * 0.7);
	float shine = mix(0.04, 0.12, damp);
	vec3 up = normalize(macro + vec3(tilt.x + rgrad.x, 0.0, tilt.y + rgrad.y) * (1.0 - 0.10 * wet_sheet - 0.06 * wfilm));
	// Pools lie dead level; shallow water keeps the mud showing through.
	float still = (n(p * 5.0 + 0.4 * swell_time * vec2(0.3, 0.1)) - 0.5) * 0.003;
	// Reflection contributes only with a nonzero pool or moon-sheen weight.
	// Keep the wave field for night water-normal blending even in its absence.
	float moon_refl_weight = clamp(0.50 * wet_sheet + 0.46 * wband + 0.34 * wet_base + 0.14 * wfilm, 0.0, 0.90);
	bool sky_refl_needed = land != 1.0 && drowned != 1.0 &&
		((wband != 0.0 && refl_k != 0.0) || (night_wet != 0.0 && moon_refl_weight != 0.0));
	vec2 wv = vec2(0.0);
	vec2 wslope = vec2(0.0);
	if (sky_refl_needed || (night_wet > 0.5 && wfilm != 0.0)) {
		vec2 drift_w = vec2(swell_time * 0.045, swell_time * 0.03);
		vec2 wa = p * mat2(vec2(0.82, 0.57), vec2(-0.57, 0.82));
		wv = vec2(n(wa * vec2(3.1, 7.3) + drift_w * 5.0), n(p * vec2(6.1, 3.7) - drift_w * 6.0 + 31.0)) - 0.5;
		if (px < 0.05) {
			wv += 0.6 * (vec2(n(p * 13.0 + drift_w * 14.0 + 5.0), n(wa * 15.0 - drift_w * 12.0 + 47.0)) - 0.5) * (1.0 - smoothstep(0.012, 0.05, px));
		}
		wv *= 1.5 * mix(0.35, 1.0, smoothstep(0.30, 0.66, n(p * 0.55 + 71.0)));
		wslope = wv * mix(mix(0.012, 0.030, wind), mix(0.024, 0.055, wind) * 1.35, night_wet) * clamp(pdepth / 0.020, 0.0, 1.0);
	}
	vec3 flat_up;
	vec3 world_n;
	if (night_wet > 0.5) {
		flat_up = normalize(vec3(-wslope.x + still, 1.0, -wslope.y + still * 0.6));
		world_n = normalize(mix(up, flat_up, wfilm * 0.85));
	} else {
		flat_up = normalize(vec3(still, 1.0, still * 0.6));
		world_n = normalize(mix(up, flat_up, wfilm * 0.10));
	}
	float look_flat = clamp(dot(v, flat_up), 0.0, 1.0);
	// A damp sheet lowers roughness by degrees and keeps its local variation:
	// damp patches, scan grain and lumps still read instead of one gloss level.
	float sheet_rough = clamp(rough * (1.0 - 0.38 * wet_sheet) * mix(1.0, 0.72, sheet_var - 0.8), 0.22, 0.9);
	rough = mix(rough, mix(sheet_rough, mix(sheet_rough, 0.58, 0.8), night_wet), wet_sheet * (1.0 - wband) * 0.78);
	float sheet_shine = clamp(shine * 0.72 + mix(0.20, 0.045, night_wet) * sheet_var, 0.10, 0.5);
	shine = mix(shine, sheet_shine, wet_sheet * (1.0 - wband) * 0.68);
	rough = mix(rough, mix(0.38, 0.65, night_wet), rill_water * (1.0 - wband));
	shine = mix(shine, mix(0.16, 0.10, night_wet), rill_water * (1.0 - wband) * 0.65);
	mud = mix(mud, water_dark, rill_water * (1.0 - wband) * 0.72);
	rough = mix(rough, clamp(mix(rough, 0.78, 0.45) * (0.90 + 0.20 * sheet_var), 0.45, 0.92), rill_w * (1.0 - wband) * 0.65);
	shine = mix(shine, clamp(0.08 * sheet_var, 0.03, 0.14), rill_w * (1.0 - wband) * 0.55);
	// Wet zones from pool depth: wet mud rough .35; shallow turning to mirror .03.
	// At night the pans keep a real water sheen (rough .46, shine .18-.20), so
	// the moon and the night sky lie on them without turning them white plates.
	rough = mix(rough, clamp(mix(rough, mix(0.80, 0.46, night_wet), 0.36) * mix(1.0, 0.86, night_wet) * (0.90 + 0.20 * sheet_var), mix(0.42, 0.28, night_wet), 0.95), wband * 0.85);
	shine = mix(shine, clamp(mix(shine + 0.025, mix(0.08, 0.18, night_wet), night_wet) * (0.85 + 0.22 * sheet_var), 0.02, mix(0.17, 0.26, night_wet)), wband * 0.70);
	float film_rough = clamp(mix(0.32, 0.42, night_wet) * (0.84 + 0.30 * sheet_var), mix(0.16, 0.12, night_wet), 0.92);
	rough = mix(rough, film_rough, wfilm);
	shine = mix(shine, clamp(mix(0.16, 0.20, night_wet) * sheet_var, 0.03, mix(0.26, 0.34, night_wet)), wfilm);
	rough = mix(rough, clamp(mix(rough, 0.66, 0.30) * sheet_var, 0.12, 0.9), wfilm * wind * 0.5);
	shine = mix(shine, mix(0.20, 0.08, night_wet) * sheet_var, wfilm * wind * 0.4);
	// Thin wet edges far off sparkle into dots; floor their roughness.
	float alias_w = smoothstep(0.008, 0.030, px);
	float wet_any = clamp(rill_w + wet_base + wet_pool + wet_sheet, 0.0, 1.0);
	rough = mix(rough, max(rough, 0.55), alias_w * wet_any);
	vec3 water_sky_d = (sky_fill * 1.25 + sun_glint * 0.012) * vec3(0.55, 0.68, 0.90);
	// At night the sheet shows a dim grey-blue sky rather than a bright blue plate.
	vec3 water_sky = mix(water_sky_d, vec3(dot(water_sky_d, vec3(0.3, 0.59, 0.11))) * vec3(0.84, 0.94, 1.08) * 0.28, night_wet);
	// Quiet wavelets shake the sky reflection; only the 1-3 m wind patches
	// turn the mirror rough. At night the wavelets are stronger and the pool
	// normal follows them.
	vec3 low_sky = vec3(0.0);
	vec3 sky_refl = vec3(0.0);
	if (sky_refl_needed) {
		vec3 rdir;
		float sky_up;
		if (night_wet > 0.5) {
			rdir = reflect(-v, flat_up);
			rdir = normalize(rdir + vec3(wv.x, wv.y * 0.55, 0.0) * mix(0.03, 0.08, wind) * clamp(pdepth / 0.020, 0.0, 1.0));
			sky_up = smoothstep(0.02, 0.36, clamp(rdir.y, 0.0, 1.0));
		} else {
			vec3 wn = normalize(vec3(-wslope.x, 1.0, -wslope.y));
			rdir = reflect(-v, wn);
			sky_up = smoothstep(0.02, 0.42, clamp(rdir.y, 0.0, 1.0));
			rdir = normalize(rdir + vec3(wv.x, wv.y * 0.55, 0.0) * mix(0.06, 0.16, wind) * clamp(pdepth / 0.020, 0.0, 1.0));
			sky_up = smoothstep(0.02, 0.36, clamp(rdir.y, 0.0, 1.0));
		}
		// The sky is bright only on the sun's side: water looked across toward the
		// other quarter gives back its dusk, blue-grey and half as light.
		float sunward = 0.5 + 0.5 * dot(normalize(rdir.xz + vec2(1e-5)), normalize(sun_to.xz + vec2(1e-5)));
		low_sky = mix(sky_horizon * vec3(0.50, 0.55, 0.68), sky_horizon * 1.05, smoothstep(0.45, 1.0, sunward));
		vec3 sky_refl_d = mix(low_sky, sky_zenith * 0.65, sky_up) * 0.75;
		// Night pools hold a faint cool sky, with less blue than the day's dusk.
		sky_refl = mix(sky_refl_d, vec3(dot(sky_refl_d, vec3(0.3, 0.59, 0.11))) * vec3(0.82, 0.92, 1.08) * 0.55, night_wet * 0.85);
		// Thin water over mud is never a clean mirror: scum, algal film and the bed
		// itself take the shine off in patches, most toward the edges.
		float dull = smoothstep(0.40, 0.66, n(p * 0.80 + 17.0) * 0.55 + n(p * vec2(2.3, 3.4) + 41.0) * 0.30 + n(p * 9.0) * 0.15);
		if (night_wet > 0.5) {
			sky_refl *= mix(1.0, 0.58, dull * (1.0 - 0.45 * smoothstep(0.03, 0.12, pdepth)));
			sky_refl *= 0.80 + 0.36 * smoothstep(0.34, 0.74, n(p * 0.85 + 13.0) * 0.62 + n(p * 2.6 + 5.0) * 0.38);
		} else {
			sky_refl *= mix(1.0, 0.62, dull * (1.0 - 0.45 * smoothstep(0.03, 0.12, pdepth)));
		}
	}
	// Wet at the water's edge: the dark toe dries up the bank by degrees, matt
	// and soft, without a polished line shining along the shore. Its width
	// varies along the bank.
	mud *= 1.0 - mix(0.20 * wet_base, 0.38 * max(shore_wet, 0.85 * foot) + 0.24 * wet_pool, night_wet) * (1.0 - land);
	rough = mix(rough, mix(0.34, 0.58, night_wet), wet_base * 0.65);
	shine = mix(shine, mix(0.46, 0.20, night_wet) * night_k, wet_base * 0.75);
	// By day the open sky is bright: wet faces give its blue-grey back only as
	// the view rakes across them; looked down on, they keep their own colour.
	float day_graze = smoothstep(0.42, 0.92, 1.0 - clamp(v.y, 0.0, 1.0));
	shine *= mix(1.0, mix(0.28, 1.0, day_graze), day_k * clamp(wet_base + wet_sheet + wband + wfilm + 0.6 * rill_w, 0.0, 1.0));
	if (swash > 0.0) {
		vec2 last = swash_last(p, swell_time);
		float now = swash_rest + swash * swash_height(p, swell_time);
		float top = swash_rest + swash * last.x;
		float run = (1.0 - smoothstep(top - 0.003, top + 0.003, y0)) * smoothstep(now - 0.002, now + 0.004, y0) * exp(-last.y / SWASH_DRY);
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
	world_n = normalize(mix(world_n, vec3(0.0, 1.0, 0.0), 0.06 * drowned));
	// Night: dry and wet mud share one cool grey; only damp and grain differ a little.
	float night_l = dot(mud, vec3(0.3, 0.59, 0.11));
	float night_tex = clamp(night_l / 0.11, 0.55, 1.35);
	vec3 night_alb = vec3(0.048, 0.056, 0.070) * mix(1.06, 0.88, clamp(damp, 0.0, 1.0));
	mud = mix(mud, night_alb, night_wet * 0.86 * (1.0 - land));
	// Contact shadow at the stones' feet, last so it overrides pool/rim sheen too.
	mud *= 1.0 - 0.62 * weir_foot;
	rough = mix(rough, max(rough, 0.82), weir_foot * 0.70);
	shine *= 1.0 - 0.65 * weir_foot;
	// Wet fringe round the weir pool: dark, damp mud with a low sheen.
	mud *= 1.0 - 0.48 * weir_pool_wet;
	rough = mix(rough, min(rough, 0.52), weir_pool_wet * 0.72);
	shine = mix(shine, max(shine, 0.14), weir_pool_wet * 0.50);
	ALBEDO = mud;
	ROUGHNESS = rough;
	SPECULAR = shine;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	AO = (1.0 - 0.58 * hole) * (1.0 - 0.5 * under) * (1.0 - 0.55 * weir_foot);

	// The low sun on wet mud, from the sun as it is painted: the lamp that
	// casts the shadows stands higher than an evening sun does.
	vec3 hv = normalize(v + sun_to);
	float a2 = pow(clamp(rough + 0.05, 0.05, 1.0), 4.0);
	float nh = max(dot(world_n, hv), 0.0);
	float lobe = a2 / (3.1416 * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0));
	float fresnel = 0.02 + 0.98 * pow(1.0 - max(dot(v, hv), 0.0), 5.0);
	float seen = max(dot(world_n, sun_to), 0.0) / max(4.0 * max(dot(world_n, v), 0.08) * max(dot(world_n, sun_to), 0.08), 0.02);
	// A runnel's shaded wall is lit by the open sky over it and by the bright
	// mud across from it, which the ambient light alone leaves out.
	float nwet = night_wet * clamp(wet_base + wet_sheet, 0.0, 1.0);
	// Looked down on, a pool shows its bed, lit by the same sky as the mud round
	// it; only aslant does the mirror take that away.
	float fres_world = 0.02 + 0.98 * pow(1.0 - clamp(dot(v, world_n), 0.0, 1.0), 5.0);
	float mirrored_k = smoothstep(0.03, 0.30, fres_world);
	// Day sky light only; the night's shared ground light is added below instead
	// of the dry-mud 3.2x boost that turned the open flat into a snowfield.
	EMISSION = mud * sky_fill * (0.35 + 0.65 * steep) * (1.0 - 0.8 * hole) * mix(1.0 - 0.55 * wband * mirrored_k, 1.0 - 0.45 * wband * refl_k * mirrored_k, night_wet) * (1.0 + 2.2 * night_wet * (1.0 - nwet)) * (1.0 - 0.95 * nwet) * (1.0 - land) * (1.0 - night_wet) * (1.0 - 0.35 * weir_foot);
	float n_mid = mix(0.72, 1.22, night_tex) * (0.86 + 0.28 * patchy);
	vec3 night_e = vec3(0.0029, 0.0035, 0.0045) * n_mid;
	night_e *= (1.0 - 0.30 * wet_sheet) * (1.0 - 0.55 * wband) * (1.0 - 0.8 * hole) * (1.0 - 0.45 * under) * (1.0 - 0.35 * drowned) * (1.0 - 0.65 * weir_foot);
	EMISSION += night_e * night_wet * (1.0 - land);
	// Weak moon/sky sheen on damp and shallow-wet mud; dry crowns stay dark.
	EMISSION += mix(sky_refl, low_sky * 0.60, 0.40) * (0.12 + 0.72 * fres_world) * moon_refl_weight * night_wet * mix(1.0, 1.2, night_wet) * (1.0 - 0.55 * wfilm) * (0.62 + 0.38 * clamp(grit, 0.45, 1.5)) * (1.0 - land) * (1.0 - drowned) * weir_refl;
	// Shallow pools show the bed looking down; the sky mirror strengthens as
	// the view flattens toward grazing. At night even a looked-down pan keeps a
	// faint floor of reflected sky, so the water reads in the dark.
	float pool_graze = mix(0.85, 1.14, smoothstep(0.35, 0.90, 1.0 - look_flat));
	EMISSION += sky_refl * max(fres_world, 0.045 * night_wet * smoothstep(0.012, 0.045, pdepth)) * refl_k * wband * pool_graze * mix(0.22, 1.0, smoothstep(mix(0.030, 0.018, night_wet), mix(0.075, 0.050, night_wet), pdepth)) * (0.78 + 0.22 * clamp(grit, 0.45, 1.5)) * mix(1.0, 1.2, night_wet) * (1.0 - land) * (1.0 - drowned) * weir_refl;
	EMISSION += water_sky * (0.018 + 0.11 * fres_film) * (0.55 + 0.45 * clamp(grit, 0.45, 1.6)) * wet_sheet * 0.55 * night_k * (1.0 - wband) * (1.0 - land) * (1.0 - drowned) * weir_refl;
	EMISSION += water_sky * fres_film * rill_water * 0.11 * (1.0 - wband) * (1.0 - land) * (1.0 - drowned) * weir_refl;
	vec3 glint = sun_glint * min(lobe * fresnel * seen, 6.0) * (0.26 + 0.74 * clamp(grit, 0.45, 1.5)) * (1.0 - land) * (1.0 - 0.8 * marsh) * (1.0 - drowned) * (1.0 - 0.7 * under) * (1.0 - 0.8 * weir_foot) * (1.0 - wband * mix(0.45, 0.95, max(mirrored_k, wfilm))) * mix(1.0, night_k, 0.7);
	// r39 keeps only the r37 day ceiling on the blown wet sand (no boost):
	// the brightest glint crests are held to the r37 p99 (soft cap 1.4).
	float gl = max(max(glint.r, glint.g), glint.b);
	float gcap = mix(24.0, gcap_day, day_k);
	glint *= gcap / (gl + gcap);
	EMISSION += glint;
}
