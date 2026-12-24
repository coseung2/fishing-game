shader_type spatial;
// renderer: forward_plus
// The stars of a clear night (WeatherLook.gd), one card over the whole view and
// behind everything. Not part of the sky, because the water's mirror takes the
// sky's picture: stars are too faint to come back off ripples, and there they
// were a scatter of white grains. The mirror does not see this card's layer.
render_mode unshaded, blend_add, fog_disabled, depth_draw_never, shadows_disabled, cull_disabled;
uniform float stars = 0.0;
uniform float moon = 0.0;
uniform vec3 to_moon = vec3(0.0, 1.0, 0.0);
varying vec3 way;

float h1(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h1(i), h1(i + vec3(1, 0, 0)), f.x), mix(h1(i + vec3(0, 1, 0)), h1(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h1(i + vec3(0, 0, 1)), h1(i + vec3(1, 0, 1)), f.x), mix(h1(i + vec3(0, 1, 1)), h1(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// One star in some of the cells: a few bright, very many at the edge of sight.
// Never smaller than the picture can hold, only dimmer.
vec3 field(vec3 dir, float fine, float share, float bright, float seed) {
	vec3 q = dir * fine;
	vec3 cell = floor(q);
	float has = step(1.0 - share, h1(cell + seed));
	float size = pow(h1(cell + seed + 7.0), 5.0);
	vec3 at = vec3(h1(cell + seed + 1.3), h1(cell + seed + 2.7), h1(cell + seed + 4.1)) * 0.5 + 0.25;
	float px = max(length(fwidth(dir)) * fine * 0.72, 1e-4);
	float wide = max(px, mix(0.02, 0.10, size));
	float d = length(fract(q) - at);
	vec3 hue = mix(vec3(1.0, 0.84, 0.68), vec3(0.74, 0.84, 1.0), smoothstep(0.15, 0.75, h1(cell + seed + 9.0)));
	return hue * has * (1.0 - smoothstep(wide * 0.35, wide * 1.25, d)) * bright * mix(0.10, 1.0, size);
}

void vertex() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 1.0, 1.0);
	way = mat3(INV_VIEW_MATRIX) * (v.xyz / v.w);
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}

void fragment() {
	vec3 dir = normalize(way);
	// Thin toward the horizon, where there is most air to see them through.
	float clear = smoothstep(0.02, 0.45, dir.y);
	vec3 sky = field(dir, 120.0, 0.020, 1.0, 0.0) + field(dir, 210.0, 0.030, 0.34, 40.0);
	sky *= stars * clear * (1.0 - 0.55 * moon);
	if (moon > 0.0) {
		vec3 m = normalize(to_moon);
		float off = acos(clamp(dot(dir, m), -1.0, 1.0));
		float edge = length(fwidth(dir)) * 0.6;
		// A little past the half of a degree it is, as the eye makes it.
		float disc = 1.0 - smoothstep(0.0062 - edge, 0.0062 + edge, off);
		vec3 side = normalize(cross(m, vec3(0.0, 1.0, 0.0)));
		vec2 on = vec2(dot(dir, side), dot(dir, cross(side, m))) / 0.0062;
		float seas = smoothstep(0.42, 0.62, n3(vec3(on * 1.7 + 3.0, 1.0)) * 0.65 + n3(vec3(on * 4.1, 5.0)) * 0.35);
		sky = mix(sky, vec3(1.0, 0.97, 0.90) * mix(1.7, 1.15, seas), disc * moon);
		sky += vec3(0.50, 0.60, 0.78) * moon * (0.16 * exp(-off * 34.0) + 0.05 * exp(-off * 7.0)) * (1.0 - disc);
	}
	ALBEDO = sky;
}
