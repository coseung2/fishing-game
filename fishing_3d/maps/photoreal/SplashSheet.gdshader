shader_type spatial;
// renderer: forward_plus
// The sheet of water a splash throws up (Splash.gd): every point of it left
// the surface at its own moment and flies its own arc, so the wall rises, leans
// out, scallops at the rim, thins, tears open and falls back. SplashDrops
// follows the same arcs from where it tears.
// UV.x runs round it, UV.y from the water (0) to the rim (1).
// The lip that rolls out over itself and the bright bevel of a torn edge follow
// David Xu's water-shader-lab (github.com/dxu/water-shader-lab, sheets.mjs).
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
uniform float age = 9.0; // seconds
uniform float feed = 0.1; // seconds the surface goes on giving water
uniform float base = 0.08; // metres, the ring it leaves from
uniform float up = 1.6; // metres a second
uniform float out_ = 0.6;
uniform float seed = 0.0;
uniform vec2 lean = vec2(0.0); // more on the side it was struck towards
varying float flown;
varying float left_at;
varying float height;
float h(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + 1.0), f.x), f.y); }
// Even noise round the ring, whatever its size.
float round_it(float a, float k, float s) { return n(vec2(cos(a), sin(a)) * k + s + seed); }

void vertex() {
	float a = UV.x * TAU;
	vec2 way = vec2(cos(a), sin(a));
	float given = min(age, feed);
	left_at = (1.0 - UV.y) * given;
	float s = max(age - left_at, 0.0);
	float late = left_at / feed;
	float finger = 0.42 + 0.62 * round_it(a, 1.1, 3.0) + 0.62 * pow(round_it(a, 5.4, 11.0), 2.0) * (1.0 - 0.6 * late);
	float tilt = 1.0 + dot(way, lean);
	float rise = up * finger * tilt * (1.0 - 0.62 * late);
	float run = out_ * (0.85 + 0.3 * round_it(a, 2.1, 29.0)) * tilt * (1.0 - 0.25 * late);
	// The leading lip is thrown wider and lower and turns over.
	float roll = exp(-late * 9.0) * step(0.001, UV.y);
	rise *= 1.0 - 0.155 * roll;
	run += out_ * 0.34 * roll;
	height = rise * s - 4.905 * s * s;
	float r = base + run * s + 0.10 * base * sin(a * 3.0 + seed);
	VERTEX = vec3(way.x * r, height, way.y * r);
	flown = s;
}

void fragment() {
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(face, VIEW) < 0.0) face = -face;
	float a = UV.x * TAU;
	// Thinner the longer it has flown; it opens in holes that run together.
	vec2 q = vec2(UV.x * 26.0, left_at * 46.0 + UV.y * 2.2);
	float web = n(q + seed) * 0.55 + n(q * 2.3 - seed) * 0.30 + n(q * 5.1 + 7.0) * 0.15;
	float torn = smoothstep(0.015, 0.22, flown * (1.0 + 0.9 * UV.y));
	float whole = smoothstep(torn * 0.86 - 0.12, torn * 0.86 + 0.05, web);
	float edge = whole * (1.0 - smoothstep(torn * 0.86 + 0.02, torn * 0.86 + 0.16, web)) * step(0.02, torn);
	float rim = smoothstep(0.90, 0.99, UV.y);
	// Ropes of water run up through it.
	float rope = pow(n(vec2(UV.x * 40.0 + seed, UV.y * 1.6 - age * 3.0)), 2.0);
	// Surface tension rounds the wet edge of a tear: it catches a thin line.
	vec2 g = vec2(dFdx(web), dFdy(web));
	vec3 bevel = vec3(-g, 0.0) / max(length(g), 0.0001) * max(edge, rim);
	NORMAL = normalize(face + bevel * 1.1 + TANGENT * (n(q * 1.7) - 0.5) * 0.9 + BINORMAL * (n(q * 1.7 + 19.0) - 0.5) * 0.7);
	float graze = pow(1.0 - clamp(dot(face, VIEW), 0.0, 1.0), 2.0);
	float body = 0.04 + 0.20 * rope + 0.34 * graze + 0.40 * max(edge * edge, rim * 0.7);
	ALBEDO = mix(vec3(0.46, 0.55, 0.56), vec3(0.90, 0.95, 0.97), clamp(max(edge, rim) + rope * 0.35, 0.0, 1.0));
	BACKLIGHT = vec3(0.45, 0.50, 0.50);
	ROUGHNESS = 0.08;
	SPECULAR = 0.7;
	ALPHA = clamp(body, 0.0, 0.92) * whole * smoothstep(-0.01, 0.015, height) * (1.0 - smoothstep(0.55, 0.85, flown));
}
