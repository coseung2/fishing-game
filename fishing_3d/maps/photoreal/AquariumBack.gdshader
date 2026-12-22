shader_type spatial;
// The sheet behind a tank's back glass: deep water with the lamp's pool near
// the top and the soft, out-of-focus shapes of plants further in.
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

uniform float phase = 0.0;

varying vec3 model_pos;

void vertex() {
	model_pos = VERTEX;
}

float hash1(float n) {
	return fract(sin(n * 78.233 + 1.7) * 43758.5453);
}

// One blurred upright leaf rising from the bed.
float leaf(vec2 p, float x, float top, float width, float lean, float t) {
	float h = clamp((p.y + 1.7) / (top + 1.7), 0.0, 1.0);
	float center = x + lean * h * h + sin(h * 5.0 + t * 0.4 + x * 7.0) * 0.04 * h;
	float half_width = width * (1.0 - h * h);
	return (1.0 - smoothstep(half_width - 0.03, half_width + 0.05, abs(p.x - center))) * step(p.y, top);
}

void fragment() {
	vec2 p = model_pos.xy;
	float t = TIME + phase;
	float rise = smoothstep(-1.8, 1.3, p.y);
	vec3 color = mix(vec3(0.006, 0.022, 0.034), vec3(0.020, 0.092, 0.110), rise * rise);
	float pool = 1.0 - smoothstep(0.0, 1.0, length((p - vec2(0.15, 1.15)) / vec2(2.3, 1.9)));
	color += vec3(0.030, 0.110, 0.105) * pool * pool;
	float shade = 0.0;
	for (int i = 0; i < 16; i++) {
		float k = float(i);
		float side = i % 2 == 0 ? -1.0 : 1.0;
		float x = side * (1.05 + 1.15 * hash1(k + 3.1));
		shade = max(shade, leaf(p, x, -0.9 + 1.8 * hash1(k + 9.0), 0.035 + 0.04 * hash1(k + 4.0),
			(hash1(k + 6.0) - 0.5) * 0.5, t) * (0.45 + 0.4 * hash1(k + 2.0)));
	}
	color = mix(color, vec3(0.002, 0.020, 0.014), min(1.0, shade * 1.35));
	float glimmer = sin(p.x * 5.1 + sin(p.y * 3.0 + t * 0.6) * 1.4 + t * 0.35)
		* sin(p.x * 2.3 - p.y * 4.7 - t * 0.45);
	color += vec3(0.020, 0.055, 0.050) * smoothstep(0.45, 0.95, glimmer) * rise * rise;
	ALBEDO = color;
}
