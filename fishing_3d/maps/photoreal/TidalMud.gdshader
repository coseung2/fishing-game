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
// Fine branching rills and footprints for the flats round the sluice (TidalShape.rills_made).
uniform sampler2D rills_map : hint_default_black, filter_linear_mipmap, repeat_disable;
// Continuous pool level field, metres, 10 cm cells (TidalShape pools_made).
uniform sampler2D pool_map : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D ground_map : hint_default_black, filter_linear, repeat_disable;
// Smooth base-height gradient (TidalShape.flat_n_made), one tap for the macro normal.
uniform sampler2D flat_n_map : hint_default_black, filter_linear_mipmap, repeat_disable;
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

// A close mesh of 1.25 cm cells holds the runnel lip at 0.30; the 4 cm ring
// beyond it uses 0.17 so its lips are not smeared across whole triangles.
float lay(vec2 p) {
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
	float fade = 1.0 - smoothstep(0.0038, 0.0085, px);
	if (fade <= 0.0) return 0.0;
	float rippled = smoothstep(0.30, 0.68, n(p * 0.19 + 50.0)) * (1.0 - slope) * smoothstep(0.055, 0.18, y);
	vec2 bent = p + (vec2(n(p * 0.9 + 3.0), n(p * 0.9 + 63.0)) - 0.5) * 0.9 + (vec2(n(p * 2.4), n(p * 2.4 + 21.0)) - 0.5) * 0.09;
	// Each patch lies at its own angle and spacing, so no comb of straight lines
	// marches across the mud.
	float ang = (n(p * 0.27 + 14.0) - 0.5) * 2.2;
	vec2 dir = vec2(cos(0.42 + ang), sin(0.42 + ang));
	float ph = dot(bent, dir) * (74.0 + 44.0 * n(p * 0.31 + 3.0)) + n(p * 0.35 + 3.0) * 30.0;
	float crest = 0.5 + 0.5 * sin(ph);
	// A slower train of 12-20 cm swells lies under the small 5-8 cm marks.
	float long_patch = smoothstep(0.36, 0.70, n(p * 0.14 + 73.0) * 0.60 + n(p * 0.55 + 11.0) * 0.40) * (1.0 - slope) * smoothstep(0.055, 0.18, y);
	float ang2 = (n(p * 0.23 + 61.0) - 0.5) * 2.0;
	vec2 dir2 = vec2(cos(0.82 + ang2), sin(0.82 + ang2));
	float ph2 = dot(bent, dir2) * (36.0 + 16.0 * n(p * 0.29 + 19.0)) + n(p * 0.41 + 7.0) * 17.0;
	float crest2 = 0.5 + 0.5 * sin(ph2);
	float r = (crest * crest - 0.4) * 0.0042 * rippled + (crest2 * crest2 - 0.4) * 0.0058 * long_patch;
	return r * mix(0.55, 1.0, n(p * 1.9 + 12.0)) * fade;
}

