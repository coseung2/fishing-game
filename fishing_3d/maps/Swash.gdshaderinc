// The swash: the water's edge creeping up a bank and sliding back, a lap
// every few seconds, so a shore is not a line drawn once. The photoreal water
// (photoreal/WaterReal.gdshader) moves its edge with it and the ground
// (Ground.gdshader) keeps a wet film where the water has just been. It lives
// in maps/, not maps/photoreal/, because Ground.gdshader is also the web
// tier's ground; that tier never turns it on. Include it after
// Swell.gdshaderinc, whose n() it uses, and leave the names swash_* and
// SWASH_* free.
//
// MapBase.swash_at is the same rise in GDScript, built from the same SWASH_*
// constants. The web gate (ci/godot_web_gate.py) fails if the two sets of
// constants differ, so change a number on both sides together.
//
// It runs on swell_time, the place's own clock (MapBase sets it every frame
// on the materials that have it), so the water and the ground lap together.

// A lap's length in seconds, the scale of the noise that lags it along the
// shore (per metre), how many laps that lag spans, and the share of a lap the
// water spends running up (the rest it slides back, more slowly).
const vec4 SWASH_WAVE = vec4(5.0, 0.09, 1.3, 0.35);
// How much shorter a lap may fall than the longest, and the scale of the
// noise (per metre) that picks each lap's reach along the shore.
const vec2 SWASH_SET = vec2(0.45, 0.23);
// Seconds a wet film the water left on the ground takes to dull.
const float SWASH_DRY = 2.5;

// Where along its laps a point of the shore is: whole laps and the share of
// the current one.
vec2 swash_lap(vec2 p, float t) {
	float phase = t / SWASH_WAVE.x + SWASH_WAVE.z * n(p * SWASH_WAVE.y);
	float lap = floor(phase);
	return vec2(lap, phase - lap);
}

// How far a lap reaches, from 1 (the longest) down by SWASH_SET.x.
float swash_reach(vec2 p, float lap) {
	return 1.0 - SWASH_SET.x * n(p * SWASH_SET.y + vec2(lap * 1.7, lap * 0.9));
}

// Up quickly, back slowly: 0 at the start and end of a lap, 1 at its top.
float swash_shape(float f) {
	return f < SWASH_WAVE.w ? smoothstep(0.0, SWASH_WAVE.w, f) : 1.0 - smoothstep(SWASH_WAVE.w, 1.0, f);
}

// The water's height against its rest level, in units of the place's
// `swash`: from -1 (slid back) up to 0 (the longest lap's top, the rest
// level itself). It never rises above rest, so the water and whatever floats
// on it stay where the place put them, and only the edge moves.
float swash_height(vec2 p, float t) {
	vec2 l = swash_lap(p, t);
	return swash_reach(p, l.x) * swash_shape(l.y) - 1.0;
}

// 1 while the water runs up, 0 while it slides back.
float swash_rising(vec2 p, float t) {
	float f = swash_lap(p, t).y;
	return 1.0 - smoothstep(SWASH_WAVE.w * 0.7, SWASH_WAVE.w, f);
}

// The top of the last lap (in units of `swash`, as swash_height) and the
// seconds since the water began to slide back from it.
vec2 swash_last(vec2 p, float t) {
	vec2 l = swash_lap(p, t);
	float lap = l.y >= SWASH_WAVE.w ? l.x : l.x - 1.0;
	float since = (l.y >= SWASH_WAVE.w ? l.y - SWASH_WAVE.w : l.y + 1.0 - SWASH_WAVE.w) * SWASH_WAVE.x;
	return vec2(swash_reach(p, lap) - 1.0, since);
}
