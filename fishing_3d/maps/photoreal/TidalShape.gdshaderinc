// The mudflat's shape, metre by metre: the creek's stepped banks, the runnels
// that branch off it, the pans on the flat and the dike. TidalShape.gd is the
// same function in GDScript (what the angler walks on and what stands in the
// mud are placed by it), so change a number on both sides together.
//
// Needs n() and h() from maps/Swell.gdshaderinc, included before this.

const float HEAD_Z = 20.0;
const float SEA_Z = -150.0;
const float DIKE_TOP = 3.2;
// The stone weir's pool (scripts/fishing/Weir.gd POOL, POOL_IN, POOL_OUT,
// POOL_DEPTH, pool_q(); TidalFlat.height() cuts the same bowl into the walkable
// ground): a shallow, softly sloping hollow in the bare mud inside the ring,
// its rim nudged out of round so it reads as dug mud and not a crisp disc.
const vec2 WEIR_POOL = vec2(9.25, -8.25);
const float WEIR_POOL_IN = 0.95;
const float WEIR_POOL_OUT = 2.85;
const float WEIR_POOL_DEPTH = 0.29;
// The stone weir stands here: the mud under and around it is packed flat, so
// the broad lumps and the rills drawn into the close ground meshes stop at
// its edge instead of cutting under the stones. TidalShape.gd packs the same.
const vec2 WEIR_AT = vec2(13.0, -10.0);
const float WEIR_PACK_IN = 10.2;
const float WEIR_PACK_OUT = 12.0;
const float WEIR_SPILL_IN = 9.425;
const float WEIR_SPILL_OUT = 12.0;

// 1 at the packed footing, 0 beyond the fade.
float weir_packed(vec2 p) {
	return 1.0 - smoothstep(WEIR_PACK_IN, WEIR_PACK_OUT, length(p - WEIR_AT));
}

// Packed mud footing under the weir: a broad, almost level plane fitting the
// flat round the stones. A plane interpolates exactly on every mesh ring.
float weir_bed(vec2 p) {
	vec2 d = p - WEIR_AT;
	return 0.1728 + 0.00606 * d.x - 0.0029 * d.y;
}

float weir_pool_q(vec2 p) {
	vec2 d = p - WEIR_POOL;
	float a = atan(d.y, d.x);
	return length(d) + 0.20 * sin(3.0 * a + 0.7) + 0.11 * sin(5.0 * a + 2.1) + 0.06 * sin(8.0 * a + 0.3);
}

// The seaward crescent (Weir.crescent): x mask, y profile at the water plane.
const float WEIR_CRESCENT_SPAN = 1.34;
const float WEIR_CRESCENT_DEPTH_MIN = 0.15;
const float WEIR_CRESCENT_DEPTH_MAX = 0.22;
const float WEIR_CRESCENT_SLOPE = 0.22;
const float WEIR_CRESCENT_WALL_R = 7.0 - 0.06;
vec2 weir_crescent(vec2 p) {
	vec2 d = p - WEIR_AT;
	float r = length(d);
	// Even the widest crescent is outside 3.39 m and inside 6.99 m.
	// Reject with a margin before its angular profile (vertex and fragment).
	if (r < 3.30 || r > 7.10) return vec2(0.0);
	float a = atan(d.y, d.x);
	float off = abs(mod(a - PI + PI, 2.0 * PI) - PI);
	if (off >= WEIR_CRESCENT_SPAN) return vec2(0.0);
	float ang = 0.5 + 0.5 * cos(clamp(off / WEIR_CRESCENT_SPAN, 0.0, 1.0) * PI);
	float s = a * 6.70;
	float raw = 0.16 + 0.18 * sin(2.618 * s + 0.7) + 0.10 * sin(4.054 * s + 2.1) + 0.06 * sin(5.983 * s + 4.0);
	float gap = clamp(raw, 0.0, 0.40);
	float w = mix(1.38, 2.20, 0.5 + 0.5 * sin(a * 1.9 + 0.4));
	float dd = mix(WEIR_CRESCENT_DEPTH_MIN, WEIR_CRESCENT_DEPTH_MAX, 0.5 + 0.5 * sin(a * 2.7 - 0.4));
	float ro = WEIR_CRESCENT_WALL_R - gap;
	float ri = ro - w;
	float target = 9.0;
	if (r >= ri && r <= ro) target = -min(dd, WEIR_CRESCENT_SLOPE * min(r - ri, ro - r));
	else if (r > ro && r <= WEIR_CRESCENT_WALL_R) target = min(0.12, WEIR_CRESCENT_SLOPE * (r - ro));
	else if (r < ri && r >= ri - 0.90) target = min(0.17, WEIR_CRESCENT_SLOPE * (ri - r));
	float radial = (r <= WEIR_CRESCENT_WALL_R + 0.05 && r >= ri - 0.95) ? 1.0 : 0.0;
	if (radial <= 0.0) return vec2(0.0);
	return vec2(ang, target);
}

