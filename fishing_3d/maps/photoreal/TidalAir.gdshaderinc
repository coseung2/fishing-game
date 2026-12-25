// The evening air over the mudflat: how bright and what colour it is each way
// one looks. The sky (TidalSky.gdshader) and the far hills (TidalFar.gdshader)
// both read it, so a hill fades into the very sky behind it. Yellow and orange
// lie round the sun only; the sky across from it is blue and violet, with a
// dull rose belt over the grey of the coming night.
#include "res://maps/photoreal/SkyWeather.gdshaderinc"

uniform vec3 sun_to = vec3(0.2, 0.17, -0.96);
// How far the hour has gone from evening to broad day, and to night.
uniform float noon = 0.0;
uniform float dark = 0.0;

vec3 ramp(float up, vec3 a, vec3 b, vec3 c, vec3 d) {
	vec3 v = mix(a, b, smoothstep(0.0, 0.13, up));
	v = mix(v, c, smoothstep(0.08, 0.42, up));
	return mix(v, d, smoothstep(0.32, 0.95, up));
}

vec3 open_air(vec3 dir) {
	float up = max(dir.y, 0.0);
	vec2 flat_dir = dir.xz / max(length(dir.xz), 0.001);
	vec2 flat_sun = sun_to.xz / max(length(sun_to.xz), 0.001);
	float side = clamp(0.5 + 0.5 * dot(flat_dir, flat_sun), 0.0, 1.0);
	vec3 warm = ramp(up, vec3(0.98, 0.50, 0.20), vec3(0.88, 0.60, 0.34), vec3(0.42, 0.45, 0.48), vec3(0.115, 0.180, 0.310));
	vec3 cool = ramp(up, vec3(0.205, 0.215, 0.300), vec3(0.350, 0.285, 0.350), vec3(0.205, 0.245, 0.375), vec3(0.090, 0.150, 0.290));
	vec3 across = ramp(up, vec3(0.500, 0.370, 0.310), vec3(0.440, 0.390, 0.380), vec3(0.235, 0.290, 0.390), vec3(0.100, 0.165, 0.300));
	vec3 evening = side > 0.5 ? mix(across, warm, pow(side * 2.0 - 1.0, 1.7)) : mix(cool, across, smoothstep(0.0, 1.0, side * 2.0));
	float off = acos(clamp(dot(dir, sun_to), -1.0, 1.0));
	evening += vec3(1.0, 0.66, 0.34) * (0.42 * exp(-off * 4.2) + 1.1 * exp(-off * 15.0));
	vec3 day = ramp(up, vec3(0.60, 0.66, 0.70), vec3(0.44, 0.56, 0.70), vec3(0.20, 0.34, 0.58), vec3(0.075, 0.165, 0.390));
	day += vec3(1.0, 0.94, 0.84) * (0.22 * exp(-off * 3.2) + 0.9 * exp(-off * 16.0));
	vec3 night = ramp(up, vec3(0.105, 0.120, 0.150), vec3(0.070, 0.088, 0.125), vec3(0.036, 0.050, 0.085), vec3(0.016, 0.026, 0.055));
	return mix(mix(evening, day, noon), night, dark);
}
