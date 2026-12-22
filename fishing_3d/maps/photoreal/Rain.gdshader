shader_type spatial;
// renderer: forward_plus
// Rain round the eye (WeatherLook.gd): every instance is one drop's streak,
// slanted by the same wind that moves the reeds.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://maps/Wind.gdshaderinc"
uniform vec3 eye = vec3(0.0);
uniform float amount = 0.0;
uniform vec3 light = vec3(0.5);
varying float seen;

float hh(float x) { return fract(sin(x * 91.7) * 43758.5453); }

void vertex() {
	float id = float(INSTANCE_ID) + 1.0;
	float r1 = hh(id * 1.13), r2 = hh(id * 1.7 + 3.1), r3 = hh(id * 2.9 + 7.7);
	float span = mix(5.0, 16.0, r3);
	float speed = mix(7.0, 9.5, r1);
	float down = mod(TIME * speed + r2 * 60.0, 12.0);
	float turn = floor((TIME * speed + r2 * 60.0) / 12.0);
	vec2 lean = normalize(wind_dir) * (0.05 + 0.16 * gust * wind_gust(eye, TIME));
	vec2 seat = (vec2(hh(id + turn * 7.1), hh(id * 2.3 + turn * 3.3)) * 2.0 - 1.0) * span;
	vec3 fall = normalize(vec3(lean.x, -1.0, lean.y));
	vec3 at = vec3(eye.x + seat.x, eye.y + 7.0, eye.z + seat.y) + fall * down;
	vec3 side = normalize(cross(fall, at - eye));
	float away = distance(at, eye);
	vec3 p = at + side * VERTEX.x * max(0.0011, away * 0.00045) - fall * VERTEX.y * mix(0.13, 0.24, r2);
	seen = step(r1 * 0.97 + 0.03, amount) * smoothstep(0.7, 2.2, away) * step(0.0, at.y);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(seen > 0.0 ? p : vec3(0.0, -99.0, 0.0), 1.0)).xyz;
}

void fragment() {
	ALBEDO = light;
	ALPHA = 0.42 * seen * smoothstep(1.0, 0.2, abs(UV.x * 2.0 - 1.0)) * smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.6, UV.y);
}
