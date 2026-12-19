// The sea swell, in one place for every shader that moves with it: the water
// on both tiers (Water.gdshader, photoreal/WaterReal.gdshader), the shore
// foam (Foam.gdshader) and the splash foam (photoreal/SplashFoam.gdshader),
// so a change to the waves moves them all. It lives in maps/, not
// maps/photoreal/, because the web exports need it too. Also defines h() and
// n(), the value noise the water uses elsewhere. MapBase.swell_at (with
// _s_hash and _s_noise) is the same swell in GDScript: change both together.
//
// The swell runs on swell_time, not TIME: MapBase sets it every frame to the
// place's own clock, the one swell_at, the bobber and the floating things
// read, so the drawn waves and everything riding them share one phase
// (TIME starts with the engine and stops while the window is minimised).
uniform float swell_time = 0.0;

float h(vec2 p) {
	vec3 q = fract(p.xyx * 0.1031);
	q += dot(q, q.yzx + 33.33);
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
	float m = 0.65 + 0.7 * n(p * 0.013 + vec2(t * 0.02, 0.0));
	return (sin(dot(p, vec2(0.11, 0.19)) - t * 0.9) * 0.5
		+ sin(dot(p, vec2(-0.23, 0.07)) - t * 1.3) * 0.3
		+ sin(dot(p, vec2(0.05, -0.29)) - t * 1.7 + 2.0 * n(p * 0.031)) * 0.2) * m;
}
