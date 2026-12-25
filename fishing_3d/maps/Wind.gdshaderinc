// Shared wind for the newer places. MapBase.wind_gust() in GDScript is the
// same function, so flags, boats and grass agree on when a gust arrives.
// gust = 0 turns all of it off (the reservoir's legacy sway stays as it was).
// Every name inside a function here starts with w_ where a shader might have a
// uniform of it: Godot gives a local or an argument the uniform's value when
// their names are the same (tests/ShaderNamesTrial.gd).
uniform float gust = 0.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);
float w_hash(float x) { return fract(sin(x * 127.1) * 43758.5453); }
float w_noise(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(w_hash(i), w_hash(i + 1.0), f); }
// Gust envelope 0..1. Three octaves of value noise, rolling across the map
// downwind, so a gust visibly travels through a stand of reeds.
float wind_gust(vec3 wp, float t) {
	float s = t * 0.32 - dot(wp.xz, normalize(wind_dir)) * 0.04;
	return clamp(w_noise(s) * 0.62 + w_noise(s * 2.3 + 7.0) * 0.28 + w_noise(s * 5.3 + 3.0) * 0.1, 0.0, 1.0);
}
// Horizontal push in metres for a fully bent tip. Each plant gets its own
// flutter phase from where it stands, and flutters faster in a gust.
vec2 wind_push(vec3 wp, float t, float w_stiffness) {
	float g = wind_gust(wp, t);
	float phase = w_hash(floor(wp.x * 3.0) + floor(wp.z * 3.0) * 57.0) * 6.283;
	// A gust makes it flutter harder, never faster: a frequency that followed
	// g would be multiplied by the whole time played, and jitter within minutes.
	float w_flutter = sin(t * 2.9 + phase) * (0.25 + 0.35 * g) + sin(t * 4.3 + phase * 2.0) * 0.08 * g;
	return normalize(wind_dir) * gust * (0.2 + g) * (1.0 + w_flutter) / w_stiffness;
}

// --- One plant's own answer to the wind ---------------------------------------
// The wind is one thing for the whole place; what a plant makes of it is its
// own. From where it stands each takes four numbers, and from them how late it
// feels a gust, how fast it swings (short ones quicker, as they do), how far
// it gives and which way its stem would rather lean. It leans while the gust
// lasts, rings at its own pace on three beats that never line up, and swings
// across the wind as well as along it, so its tip draws loops, not a line.
vec4 wind_own(vec2 root) {
	vec4 p = fract(root.xyxy * vec4(0.1031, 0.1030, 0.0973, 0.1099) * 37.0);
	p += dot(p, p.wzxy + 33.33);
	return fract((p.xxyz + p.yzzw) * p.zywx);
}
// Gusts come in patches: cat's paws a few metres across, drifting downwind.
float wind_patch(vec2 at, float t) {
	vec2 q = (at - normalize(wind_dir) * t * 1.9) * 0.17;
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	float a = w_hash(i.x + i.y * 57.0), b = w_hash(i.x + 1.0 + i.y * 57.0);
	float c = w_hash(i.x + (i.y + 1.0) * 57.0), d = w_hash(i.x + 1.0 + (i.y + 1.0) * 57.0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
// tall: the whole plant's height in metres, the same at every vertex (a beat
// that changed along the stem would shear it apart as time runs). Metres of push for a fully bent tip, like wind_push().
vec2 wind_sway(vec3 root, float tall, float t, float w_stiffness) {
	vec4 own = wind_own(root.xz);
	float late = t - 0.1 - own.x * 2.4;
	float g = wind_gust(root, late) * (0.45 + 1.1 * wind_patch(root.xz, late));
	float beat = 3.0 / pow(max(tall, 0.12), 0.3) * mix(0.7, 1.4, own.y);
	float p = own.z * 6.2832;
	float ring = 0.55 * sin(t * beat + p) + 0.30 * sin(t * beat * 1.37 + p * 2.3) + 0.25 * sin(t * beat * 0.41 + p * 0.7);
	float across = 0.6 * sin(t * beat * 0.83 + p * 1.7) + 0.4 * sin(t * beat * 1.21 + p * 3.1);
	float turn = (own.w - 0.5) * 1.1;
	vec2 w = normalize(wind_dir);
	vec2 dir = vec2(w.x * cos(turn) - w.y * sin(turn), w.x * sin(turn) + w.y * cos(turn));
	float w_lean = 0.14 + g * (0.85 + 0.95 * ring) + 0.17 * ring;
	return (dir * w_lean + vec2(-dir.y, dir.x) * across * (0.10 + 0.62 * g)) * mix(0.62, 1.45, fract(own.x + own.w)) * gust / w_stiffness;
}
// A tall weed gives way to whoever stands in it: rooted within `reach` metres
// of the eye (seen from above) it leans off, its head the most, and so nothing
// hangs a hand's breadth before the face. h: metres over its root.
vec3 make_way(vec3 root, vec3 w_eye, float h, float w_reach) {
	vec2 off = root.xz - w_eye.xz;
	float d = length(off);
	if (w_reach <= 0.0 || d >= w_reach) return vec3(0.0);
	float give = (w_reach - d) * smoothstep(0.0, 1.5, h) * 1.1;
	return vec3(off / max(d, 0.05) * give, -give * give * 0.45).xzy;
}
// A bough's rise and fall: every one on its own beat (id: its own number).
float wind_bough(vec3 at, float id, vec3 root, float t) {
	float p = dot(at, vec3(0.9, 1.3, 0.7)) + id * 6.2832;
	float g = wind_gust(at, t);
	float pace = 1.0 + 0.7 * wind_own(root.xz).y;
	return (0.65 * sin(t * pace * 1.5 + p) + 0.35 * sin(t * pace * 2.33 + p * 1.9)) * (0.4 + g) * gust;
}
