// The mudflat's shape, metre by metre: the creek's stepped banks, the runnels
// that branch off it, the pans on the flat and the dike. TidalShape.gd is the
// same function in GDScript (what the angler walks on and what stands in the
// mud are placed by it), so change a number on both sides together.
//
// Needs n() and h() from maps/Swell.gdshaderinc, included before this.

const float HEAD_Z = 20.0;
const float SEA_Z = -150.0;
const float DIKE_TOP = 3.2;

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
	// The lip breaks off sharp and ragged instead of rounding over.
	if (c <= 0.0) return c;
	// No finer than the mesh can hold, or its cells show as teeth.
	float wide = 0.026 + 0.10 * min(soft, 0.36);
	float torn = (n(p * 1.3 + vec2(4.0, 9.0)) - 0.5) * 0.040 + (n(p * 3.1 + vec2(0.0, 5.0)) - 0.5) * 0.026 + (soft > 0.0 ? 0.0 : (n(p * 9.7) - 0.5) * 0.014 + (n(p * 23.0) - 0.5) * 0.006);
	return c * smoothstep(0.050 - wide, 0.050 + wide, c + torn);
}

float tidal_cut(vec2 p, float soft) {
	vec2 uv = (p - RUNS_AT) / RUNS_SPAN;
	if (uv.x < 0.002 || uv.y < 0.002 || uv.x > 0.998 || uv.y > 0.998) return 0.0;
	if (soft > 0.4) return tidal_lip(textureLod(runs, uv, soft).r, p, soft) * smoothstep(0.25, 1.8, tidal_shore(p));
	// A cubic B-spline out of four reads: no cell shows on a wet wall.
	vec2 c = uv * RUNS_CELLS - 0.5;
	vec2 i = floor(c), f = c - i;
	vec2 g = 1.0 - f;
	vec2 w0 = g * g * g / 6.0, w3 = f * f * f / 6.0;
	vec2 w1 = 2.0 / 3.0 - 0.5 * f * f * (2.0 - f), w2 = 1.0 - w0 - w1 - w3;
	vec2 a = w0 + w1, b = w2 + w3;
	vec2 pa = (i - 0.5 + w1 / a) / RUNS_CELLS, pb = (i + 1.5 + w3 / b) / RUNS_CELLS;
	float cut0 = (textureLod(runs, pa, 0.0).r * a.x + textureLod(runs, vec2(pb.x, pa.y), 0.0).r * b.x) * a.y
		+ (textureLod(runs, vec2(pa.x, pb.y), 0.0).r * a.x + textureLod(runs, pb, 0.0).r * b.x) * b.y;
	// Runnels shallow out as they meet the creek, so no low shard of mud is
	// left cut off between two mouths at the waterline.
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
float tidal_height(vec2 p, float soft) {
	float d = tidal_shore(p);
	if (d < 0.0) {
		float brink = mix(0.2, 1.9, smoothstep(0.25, 0.75, n(p * 0.16 + vec2(13.0, 5.0)))) + (n(p * 0.6 + vec2(0.0, 80.0)) - 0.5) * 2.2 + (n(p * 1.9 + vec2(0.0, 33.0)) - 0.5) * 0.9;
		float past = max(0.0, -d - brink);
		return -(0.121 + 0.05 * min(-d, 3.0) + min(3.2, 0.60 * past * past / (past + 1.1)) + n(p * 0.8) * 0.035 * smoothstep(0.0, 1.0, -d));
	}
	float cove = max(0.0, 5.6 * n(p * 0.083 + vec2(3.0, 9.0)) + 2.0 * n(p * 0.27 + vec2(51.0, 0.0)) + 0.7 * n(p * 0.93 + vec2(0.0, 27.0)) - 2.7);
	float s = d - cove;
	float t = clamp(s / mix(4.5, 11.0, n(p * 0.05 + vec2(77.0, 0.0))), 0.0, 1.0);
	float rise = s < 0.0 ? -0.09 * (1.0 - exp(s * 0.8)) : 0.54 * t * (2.0 - t);
	// Low mounds, broken by smaller dips so they are not cast in one mould.
	rise += (n(p * 0.31 + vec2(12.0, 7.0)) - 0.5) * 0.12 * smoothstep(0.1, 0.8, d);
	if (s < 0.0) rise += 0.04 * n(p * 1.7 + vec2(3.0, 11.0)) * smoothstep(0.0, 0.5, d);
	float bank = (1.0 - smoothstep(6.0, 11.0, s)) * smoothstep(0.1, 0.8, s);
	float stray = (n(p * 0.21 + 60.0) - 0.5) * 2.6 + (n(p * 0.9 + 14.0) - 0.5) * 0.9;
	float q = rise / 0.13 + stray;
	float tread = (floor(q) + smoothstep(0.25, 0.97, fract(q)) - stray) * 0.13;
	float y = -0.012 + mix(rise, tread, 0.30 * smoothstep(0.50, 0.70, n(p * 0.13 + 31.0)) * bank);
	// Small lumps are held off near the water, so the shore is one clean step
	// rather than a sheet of half-flooded mud. Its steepness and height change
	// along the bank: here it crumbles in slumped blocks, there it shelves out.
	float sw = mix(0.20, 1.45, smoothstep(0.18, 0.82, n(p * 0.19 + vec2(47.0, 13.0)) * 0.65 + n(p * 0.55 + vec2(3.0, 71.0)) * 0.35));
	float quiet = smoothstep(sw * 0.28, sw * 1.6, d);
	y += ((n(p * 0.55 + 40.0) - 0.5) * 0.034 + (n(p * 1.9 + 40.0) - 0.5) * 0.022 * smoothstep(-1.0, 1.0, s) * (1.0 - smoothstep(6.0, 12.0, d))) * quiet;
	y += 0.14 * smoothstep(7.0, 45.0, d) + (n(p * 0.06) - 0.5) * 0.12 * smoothstep(4.0, 12.0, d);
	// Roughness of 5 to 15 cm breaks the smooth humps and the lips of channels.
	y += ((n(p * 0.58 + vec2(17.0, 43.0)) - 0.5) * 0.105 + (n(p * 1.21 + vec2(71.0, 9.0)) - 0.5) * 0.065 + (n(p * 2.35 + vec2(3.0, 29.0)) - 0.5) * 0.030) * smoothstep(0.45, 1.5, d);
	// Slumped blocks of bank that have given way, and notches bitten back behind them.
	float band = smoothstep(0.03, 0.22, d) * (1.0 - smoothstep(0.35, 1.5, d));
	y += (0.08 + 0.13 * n(p * 3.7 + vec2(9.0, 31.0))) * smoothstep(0.48, 0.72, n(p * 1.7 + vec2(13.0, 57.0)) * 0.62 + n(p * 4.3 + vec2(3.0, 4.0)) * 0.38) * band;
	y -= 0.075 * smoothstep(0.52, 0.76, n(p * 0.71 + vec2(57.0, 23.0)) * 0.60 + n(p * 2.2 + vec2(7.0, 0.0)) * 0.40) * band;
	if (s > 0.15 && s < 12.0) {
		// Low ledges with sharp lips where the bank has torn and slid.
		float v = n(p * 0.42 + vec2(71.0, 8.0)) * 0.66 + n(p * 1.5 + vec2(2.0, 47.0)) * 0.25 + n(p * 5.5 + vec2(0.0, 19.0)) * 0.09;
		float w = 0.05 * min(soft, 1.0);
		y += (0.045 - 0.055 * smoothstep(0.49 - w, 0.52 + w, v) - 0.050 * smoothstep(0.60 - w, 0.63 + w, v)) * smoothstep(0.15, 1.0, s) * (1.0 - smoothstep(7.0, 12.0, s));
	}
	y -= 0.055 * smoothstep(0.66, 0.84, n(p * vec2(0.15, 0.19) + vec2(110.0, 23.0)) * 0.75 + n(p * 0.62 + vec2(5.0, 90.0)) * 0.25) * smoothstep(3.0, 6.0, d) * (1.0 - smoothstep(19.0, 21.0, p.y));
	float lift = mix(0.14, 0.30, n(p * 0.17 + vec2(5.0, 71.0)));
	y = max(mix(-0.112, y + lift, smoothstep(0.0, sw, d)) - tidal_cut(p, soft), -0.112);
	if (p.y > 22.0) y = max(y, smoothstep(22.0, 30.0, p.y) * DIKE_TOP - smoothstep(38.0, 44.0, p.y) * (DIKE_TOP - 1.0));
	return y;
}

// Where seepweed stands, 0 to 1: broken patches on the high flat along the
// dike, thinning out into it, and here and there down the creek's levees.
float tidal_marsh(vec2 p, float d) {
	float near = smoothstep(-16.0, 10.0, p.y) * (1.0 - smoothstep(22.4, 23.4, p.y));
	float levee = 0.52 * smoothstep(4.0, 6.5, d) * (1.0 - smoothstep(9.0, 15.0, d)) * smoothstep(-70.0, -30.0, p.y);
	float grown = n(p * 0.085 + 11.0) * 0.62 + n(p * 0.29 + 5.0) * 0.38;
	float where = max(near, levee) * smoothstep(3.2, 5.5, d);
	return smoothstep(0.0, 0.13, grown - mix(0.82, 0.32, where)) * smoothstep(0.02, 0.2, where);
}