float tidal_cx(float z) {
	return 6.0 * sin(z * 0.03) + 2.5 * sin(z * 0.085 + 1.3) - (6.0 * sin(HEAD_Z * 0.03) + 2.5 * sin(HEAD_Z * 0.085 + 1.3));
}

float tidal_half(float z) { return 6.5 + 0.07 * max(0.0, HEAD_Z - z); }

// Metres from the creek's edge or the sea's, water below zero.
float tidal_shore(vec2 p) {
	float d;
	if (p.y > HEAD_Z) d = length(vec2(p.x - tidal_cx(HEAD_Z), p.y - HEAD_Z)) - tidal_half(HEAD_Z);
	else d = abs(p.x - tidal_cx(p.y)) - tidal_half(p.y);
	return min(d, p.y - SEA_Z);
}

// The runnels cut in it, metres (red), and the level water stands at in each
// hollow the ebb cannot empty, -9 for none (green): TidalShape.gd grows them.
uniform sampler2D runs : filter_linear_mipmap, repeat_disable;
const vec2 RUNS_AT = vec2(-120.0, -146.0);
const vec2 RUNS_SPAN = vec2(240.0, 162.0);
const vec2 RUNS_CELLS = vec2(1200.0, 810.0);

// `soft` is the level of detail for a mesh too coarse to hold them, 0 none.
float tidal_lip(float c, vec2 p, float soft) {
	// The lip breaks off over a 35 degree bank, wandering in and out; the same
	// formula as TidalShape.gd cut(), independent of the mesh's soft level.
	if (c <= 0.0) return c;
	float torn = (n(p * 1.3 + vec2(4.0, 9.0)) - 0.5) * 0.030 + (n(p * 3.1 + vec2(0.0, 5.0)) - 0.5) * 0.018;
	return c * smoothstep(0.012, 0.160, c + torn);
}

