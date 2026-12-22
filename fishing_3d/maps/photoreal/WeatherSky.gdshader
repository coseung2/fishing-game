shader_type sky;
// renderer: forward_plus
// The place's photographed sky, taken through the day and the weather by
// WeatherLook.gd: dimmed and tinted by the hour, closed over by a cloud deck,
// lit at the horizon where the sun goes down, with stars when it is clear.
uniform sampler2D pano : filter_linear, hint_default_black;
uniform float energy = 1.0;
uniform vec3 tint = vec3(1.0);
uniform float deck = 0.0;
uniform vec3 deck_colour = vec3(0.5);
uniform vec3 glow = vec3(0.0);
// Toward the sun, on the horizon, in world space.
uniform vec3 glow_to = vec3(0.0, 0.0, -1.0);
uniform float stars = 0.0;

float h1(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h1(i), h1(i + vec3(1, 0, 0)), f.x), mix(h1(i + vec3(0, 1, 0)), h1(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h1(i + vec3(0, 0, 1)), h1(i + vec3(1, 0, 1)), f.x), mix(h1(i + vec3(0, 1, 1)), h1(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void sky() {
	vec3 c = texture(pano, SKY_COORDS).rgb * energy;
	float up = max(EYEDIR.y, 0.0);
	if (deck > 0.0) {
		// Low cloud: heavy rolls overhead, drawn together toward the horizon.
		vec3 q = vec3(EYEDIR.xz / (up + 0.22) * 1.4, 0.0);
		float roll = n3(q) * 0.55 + n3(q * 2.3 + 5.0) * 0.28 + n3(q * 5.1 + 9.0) * 0.17;
		vec3 low = deck_colour * (0.62 + 0.62 * roll) * mix(1.12, 0.86, smoothstep(0.0, 0.7, up));
		c = mix(c, low, deck);
	}
	c *= tint;
	float toward = max(dot(normalize(EYEDIR * vec3(1.0, 1.6, 1.0)), glow_to), 0.0);
	c += glow * (0.35 * exp(-up * 7.0) + (0.9 * pow(toward, 4.0) + 1.6 * pow(toward, 26.0)) * exp(-up * 3.2)) * (0.55 + 0.45 * dot(c, vec3(1.2)));
	if (stars > 0.0 && EYEDIR.y > 0.0 && !AT_CUBEMAP_PASS) {
		vec3 q = EYEDIR * 210.0;
		vec3 cell = floor(q);
		float s = h1(cell);
		float d = length(fract(q) - 0.5);
		c += vec3(0.9, 0.95, 1.0) * step(0.9965, s) * smoothstep(0.42, 0.05, d) * (0.25 + 0.75 * h1(cell + 7.0)) * stars * smoothstep(0.0, 0.25, up);
	}
	COLOR = c;
}
