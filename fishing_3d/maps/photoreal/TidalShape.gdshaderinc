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

// How deep a runnel is cut here. A main one every fifteen metres or so of
// bank, wandering inland, and side ones that join it slanting down to it.
float tidal_runnel(vec2 p, float d) {
	float side = p.x > tidal_cx(p.y) ? 1.0 : -1.0;
	float gx = (n(p * 0.11 + 17.0) - 0.5) * 7.0 + (n(p * 0.43 + 3.0) - 0.5) * 1.5;
	float gz = (n(p * 0.11 + vec2(3.0, 41.0)) - 0.5) * 9.0 + (n(p * 0.43 + vec2(23.0, 7.0)) - 0.5) * 1.7;
	float along = p.y + gz + side * 40.0;
	float e = max(d + gx * clamp(d / 6.0, 0.0, 1.0), 0.0);
	float i = floor(along / 15.0);
	float f = along - (i + 0.5) * 15.0 + (h(vec2(i, side * 57.0 + 60.0)) - 0.5) * 5.0;
	float len = 16.0 + 34.0 * h(vec2(i * 1.7 + 200.0, side * 13.0 + 5.0));
	float k = clamp(1.0 - e / len, 0.0, 1.0);
	float a = abs(f);
	float cut = (1.0 - smoothstep(0.12, 1.0, a / (0.30 + 1.15 * k * k))) * (0.09 + 0.40 * k) * smoothstep(0.0, 0.12, k);
	float slant = e - 1.3 * a;
	float bi = floor(slant / 5.5);
	float seed = h(vec2(bi + 300.0 + i * 7.0, (f > 0.0 ? 3.0 : 9.0) + side));
	float bf = slant - (bi + 0.5) * 5.5 + (seed - 0.5) * 3.0;
	float bk = clamp(1.0 - a / (3.0 + 4.5 * fract(seed * 7.13)), 0.0, 1.0) * step(0.0, slant) * smoothstep(0.0, 0.2, k);
	return max(cut, (1.0 - smoothstep(0.1, 1.0, abs(bf) / (0.12 + 0.52 * bk))) * (0.03 + 0.20 * bk) * smoothstep(0.0, 0.25, bk));
}

// Height of the ground over mid-tide water, as MapBase's height().
// `soft` rounds the banks' steps off for a mesh too coarse to hold them.
float tidal_height(vec2 p, float soft) {
	float d = tidal_shore(p);
	if (d < 0.0) return -(0.13 + 0.12 * smoothstep(0.0, 0.5, -d) + min(3.2, -d * 0.55) + (n(p * 0.35) - 0.5) * 0.10 * smoothstep(0.0, 0.8, -d));
	float u = d + (n(p * 0.23) - 0.5) * 2.8 * smoothstep(0.2, 2.5, d) + (n(p * 0.71 + 9.0) - 0.5) * 0.8 * smoothstep(0.1, 1.2, d);
	float t = clamp(u / 7.5, 0.0, 1.0);
	float rise = 0.64 * t * (2.0 - t);
	float stray = (n(p * 0.21 + 60.0) - 0.5) * 2.6 + (n(p * 0.9 + 14.0) - 0.5) * 0.7;
	float q = rise / 0.118 + stray;
	float tread = (floor(q) + smoothstep(0.58 - soft, 0.97, fract(q)) - stray) * 0.118;
	float bank = 1.0 - smoothstep(5.0, 9.0, d);
	float y = -0.13 + 0.13 * smoothstep(0.0, 0.4, d) + mix(rise, tread, 0.95 * smoothstep(0.40, 0.62, n(p * 0.13 + 31.0)) * bank);
	y += (n(p * 1.35 + 40.0) - 0.5) * 0.055 * bank * smoothstep(0.3, 1.5, d);
	y += 0.14 * smoothstep(7.0, 45.0, d) + (n(p * 0.06) - 0.5) * 0.12 * smoothstep(4.0, 12.0, d) + (n(p * 0.31 + 5.0) - 0.5) * 0.045 * smoothstep(3.0, 8.0, d);
	y -= tidal_runnel(p, d) * (1.0 - smoothstep(9.0, 13.0, p.y)) * smoothstep(-146.0, -138.0, p.y);
	y = max(y, -0.112);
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
	return smoothstep(0.0, 0.13, grown - mix(0.86, 0.36, where)) * smoothstep(0.02, 0.2, where);
}