float tidal_cut(vec2 p, float soft) {
	vec2 uv = (p - RUNS_AT) / RUNS_SPAN;
	if (uv.x < 0.002 || uv.y < 0.002 || uv.x > 0.998 || uv.y > 0.998) return 0.0;
	// Smooth bicubic B-spline read, the same weights as TidalShape.gd cut():
	// the same height whichever mesh ring draws it, without lip stair steps.
	vec2 tc = uv * RUNS_CELLS - 0.5;
	vec2 b = floor(tc);
	vec2 f = tc - b;
	vec4 wx = vec4((1.0 - f.x) * (1.0 - f.x) * (1.0 - f.x), 3.0 * f.x * f.x * f.x - 6.0 * f.x * f.x + 4.0, -3.0 * f.x * f.x * f.x + 3.0 * f.x * f.x + 3.0 * f.x + 1.0, f.x * f.x * f.x) / 6.0;
	vec4 wy = vec4((1.0 - f.y) * (1.0 - f.y) * (1.0 - f.y), 3.0 * f.y * f.y * f.y - 6.0 * f.y * f.y + 4.0, -3.0 * f.y * f.y * f.y + 3.0 * f.y * f.y + 3.0 * f.y + 1.0, f.y * f.y * f.y) / 6.0;
	// The 4x4 B-spline as 4 bilinear taps (two weighted pairs per axis).
	float sx0 = wx.x + wx.y, sx1 = wx.z + wx.w;
	float sy0 = wy.x + wy.y, sy1 = wy.z + wy.w;
	float qx0 = b.x - 1.0 + wx.y / max(sx0, 1e-5);
	float qx1 = b.x + 1.0 + wx.w / max(sx1, 1e-5);
	float qy0 = b.y - 1.0 + wy.y / max(sy0, 1e-5);
	float qy1 = b.y + 1.0 + wy.w / max(sy1, 1e-5);
	vec2 c00 = clamp((vec2(qx0, qy0) + 0.5) / RUNS_CELLS, vec2(0.001), vec2(0.999));
	vec2 c01 = clamp((vec2(qx0, qy1) + 0.5) / RUNS_CELLS, vec2(0.001), vec2(0.999));
	vec2 c10 = clamp((vec2(qx1, qy0) + 0.5) / RUNS_CELLS, vec2(0.001), vec2(0.999));
	vec2 c11 = clamp((vec2(qx1, qy1) + 0.5) / RUNS_CELLS, vec2(0.001), vec2(0.999));
	float cut0 = sx0 * sy0 * textureLod(runs, c00, 0.0).r + sx0 * sy1 * textureLod(runs, c01, 0.0).r
		+ sx1 * sy0 * textureLod(runs, c10, 0.0).r + sx1 * sy1 * textureLod(runs, c11, 0.0).r;
	return tidal_lip(cut0, p, soft) * smoothstep(0.25, 1.8, tidal_shore(p));
}

// The level of the pool here, far below ground where there is none.
float tidal_pool(vec2 p) {
	vec2 uv = (p - RUNS_AT) / RUNS_SPAN;
	if (uv.x < 0.002 || uv.y < 0.002 || uv.x > 0.998 || uv.y > 0.998) return -9.0;
	return textureLod(runs, uv, 0.0).g;
}