// What the ebb and the crabs write on the mud, metres up or down.
// slope: 0 flat .. 1 bank.
float relief(vec2 p, float y, float slope, float px, out float soft_h) {
	float r = lumps(p, y) + ripples(p, y, slope, px);
	float fine = 1.0 - smoothstep(0.010, 0.040, px);
	if (fine > 0.0) {
		// Torn and slumped on the banks, smooth and rough by turns elsewhere.
		float coarse = smoothstep(0.35, 0.75, n(p * 0.7 + 33.0));
		// Each octave turned against the last, so none lines up with a grid.
		vec2 q = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p;
		r += (n(q * 8.3 + n(p * 3.0) * 1.7) - 0.5) * mix(0.002, 0.009, max(coarse, slope)) * fine;
		r += (n(mat2(vec2(0.45, 0.89), vec2(-0.89, 0.45)) * p * 18.0 + n(q * 7.0) * 1.9) - 0.5) * mix(0.0004, 0.0032, max(coarse, slope)) * fine;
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

float cap(vec2 p, vec2 a, vec2 b, float r) {
	vec2 ab = b - a;
	float h = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
	return 1.0 - smoothstep(r * 0.60, r, length(p - a - ab * h));
}

// A three-toed wader footprint about 4 cm long, in local metres.
float bird_print(vec2 m) {
	float p = cap(m, vec2(0.0, 0.0), vec2(0.0, 0.002), 0.0048);
	p = max(p, cap(m, vec2(0.0, 0.0), vec2(-0.0075, 0.016), 0.0032));
	p = max(p, cap(m, vec2(0.0, 0.0), vec2(0.0, 0.021), 0.0032));
	p = max(p, cap(m, vec2(0.0, 0.0), vec2(0.0075, 0.016), 0.0032));
	return p;
}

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
			// Cells are about 1.5 cm: only the broad lumps go into the
			// ground mesh; ripples, rills, holes and grain are drawn per
			// pixel, or the mesh itself would kink and its normals stipple.
			if (part < 2.5) y += lumps(wp.xz, bare);
			// Each mesh tucks its rim under the next one out.
			float reach = part < 0.9 ? close_reach : part < 1.5 ? reaches.x : (part < 2.5 ? reaches.y : (part < 3.5 ? reaches.z : reaches.w));
			if (max(off.x, off.y) > reach - 0.02) y -= 0.06;
			else {
				// Standing water is flat: the mesh is filled up to it. Left to its bed,
				// a runnel's steep sides showed as facets and the creek's own surface
				// came up through the deep ones in pale scraps.
				vec2 at = (wp.xz - RILL_AT) / RILL_SPAN;
				vec2 in_by = min(wp.xz - RILL_AT, RILL_AT + RILL_SPAN - wp.xz);
				if (min(in_by.x, in_by.y) > 4.0) {
					float stands_at = textureLod(pool_map, at, 0.0).r + pool_undulation(wp.xz);
					// Fill only up to the pool level itself; a fixed floor would
					// raise the whole shore into a lip above the creek sheet.
					y = mix(y, max(y, stands_at), smoothstep(0.5, 1.5, edge_d));
				}
			}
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

	float rill_raw = rill_at(p, px);
	float y0 = lay(p);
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
	// The real ground normal carries the runnel and rill banks the base slope
	// map leaves out; blend it in where the fine rings can resolve them.
	vec3 gnorm = normalize(form);
	vec3 base_n = normalize(mix(macro, gnorm, 1.0 - smoothstep(18.0, 48.0, eye_distance)));
	float d = edge_d;
	float slope = smoothstep(0.02, 0.14, 1.0 - gnorm.y);
	float side_w = smoothstep(0.16, 0.58, 1.0 - abs(base_n.y));
	vec3 extra;
	float e = clamp(px * 0.8, 0.0025, 0.08);
	float soft_h;
	float m0 = relief(p, y0, slope, px, soft_h);
	// Worked out once: the slope of the broad relief is read off the
	// neighbouring pixels instead of working each one out twice more.
	float small = closeup(p, y0, slope, px, extra);
	// Within six metres of the eye: tiny wavelets 1 to 3 cm apart, loose
	// 3 to 8 mm mud grains, and hairline cracks where the skin is drying.
	float cam_near = 1.0 - smoothstep(3.4, 5.2, eye_distance);
	float n_grain = 0.0, n_crack = 0.0;
	float print_dark = 0.0, worm_light = 0.0;
	if (cam_near > 0.0) {
		vec2 bq = p + (vec2(n(p * 0.9 + 3.0), n(p * 0.9 + 63.0)) - 0.5) * 0.35;
		float rmask = smoothstep(0.38, 0.78, n(p * 0.62 + 9.0)) * (1.0 - slope);
		float w1 = sin(dot(bq, vec2(0.83, 0.56)) * 250.0 + n(p * 1.3) * 13.0);
		float w2 = sin(dot(bq, vec2(-0.45, 0.89)) * 360.0 + n(p * 2.1 + 5.0) * 11.0);
		float n_wave = 0.0;
		float gq = n(p * 92.0 + vec2(3.0, 7.0)) * 0.55 + n(mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p * 168.0 + 11.0) * 0.45;
		n_grain = smoothstep(0.57, 0.76, gq) * cam_near * (1.0 - smoothstep(0.0035, 0.0085, px)) * (1.0 - 0.75 * side_w);
		float cq = abs(n(p * 4.7 + vec2(31.0, 7.0)) - 0.5) + abs(n(p * 12.5 + vec2(3.0, 17.0)) - 0.5) * 0.32;
		n_crack = (1.0 - smoothstep(0.010, 0.034, cq)) * cam_near * (1.0 - smoothstep(0.0030, 0.0070, px)) * (1.0 - side_w);
		small += n_wave - n_grain * 0.0012;
		// Wader prints in wandering bands and worm casts in damp patches, both
		// laid on the world grid so they sit the same from any walking place.
		float marks = cam_near * (1.0 - smoothstep(0.0042, 0.0085, px)) * (1.0 - slope);
		if (marks > 0.0) {
			float trail = smoothstep(0.44, 0.62, n(p * 0.36 + vec2(71.0, 23.0)) * 0.60 + n(p * 1.1 + vec2(5.0, 43.0)) * 0.40);
			if (trail > 0.0) {
				vec2 q = p * 3.2;
				vec2 c = floor(q);
				// Most cells carry nothing; only then work out the foot shape.
				if (h(c + vec2(59.0)) > 0.62) {
					vec2 local = fract(q) - 0.5 - (vec2(h(c + vec2(11.0)), h(c + vec2(37.0))) - 0.5) * 0.28;
					float ang = (n(p * 0.23 + 7.0) - 0.5) * 4.2;
					vec2 fw = vec2(cos(ang), sin(ang));
					vec2 lc = vec2(dot(local, vec2(-fw.y, fw.x)), dot(local, fw)) / 3.2;
					float m = bird_print(lc);
					print_dark = m * trail * marks;
					small -= m * trail * marks * 0.0014;
				}
				float wq = n(p * 5.6 + vec2(13.0, 7.0)) * 0.62 + n(p * 13.0 + vec2(3.0, 29.0)) * 0.38;
				float wline = 1.0 - smoothstep(0.012, 0.095, abs(wq - 0.5));
				float wmask = smoothstep(0.50, 0.76, n(p * 0.55 + vec2(27.0, 3.0)) * 0.60 + n(p * 1.6 + vec2(9.0, 51.0)) * 0.40);
				wmask *= smoothstep(0.34, 0.56, n(p * 2.7 + vec2(51.0, 19.0)));
				worm_light = wline * wmask * marks;
				small += worm_light * 0.0018;
			}
		}
	}
	float hole = extra.x;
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
	// Two lays of the scan, turned and scaled apart, one giving way to the
	// other; close by the tiles are smaller so the grain stays sharp. On banks
	// the scan turns onto the slope along its contour, so nothing smears up a
	// face.
	vec3 an = abs(base_n);
	vec2 tang_h = vec2(-an.z, an.x) / max(length(an.xz), 1e-3);
	vec2 tp = mix(p, vec2(dot(p, tang_h), wp.y), side_w);
	float sc = mix(1.0, 3.2, cam_near);
	vec2 pa = tp * 0.62 * sc, pb = mat2(vec2(0.53, 0.85), vec2(-0.85, 0.53)) * tp * 0.91 * sc + 0.37;
	float lay_b = smoothstep(0.42, 0.58, n(p * 0.8 + 15.0) * 0.7 + n(p * 3.7) * 0.3);
	vec2 ga = texture(mud_normal, pa).rg * 2.0 - 1.0, gb = texture(mud_normal, pb).rg * 2.0 - 1.0;
	gb = mat2(vec2(0.53, -0.85), vec2(0.85, 0.53)) * gb;
	float scan = 1.0;
	float crumb = mix(0.28, 0.82, smoothstep(0.32, 0.74, n(p * 1.5 + 33.0) + 0.30 * slope));
	tilt += mix(ga, gb, lay_b) * vec2(1.0, -1.0) * crumb * scan;
	float grit = dot(mix(texture(mud_albedo, pa).rgb, texture(mud_albedo, pb).rgb, lay_b), vec3(0.3, 0.59, 0.11)) / 0.10;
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
	float wband = smoothstep(-0.016, 0.001, pdepth); // shallow wet rim below the waterline
	// 0-6 cm: the mud shows -> 0%; the mirror grows in over 2-6 cm.
	float wfilm = smoothstep(0.020, 0.060, pdepth);
	float refl_k = smoothstep(0.030, 0.080, pdepth);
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
	float shore_up = y0 + 0.060 * (n(p * 1.5 + 9.0) - 0.5) - wet_level;
	float shore_aa = clamp(px * 0.7, 0.006, 0.06);
	float shore_band = 0.08 + 0.50 * n(p * 0.37 + 31.0);
	float shore_wet = (1.0 - smoothstep(shore_band - shore_aa, shore_band + shore_aa, shore_up)) * (1.0 - land_near(p.y));
	shore_wet *= 1.0 - 0.35 * smoothstep(0.015, 0.050, px);
	// Under the riprap at the dike's foot the mud lies wet.
	float foot = smoothstep(21.35, 21.95, p.y) * (1.0 - smoothstep(22.25, 22.95, p.y));
	float wet_base = max(max(shore_wet, 0.85 * foot), 0.70 * wet_pool);

	float patchy = n(p * 0.31 + 4.0) * 0.65 + n(p * 1.23) * 0.35;
	// A metre or three of drier pale ground against darker damp mud, broken
	// into patches all over the open flat rather than only on the crowns.
	float flat_patch = smoothstep(0.34, 0.66, n(p * 0.34 + 23.0) * 0.60 + n(p * 0.87 + 7.0) * 0.40);
	float dry_skin = smoothstep(0.42, 0.82, n(p * 0.42 + 91.0) * 0.65 + n(p * 1.7 + 17.0) * 0.35 + 2.2 * clamp(m0, -0.02, 0.02) + 0.08 * drained);
	float damp = clamp(soaked * mix(0.58, 1.0, flat_patch) + 0.22 * (patchy - 0.5) + 0.50 * wet_pool + 0.24 * smoothstep(0.0, 0.012, rill_raw), 0.0, 1.0);
	damp = max(damp, wet_base);
	damp = mix(damp, damp * 0.52, dry_skin * (1.0 - rain_wet) * smoothstep(0.10, 0.42, y0));
	vec3 mud = mix(dry_mud * 1.08, wet_mud * 0.96, clamp(0.05 + 0.95 * damp, 0.0, 1.0));
	mud *= (0.88 + 0.26 * patchy + 0.10 * (flat_patch - 0.5)) * mix(1.0, clamp(grit, 0.42, 1.75), 0.45 + 0.30 * crumb);
	// A thin brown diatom film doubles the damp-patch mottling at 5-20 cm.
	float mottle = n(p * 2.9 + vec2(11.0, 5.0)) * 0.55 + n(p * 7.1 + vec2(3.0, 9.0)) * 0.45;
	float film_mask = smoothstep(0.44, 0.74, n(p * 0.37 + 80.0) * 0.55 + n(p * 1.3 + 17.0) * 0.30 + n(p * 4.1 + 3.0) * 0.15);
	mud = mix(mud, diatoms * (0.74 + 0.34 * mottle), 0.30 * film_mask * (1.0 - film) * (0.45 + 0.55 * soaked) * (1.0 - 0.75 * slope));
	mud = mix(mud, wet_mud * 0.35, print_dark * 0.62);
	mud = mix(mud, dry_mud * 0.95, worm_light * 0.62 * (1.0 - film));
	// A quarter to a third of the flat still glistens: thin wet sheets with a
	// low rough sheen, showing the sky darkly rather than glazed white.
	float wet_sheet = smoothstep(0.51, 0.68, n(p * 0.075 + 13.0) * 0.62 + n(p * 0.22 + 5.0) * 0.38) * (1.0 - land);
	mud = mix(mud, mud * 0.55, wet_sheet * 0.92);
	// Crests dry first and pale; hollows keep the dark.
	mud *= 1.0 + clamp(m0 * 16.0, -0.22, 0.20) * (1.0 - smoothstep(0.02, 0.10, px));
	// Freshly torn mud on a bank's face is greyer, in faint beds as it was laid.
	float steep = smoothstep(0.03, 0.18, 1.0 - gnorm.y);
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
	mud *= 1.0 - 0.22 * rill_w * (1.0 - film);
	mud = mix(mud, wet_mud * 0.55, 0.48 * rill_w * (1.0 - film));
	// Under and between the seepweed, and the whole patch from far away.
	float red = marsh * mix(0.05, 0.80, smoothstep(30.0, 90.0, eye_distance));
	mud = mix(mud, seepweed * (0.55 + 0.75 * patchy), red);

	// Slick in the water and where it has just drained; matt and pale dry.
	vec3 water_dark = vec3(0.012, 0.015, 0.020);
	// Pool depth zones: -20..0 mm dark wet rim; 0..6 mm wet mud; 6..25 mm
	// shallow water showing the mud; 40 mm and deeper a mirror.
	vec3 base_mud = mud;
	// The bed is the same mud, seen wet through silty water: darker by degrees
	// with depth and blotched with algae, never a black hole when looked down on.
	float organ = smoothstep(0.34, 0.66, n(p * 1.1 + 31.0) * 0.62 + n(p * 3.1 + 3.0) * 0.38);
	float sunk = 1.0 - exp(-max(pdepth, 0.0) / 0.075);
	vec3 pool_mud = base_mud * mix(0.95, 0.36, sunk);
	pool_mud *= mix(vec3(1.0), vec3(0.66, 0.66, 0.56), organ * smoothstep(0.015, 0.048, pdepth));
	pool_mud *= mix(1.0, 0.80, smoothstep(0.010, 0.030, pdepth) * (1.0 - smoothstep(0.055, 0.095, pdepth)));
	mud = mix(mud, pool_mud, wband);
	float rough = mix(0.86, 0.42, clamp(damp + 0.20 * (n(p * 2.3 + 60.0) - 0.5), 0.0, 1.0));
	rough = mix(rough, 0.85, extra.z * 0.7);
	float shine = mix(0.08, 0.34, damp);
	vec3 up = normalize(base_n + vec3(tilt.x + rgrad.x, 0.0, tilt.y + rgrad.y));
	// Pools lie dead level; shallow water keeps the mud showing through.
	float still = (n(p * 5.0 + 0.4 * swell_time * vec2(0.3, 0.1)) - 0.5) * 0.003;
	vec3 flat_up = normalize(vec3(still, 1.0, still * 0.6));
	vec3 world_n = normalize(mix(up, flat_up, wfilm));
	float ws_r = mix(0.30, 0.15, n(p * 0.41 + 7.0));
	rough = mix(rough, mix(ws_r, 0.70, night_wet), wet_sheet * (1.0 - wband) * 0.92);
	shine = mix(shine, mix(0.55, 0.13, night_wet), wet_sheet * (1.0 - wband) * 0.80);
	rough = mix(rough, 0.38, rill_water * (1.0 - wband));
	shine = mix(shine, 0.16, rill_water * (1.0 - wband) * 0.65);
	mud = mix(mud, water_dark, rill_water * (1.0 - wband) * 0.72);
	rough = mix(rough, 0.66, rill_w * (1.0 - wband));
	shine = mix(shine, 0.20, rill_w * (1.0 - wband) * 0.6);
	// Wet zones from pool depth: wet mud rough .35; shallow turning to mirror .03.
	// After dark a wet rim or sheet is matt, only keeping the sky's faint blue.
	rough = mix(rough, mix(0.35, 0.42, night_wet), wband);
	shine = mix(shine, mix(0.38, 0.22, night_wet), wband);
	rough = mix(rough, 0.03, wfilm);
	shine = mix(shine, 0.32, wfilm);
	rough = mix(rough, 0.22, wfilm * wind);
	shine = mix(shine, 0.24, wfilm * wind);
	// At night a pool keeps its faint blue sky rather than mirroring the moon
	// as a broad white sheet.
	rough = mix(rough, 0.58, night_wet * wfilm);
	shine = mix(shine, 0.04, night_wet * wfilm);
	// Thin wet edges far off sparkle into dots; floor their roughness.
	float alias_w = smoothstep(0.008, 0.030, px);
	float wet_any = clamp(rill_w + wet_base + wet_pool + wet_sheet, 0.0, 1.0);
	rough = mix(rough, max(rough, 0.55), alias_w * wet_any);
	vec3 water_sky = (sky_fill * 1.25 + sun_glint * 0.012) * vec3(0.55, 0.68, 0.90);
	// Quiet wavelets (6-20 cm, slope .01-.03) shake the sky reflection; only
	// the 1-3 m wind patches turn the mirror rough.
	vec2 drift_w = vec2(swell_time * 0.045, swell_time * 0.03);
	// Loose bands of wind ripple: the train turns with its patch and dies away
	// between them, so no single comb of stripes covers the whole sheet.
	float wave_patch = smoothstep(0.32, 0.58, n(p * 0.27 + vec2(23.0, 7.0)) * 0.55 + n(p * 0.71 + vec2(5.0, 31.0)) * 0.45);
	float warp = (n(p * 0.16 + vec2(9.0, 17.0)) - 0.5) * 2.0;
	float cw = cos(warp), sw = sin(warp);
	vec2 wr = vec2(cw * p.x - sw * p.y, sw * p.x + cw * p.y);
	vec2 wv = vec2(n(wr * vec2(3.1, 7.3) + drift_w * 5.0), n(wr * vec2(6.1, 3.7) - drift_w * 6.0 + 31.0)) - 0.5;
	wv += 0.5 * (vec2(n(p * 13.0 + drift_w * 14.0 + 5.0), n(wr * 15.0 - drift_w * 12.0 + 47.0)) - 0.5) * (1.0 - smoothstep(0.012, 0.05, px));
	wv *= 1.4 * mix(0.04, 1.0, wave_patch);
	vec2 wslope = wv * mix(0.012, 0.030, wind) * clamp(pdepth / 0.020, 0.0, 1.0);
	vec3 wn = normalize(vec3(-wslope.x, 1.0, -wslope.y));
	vec3 rdir = reflect(-v, wn);
	float sky_up = smoothstep(0.02, 0.42, clamp(rdir.y, 0.0, 1.0));
	rdir = normalize(rdir + vec3(wv.x, wv.y * 0.55, 0.0) * mix(0.06, 0.16, wind) * clamp(pdepth / 0.020, 0.0, 1.0));
	sky_up = smoothstep(0.02, 0.36, clamp(rdir.y, 0.0, 1.0));
	// The sky is bright only on the sun's side: water looked across toward the
	// other quarter gives back its dusk, blue-grey and half as light.
	float sunward = 0.5 + 0.5 * dot(normalize(rdir.xz + vec2(1e-5)), normalize(sun_to.xz + vec2(1e-5)));
	vec3 low_sky = mix(sky_horizon * vec3(0.50, 0.55, 0.68), sky_horizon * 1.05, smoothstep(0.45, 1.0, sunward));
	vec3 sky_refl = mix(low_sky, sky_zenith * 0.65, sky_up) * 0.75;
	// Thin water over mud is never a clean mirror: scum, algal film and the bed
	// itself take the shine off in patches, most toward the edges.
	float dull = smoothstep(0.40, 0.66, n(p * 0.80 + 17.0) * 0.55 + n(p * vec2(2.3, 3.4) + 41.0) * 0.30 + n(p * 9.0) * 0.15);
	sky_refl *= mix(1.0, 0.62, dull * (1.0 - 0.45 * smoothstep(0.03, 0.12, pdepth)));
	// Wet at the water's edge: the dark toe dries up the bank by degrees, matt
	// and soft, without a polished line shining along the shore. Its width
	// varies along the bank.
	mud *= 1.0 - 0.20 * wet_base * (1.0 - land);
	rough = mix(rough, mix(0.34, 0.58, night_wet), wet_base * 0.65);
	shine = mix(shine, mix(0.46, 0.26, night_wet) * night_k, wet_base * 0.75);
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
	world_n = normalize(mix(world_n, vec3(0.0, 1.0, 0.0), 0.55 * drowned));
	// After dark dry and wet mud settle into one dark blue-grey coat; only
	// dampness leaves a small difference in brightness.
	float night_ground = night_wet * (1.0 - land) * (1.0 - drowned);
	mud = mix(mud, vec3(0.085, 0.098, 0.120) * (0.90 + 0.18 * damp), 0.86 * night_ground);
	ALBEDO = mud;
	ROUGHNESS = rough;
	SPECULAR = shine;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	AO = (1.0 - 0.58 * hole) * (1.0 - 0.5 * under);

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
	float mirrored_k = smoothstep(0.03, 0.30, fres_film);
	vec3 base_em = mud * sky_fill * (0.35 + 0.65 * steep) * (1.0 - 0.8 * hole) * (1.0 - 0.9 * wband * mirrored_k) * (1.0 + 2.2 * night_wet * (1.0 - nwet)) * (1.0 - 0.95 * nwet) * (1.0 - land);
	vec3 night_e = vec3(0.0075, 0.0105, 0.0150) * (0.90 + 0.20 * damp) * (1.0 - 0.30 * steep);
	EMISSION = mix(base_em, night_e, 0.90 * night_ground);
	EMISSION += sky_refl * max(fres_film, 0.055 * smoothstep(0.012, 0.040, pdepth)) * refl_k * wband * (1.0 - land) * (1.0 - drowned) * mix(1.0, 0.40, night_wet);
	// At night the water holds the sky's own blue instead of going black, and
	// a wet sheet only keeps a whisper of that sky; the glare is no longer the
	// white of moonlit sheen.
	float night_sheet = wet_sheet * (1.0 - wband);
	float night_floor = wband * 0.75 * mix(0.58, 1.0, smoothstep(0.0, 0.050, pdepth)) + 0.08 * night_sheet;
	vec3 night_sky = mix(vec3(0.0065, 0.0085, 0.0125), vec3(0.0105, 0.0135, 0.0195), clamp(rdir.y * 0.8 + 0.35, 0.0, 1.0));
	EMISSION += night_wet * night_sky * night_floor * mix(0.62, 1.0, 1.0 - dull * 0.55) * (1.0 - land) * (1.0 - drowned);
	EMISSION += water_sky * (0.05 + 0.10 * fres_film) * wet_sheet * 0.62 * night_k * (1.0 - wband) * (1.0 - land) * (1.0 - drowned);
	EMISSION += water_sky * fres_film * rill_water * 0.11 * (1.0 - wband) * (1.0 - land) * (1.0 - drowned);
	EMISSION += sun_glint * min(lobe * fresnel * seen, 14.0) * (1.0 - land) * (1.0 - 0.8 * marsh) * (1.0 - drowned) * (1.0 - 0.7 * under) * (1.0 - wband * mix(0.45, 0.95, max(mirrored_k, wfilm))) * mix(1.0, night_k, 0.7) * mix(1.0, 0.10, night_wet);
}
