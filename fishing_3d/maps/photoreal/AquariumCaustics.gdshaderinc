// The moving net of light a rippled surface throws on the tank floor and
// everything standing on it: cell borders of two drifting point fields.
vec2 caustic_hash(vec2 p) {
	vec2 q = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(q) * 43758.5453);
}

float caustic_cells(vec2 p, float t) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float first = 8.0;
	float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = 0.5 + 0.42 * sin(t + 6.2831 * caustic_hash(i + g));
			float d = length(g + o - f);
			if (d < first) {
				second = first;
				first = d;
			} else if (d < second) {
				second = d;
			}
		}
	}
	return second - first;
}

// 0 in the dark cells, up to 1 along the bright threads.
float caustic(vec2 p, float t) {
	vec2 warp = vec2(sin(p.y * 2.1 + t * 0.6), cos(p.x * 1.7 - t * 0.5)) * 0.18;
	float a = 1.0 - smoothstep(0.0, 0.36, caustic_cells((p + warp) * 2.9, t * 0.9));
	float b = 1.0 - smoothstep(0.0, 0.45, caustic_cells((p - warp) * 2.1 + vec2(3.1, 1.7), -t * 0.7));
	return clamp(a * a * 0.6 + a * b, 0.0, 1.0);
}