// Height of the ground over mid-tide water, as MapBase's height(). The mud
// comes down in coves and spits to a shelf under a hand of water; a float
// lies only past the creek's own edge, where tidal_shore() is 0.
float tidal_height_k(vec2 p, float soft, float ck) {
	float d = tidal_shore(p);
	// Packed weir footing: the short bumps and slumps are pressed out in both
	// height fields, so every mesh ring draws the same smooth ground there.
	// On land it starts at the creek bank (d=0) and wobbles where it rises;
	// on the water side only the narrow pad under the spill ring (r<=9.42)
	// is packed, so the natural bank and its waterline stay continuous.
	float wpk = weir_packed(p);
	if (wpk > 0.0) {
		float pack_fade = smoothstep(0.0, 0.28, d);
		float pack_wob = (n(p * 0.7 + vec2(3.0, 5.0)) - 0.5) * 0.45 * pack_fade * (1.0 - smoothstep(0.28, 0.40, d));
		float pack_pad = 1.0 - smoothstep(WEIR_SPILL_IN, WEIR_SPILL_OUT, length(p - WEIR_AT));
		wpk *= max(smoothstep(0.0, 0.28, d + pack_wob), pack_pad);
	}
	float wkeep = 1.0 - wpk;
	if (d < 0.0) {
		float brink = mix(0.2, 1.9, smoothstep(0.25, 0.75, n(p * 0.16 + vec2(13.0, 5.0)))) + (n(p * 0.6 + vec2(0.0, 80.0)) - 0.5) * 2.2 + (n(p * 1.9 + vec2(0.0, 33.0)) - 0.5) * 0.9;
		float past = max(0.0, -d - brink);
		float deep = -(0.121 + 0.05 * min(-d, 3.0) + min(3.2, 0.60 * past * past / (past + 1.1)) + n(p * 0.8) * 0.035 * smoothstep(0.0, 1.0, -d));
		return mix(deep, weir_bed(p), wpk);
	}
	float cove = max(0.0, 5.6 * n(p * 0.083 + vec2(3.0, 9.0)) + 2.0 * n(p * 0.27 + vec2(51.0, 0.0)) + 0.7 * n(p * 0.93 + vec2(0.0, 27.0)) - 2.7);
	float s = d - cove;
	float t = clamp(s / mix(4.5, 11.0, n(p * 0.05 + vec2(77.0, 0.0))), 0.0, 1.0);
	// The flat is almost level: low ground swells of two metres and more are
	// kept to a third of what they were, so six metres of mud rarely rise or
	// fall more than a hand's width between the channels.
	float rise = s < 0.0 ? -0.09 * (1.0 - exp(s * 0.8)) : 0.16 * t * (2.0 - t);
	rise += (n(p * 0.31 + vec2(12.0, 7.0)) - 0.5) * 0.036 * smoothstep(0.1, 0.8, d);
	if (s < 0.0) rise += 0.012 * n(p * 1.7 + vec2(3.0, 11.0)) * smoothstep(0.0, 0.5, d) * wkeep;
	float y = -0.012 + rise;
	// The creek's bank is a gentle low step at least four cut-grid cells wide.
	float sw = mix(0.86, 2.20, smoothstep(0.18, 0.82, n(p * 0.19 + vec2(47.0, 13.0)) * 0.65 + n(p * 0.55 + vec2(3.0, 71.0)) * 0.35));
	float jag = (n(p * 0.61 + vec2(13.0, 7.0)) - 0.5) * 0.28 + (n(p * 1.45 + vec2(3.0, 11.0)) - 0.5) * 0.10;
	float dj = d + jag;
	float quiet = smoothstep(sw * 0.28, sw * 1.6, dj);
	y += ((n(p * 0.55 + 40.0) - 0.5) * 0.026 + (n(p * 1.9 + 40.0) - 0.5) * 0.018 * smoothstep(-1.0, 1.0, s) * (1.0 - smoothstep(6.0, 12.0, dj)) * wkeep) * quiet;
	y += 0.035 * smoothstep(7.0, 45.0, d) + (n(p * 0.06) - 0.5) * 0.034 * smoothstep(4.0, 12.0, d);
	// Roughness of 5 to 15 cm breaks the smooth surface; the rills themselves
	// are grown into the baked map on top of this.
	y += ((n(p * 0.58 + vec2(17.0, 43.0)) - 0.5) * 0.060 + (n(p * 1.21 + vec2(71.0, 9.0)) - 0.5) * 0.040 + (n(p * 2.35 + vec2(3.0, 29.0)) - 0.5) * 0.020) * smoothstep(0.45, 1.5, dj) * wkeep;
	// A few slipped clods on the bank itself and heaped at the foot below it.
	float band = smoothstep(0.03, 0.22, dj) * (1.0 - smoothstep(0.35, 1.5, dj));
	// The slipped material and pits exist only in this narrow bank belt.
	if (band > 0.0) {
		y += (0.032 + 0.055 * n(p * 3.7 + vec2(9.0, 31.0))) * smoothstep(0.48, 0.72, n(p * 1.7 + vec2(13.0, 57.0)) * 0.62 + n(p * 4.3 + vec2(3.0, 4.0)) * 0.38) * band * wkeep;
		y -= 0.030 * smoothstep(0.52, 0.76, n(p * 0.71 + vec2(57.0, 23.0)) * 0.60 + n(p * 2.2 + vec2(7.0, 0.0)) * 0.40) * band;
	}
	// Slumped clods 5 to 25 cm across, in clusters on the bank above the tide's
	// lip, kept off the waterline so no shallow tongue breaks the edge.
	float shore_band = smoothstep(0.14, 0.38, d) * (1.0 - smoothstep(0.85, 1.75, d));
	if (shore_band > 0.0 && wkeep > 0.0) {
		float cluster = smoothstep(0.38, 0.62, n(p * 0.47 + vec2(31.0, 17.0)) * 0.65 + n(p * 1.3 + vec2(7.0, 11.0)) * 0.35);
		float clod = smoothstep(0.44, 0.68, n(p * 1.15 + vec2(13.0, 7.0)) * 0.55 + n(p * 3.6 + vec2(5.0, 11.0)) * 0.45);
		y += ((n(p * 2.8 + vec2(17.0, 29.0)) - 0.5) * 0.070 + (n(p * 6.4 + vec2(11.0, 7.0)) - 0.5) * 0.030) * clod * cluster * shore_band * wkeep;
	}
	y -= 0.016 * smoothstep(0.66, 0.84, n(p * vec2(0.15, 0.19) + vec2(110.0, 23.0)) * 0.75 + n(p * 0.62 + vec2(5.0, 90.0)) * 0.25) * smoothstep(3.0, 6.0, d) * (1.0 - smoothstep(19.0, 21.0, p.y));
	float lift = mix(0.045, 0.085, n(p * 0.17 + vec2(5.0, 71.0)));
	// Nothing outside a cut runnel lies below the tide: the flat's lowest mud
	// stays a hand above the water, so no chain of shallows beads along a contour.
	float base = mix(-0.112, max(y + lift, 0.085), smoothstep(0.0, sw, dj));
	// tidal_cut ends in smoothstep(0.25, 1.8, tidal_shore(p)).
	// Leave a small margin at its lower endpoint; skip four explicit taps.
	float c = (ck > 0.0 && wkeep > 0.0 && d > 0.24) ? tidal_cut(p, soft) * ck * wkeep : 0.0;
	float fl = mix(-0.112, 0.092, smoothstep(0.35, 0.9, d));
	float rem = base - fl;
	y = base - c;
	if (rem > 0.0001 && c > rem) y = fl + rem * rem / c;
	else if (rem <= 0.0001) y = max(y, fl);
	// The tide's edge: a low collapsed lip (1-2.2 cm, half the old height) with
	// rounded shoulders, so the shore is a soft mud bank and not a black cliff.
	float near0 = 1.0 - smoothstep(0.014, 0.105, abs(y));
	float lip_s = 0.010 + 0.012 * n(p * 1.9 + vec2(23.0, 11.0));
	y += (y >= 0.0 ? 1.0 : -1.0) * near0 * lip_s;
	if (p.y > 22.0) y = max(y, smoothstep(22.0, 30.0, p.y) * DIKE_TOP - smoothstep(38.0, 44.0, p.y) * (DIKE_TOP - 1.0));
	y = mix(y, weir_bed(p), wpk);
	// The weir's pool: outside its outer rim y is untouched (k is exactly 0).
	// The three lobes can move the radius by at most 0.37 m.
	if (distance(p, WEIR_POOL) < WEIR_POOL_OUT + 0.40) {
		float weir_k = 1.0 - smoothstep(WEIR_POOL_IN, WEIR_POOL_OUT, weir_pool_q(p));
		y = mix(y, min(y, -WEIR_POOL_DEPTH), weir_k);
	}
	// The seaward crescent held against the inner wall, joined to the pool.
	vec2 wc = weir_crescent(p);
	if (wc.x > 0.0001) y = mix(y, min(y, wc.y), wc.x);
	return y;
}

float tidal_height(vec2 p, float soft) { return tidal_height_k(p, soft, 1.0); }
// The ground with no runnel cut in it (smooth base for screen-space normals).
float tidal_height_plain(vec2 p) { return tidal_height_k(p, 0.30, 0.0); }

// Where seepweed stands, 0 to 1: broken patches on the high flat along the
// dike, thinning out into it, and here and there down the creek's levees.
float tidal_marsh(vec2 p, float d) {
	float near = smoothstep(-16.0, 10.0, p.y) * (1.0 - smoothstep(22.4, 23.4, p.y));
	float levee = 0.52 * smoothstep(4.0, 6.5, d) * (1.0 - smoothstep(9.0, 15.0, d)) * smoothstep(-70.0, -30.0, p.y);
	float grown = n(p * 0.085 + 11.0) * 0.62 + n(p * 0.29 + 5.0) * 0.38;
	float where = max(near, levee) * smoothstep(3.2, 5.5, d);
	return smoothstep(0.0, 0.13, grown - mix(0.82, 0.32, where)) * smoothstep(0.02, 0.2, where);
}
