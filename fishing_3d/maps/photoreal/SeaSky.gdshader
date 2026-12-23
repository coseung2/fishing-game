shader_type sky;
// renderer: forward_plus
// A late-summer sky over the open sea: the photographed clouds seen through
// a high thin veil, and low down through so many miles of damp air that they
// go out altogether and the horizon is lost. WeatherLook.gd takes it through
// the day and the weather like any other sky.
uniform sampler2D pano : filter_linear, repeat_enable, hint_default_black;
// How far the photograph is turned, in radians, so that its sun stands where
// the place's does. Turned here and not by the environment, whose rotation
// would carry the hour's own glow round with it.
uniform float turn = 0.0;
// The air at the horizon, and how fast it thins going up.
uniform vec3 low_air = vec3(0.50, 0.56, 0.62);
uniform float haze_high = 0.13;
// The high veil: its colour and how much of the sky it covers.
uniform vec3 veil = vec3(0.40, 0.45, 0.52);
uniform float veiled = 0.4;
// Toward the sun.
uniform vec3 sun_way = vec3(0.0, 0.6, 0.8);
uniform vec3 aureole = vec3(1.0, 0.93, 0.82);
uniform vec3 cloud_dark = vec3(0.5);
#include "SkyWeather.gdshaderinc"

void sky() {
	vec2 at = vec2(fract((atan(EYEDIR.x, -EYEDIR.z) + turn) / TAU), acos(clamp(EYEDIR.y, -1.0, 1.0)) / PI);
	vec3 c = min(textureLod(pano, at, 0.0).rgb, vec3(90.0));
	float up = max(EYEDIR.y, 0.0);
	float to_sun = max(dot(EYEDIR, sun_way), 0.0);
	// The sun shows through the veil as a wide soft glare.
	vec3 lit = veil * (1.0 + 0.9 * pow(to_sun, 6.0) + 3.2 * pow(to_sun, 60.0));
	c = mix(c, lit * mix(aureole, vec3(1.0), 1.0 - pow(to_sun, 3.0)), veiled * (1.0 - 0.35 * smoothstep(0.35, 0.95, up)));
	float side = max(dot(normalize(EYEDIR.xz + 1e-5), normalize(sun_way.xz + 1e-5)), 0.0);
	vec3 air = low_air * (1.0 + 0.34 * side * side) * mix(vec3(1.0), aureole, 0.35 * side);
	float thick = exp(-up / haze_high) * 0.985;
	c = mix(c, air, thick);
	COLOR = weathered(c * energy, EYEDIR, AT_CUBEMAP_PASS);
}
