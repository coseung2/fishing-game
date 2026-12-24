shader_type sky;
// renderer: forward_plus
// A clear late-October evening over the West Sea: the air of
// TidalAir.gdshaderinc, the sun low in its own haze, thin high cloud combed by
// the wind and a few flat bars of it lying along the horizon, lit from under.
#include "res://maps/photoreal/TidalAir.gdshaderinc"
// Read by WeatherLook for the cloud that closes the sky.
uniform vec3 cloud_dark = vec3(0.42, 0.42, 0.46);
uniform float wisps = 1.0;

float n2(vec2 p) { return n3(vec3(p, 3.7)); }

float combed(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 6; i++) {
		v += n2(p) * a;
		p = mat2(vec2(1.62, 1.18), vec2(-1.18, 1.62)) * p + 3.1;
		a *= 0.52;
	}
	return v;
}

void sky() {
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	vec3 c = open_air(dir);
	float off = acos(clamp(dot(dir, sun_to), -1.0, 1.0));
	float side = clamp(0.5 + 0.5 * dot(dir.xz / max(length(dir.xz), 0.001), normalize(sun_to.xz)), 0.0, 1.0);
	if (dir.y > 0.0) {
		// High ice cloud, drawn out in threads.
		vec2 q = dir.xz / (up + 0.10);
		q = mat2(vec2(0.82, 0.57), vec2(-0.57, 0.82)) * q;
		q += 0.55 * vec2(n2(q * 0.5 + 9.0), n2(q * 0.5 + 31.0));
		float thread = combed(q * vec2(0.42, 1.9) + 11.0) * 0.6 + combed(q * vec2(1.3, 6.5)) * 0.4;
		float veil = smoothstep(0.50, 0.86, thread) * smoothstep(0.36, 0.62, n2(q * 0.32 + 5.0)) * smoothstep(0.035, 0.22, up);
		vec3 lit = mix(vec3(0.48, 0.42, 0.48), vec3(1.15, 0.80, 0.52), pow(side, 2.2));
		lit = mix(lit, vec3(0.92, 0.94, 0.98), noon);
		lit = mix(lit, vec3(0.06, 0.07, 0.10), dark);
		c = mix(c, lit * (0.85 + 0.5 * exp(-off * 3.0)), veil * 0.55 * wisps);
		// Low bars near the horizon: dark in the middle, burning underneath.
		vec2 b = vec2(atan(dir.x, -dir.z) * 3.2, up * 42.0);
		b.y += 0.7 * n2(vec2(b.x * 1.7, 4.0));
		float bar = combed(vec2(b.x * 0.55 + 2.0, b.y * 0.62));
		float sit = smoothstep(0.030, 0.055, up) * (1.0 - smoothstep(0.10, 0.17, up));
		float body = smoothstep(0.545, 0.70, bar) * sit * smoothstep(0.35, 0.6, n2(vec2(b.x * 0.5 + 60.0, 1.0)));
		float under = smoothstep(0.545, 0.62, bar) - smoothstep(0.62, 0.75, bar);
		vec3 bar_c = mix(vec3(0.27, 0.24, 0.31), vec3(0.62, 0.36, 0.25), pow(side, 3.0));
		bar_c += vec3(1.0, 0.46, 0.18) * under * pow(side, 3.0) * 0.8;
		bar_c = mix(bar_c, vec3(0.62, 0.68, 0.75), noon);
		bar_c = mix(bar_c, vec3(0.05, 0.06, 0.085), dark);
		c = mix(c, bar_c, body * 0.72 * wisps);
	}
	if (!AT_CUBEMAP_PASS) {
		// Drawn round in the picture: toward its edges a wide lens would pull
		// a true circle in the sky out into an egg.
		vec3 ex = dFdx(EYEDIR), ey = dFdy(EYEDIR);
		vec3 to = sun_to / max(dot(sun_to, dir), 0.2) - dir;
		float xx = dot(ex, ex), xy = dot(ex, ey), yy = dot(ey, ey);
		vec2 b2 = vec2(dot(ex, to), dot(ey, to));
		vec2 pixels = vec2(yy * b2.x - xy * b2.y, xx * b2.y - xy * b2.x) / max(xx * yy - xy * xy, 1e-18);
		float widest = sqrt(0.5 * (xx + yy) + sqrt(max(0.25 * (xx - yy) * (xx - yy) + xy * xy, 0.0)));
		float disc = (1.0 - smoothstep(0.0080, 0.0096, length(pixels) * widest)) * step(off, 0.1);
		c = mix(c, mix(vec3(9.0, 5.2, 2.3), vec3(14.0, 12.5, 10.0), noon), disc * (1.0 - dark) * pow(1.0 - deck, 6.0));
	}
	COLOR = weathered(c * energy, dir, AT_CUBEMAP_PASS);
}
