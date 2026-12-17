// Shared wind for the newer places. MapBase.wind_gust() in GDScript is the
// same function, so flags, boats and grass agree on when a gust arrives.
// gust = 0 turns all of it off (the reservoir's legacy sway stays as it was).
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
vec2 wind_push(vec3 wp, float t, float stiffness) {
	float g = wind_gust(wp, t);
	float phase = w_hash(floor(wp.x * 3.0) + floor(wp.z * 3.0) * 57.0) * 6.283;
	float flutter = sin(t * (1.7 + g * 2.6) + phase) * (0.25 + 0.35 * g) + sin(t * 4.3 + phase * 2.0) * 0.08 * g;
	return normalize(wind_dir) * gust * (0.2 + g) * (1.0 + flutter) / stiffness;
}
