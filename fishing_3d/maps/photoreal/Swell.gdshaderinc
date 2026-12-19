// Photoreal tier: the sea swell, shared by WaterReal.gdshader (which lifts
// the water with it) and SplashFoam.gdshader (whose foam rides it), so a
// change to the waves moves both. Also defines h() and n(), the value noise
// WaterReal uses elsewhere. Splash.gd's GDScript stand-in is MapBase.swell_at.
//
// The swell runs on swell_time, not TIME: MapBase sets it every frame to the
// place's own clock, the one swell_at, the bobber and the floating things
// read, so the drawn waves and everything riding them share one phase
// (TIME starts with the engine and stops while the window is minimised).
uniform float swell_time = 0.0;

float h(vec2 p) {
	vec3 q = fract(p.xyx * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x),
		mix(h(i + vec2(0.0, 1.0)), h(i + 1.0), f.x), f.y);
}

// The sea swell, the same formula as Water.gdshader's vertex() (MapBase's
// swell_at is its simpler stand-in for the bobber), in units of `swell`.
float swell_shape(vec2 p, float t) {
	float m = 0.65 + 0.7 * n(p * 0.013 + vec2(t * 0.02, 0.0));
	return (sin(dot(p, vec2(0.11, 0.19)) - t * 0.9) * 0.5
		+ sin(dot(p, vec2(-0.23, 0.07)) - t * 1.3) * 0.3
		+ sin(dot(p, vec2(0.05, -0.29)) - t * 1.7 + 2.0 * n(p * 0.031)) * 0.2) * m;
}
