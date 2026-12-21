// The sea swell, in one place for every shader that moves with it: the water
// on both tiers (Water.gdshader, photoreal/WaterReal.gdshader), the shore
// foam (Foam.gdshader) and the splash foam (photoreal/SplashFoam.gdshader),
// so a change to the waves moves them all. It lives in maps/, not
// maps/photoreal/, because the plain-tier water uses it too. Also defines h() and
// n(), the value noise the water uses elsewhere. A shader that includes it
// must leave the names h, n, swell_time, swell_shape and SWELL_* free.
//
// MapBase.swell_at (with _s_hash and _s_noise) is the same swell in
// GDScript, built from the same SWELL_* constants. The CI gate
// (ci/godot_gate.py) fails if the two sets of constants differ, so change
// a number on both sides together.
//
// The swell runs on swell_time, not TIME: MapBase sets it every frame to the
// place's own clock, the one swell_at, the bobber and the floating things
// read, so the drawn waves and everything riding them share one phase
// (TIME starts with the engine and stops while the window is minimised).
uniform float swell_time = 0.0;

// The three swells' bearings (wavenumbers in radians per metre).
const vec2 SWELL_DIR_A = vec2(0.11, 0.19);
const vec2 SWELL_DIR_B = vec2(-0.23, 0.07);
const vec2 SWELL_DIR_C = vec2(0.05, -0.29);
// Their speeds (radians per second) and shares of the height.
const vec3 SWELL_SPEED = vec3(0.9, 1.3, 1.7);
const vec3 SWELL_WEIGHT = vec3(0.5, 0.3, 0.2);
// Height across the sea: base, range, noise scale and its drift per second.
const vec4 SWELL_MIX = vec4(0.65, 0.7, 0.013, 0.02);
// The third swell's crests bend by this much noise, at this scale.
const vec2 SWELL_BEND = vec2(2.0, 0.031);
// h()'s hash: input scale and offset.
const vec2 SWELL_HASH = vec2(0.1031, 33.33);

float h(vec2 p) {
	vec3 q = fract(p.xyx * SWELL_HASH.x);
	q += dot(q, q.yzx + SWELL_HASH.y);
	// Back under 1 before the last product: it stays small, so the GPU's
	// float32 and MapBase's float64 copy (_s_hash) round it the same way.
	q = fract(q);
	return fract((q.x + q.y) * q.z);
}

float n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x),
		mix(h(i + vec2(0.0, 1.0)), h(i + 1.0), f.x), f.y);
}

// The sea swell in units of `swell`, as MapBase's swell_at (which the bobber
// and the floats ride) computes it.
float swell_shape(vec2 p, float t) {
	float m = SWELL_MIX.x + SWELL_MIX.y * n(p * SWELL_MIX.z + vec2(t * SWELL_MIX.w, 0.0));
	return (sin(dot(p, SWELL_DIR_A) - t * SWELL_SPEED.x) * SWELL_WEIGHT.x
		+ sin(dot(p, SWELL_DIR_B) - t * SWELL_SPEED.y) * SWELL_WEIGHT.y
		+ sin(dot(p, SWELL_DIR_C) - t * SWELL_SPEED.z + SWELL_BEND.x * n(p * SWELL_BEND.y)) * SWELL_WEIGHT.z) * m;
}
