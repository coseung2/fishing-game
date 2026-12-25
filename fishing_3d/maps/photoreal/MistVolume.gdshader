shader_type fog;
// The hour's light: 1 on a clear day (WeatherLook.gd).
global uniform vec3 day_light;
// renderer: forward_plus
// Photoreal tier only: drifting mist as real volume (FogVolume) in place of
// the web tier's flat Mist.gdshader sheets. Density follows a drifting 3D
// noise, thins toward the volume's edges and its top, and the sun lights it
// through the scene's volumetric fog, so shafts and soft edges come for free.
uniform vec3 tint : source_color = vec3(0.90, 0.93, 0.93);
uniform float density = 0.12;
uniform float scale = 0.08;
uniform vec3 drift = vec3(0.04, 0.0, 0.015);
// 0 = even through the height, 1 = all of it pooled at the bottom.
uniform float pool = 0.7;
uniform float edge = 0.3;
// Sky light the droplets scatter on their own: without it mist in the shade
// of a valley reads as a dark grey smudge rather than pale air.
uniform float glow = 0.5;
// How torn the layer is: its top rises and sinks and it opens in gaps from
// place to place (0 keeps an even sheet).
uniform float ragged = 0.0;

float h3(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float n3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * n3(p);
		p = p * 2.03 + 17.1;
		a *= 0.5;
	}
	return v;
}

void fog() {
	vec3 p = WORLD_POSITION * scale + drift * TIME;
	float wisps = smoothstep(0.38, 0.78, fbm3(p) + 0.35 * fbm3(p * 2.7 - drift * TIME * 1.6));
	// SDF is negative inside: fade over the outer part of the smallest side.
	float reach = max(0.001, min(SIZE.x, min(SIZE.y, SIZE.z)) * 0.5 * edge);
	float inside = clamp(-SDF / reach, 0.0, 1.0);
	// Fades in off the bottom face (no hard layer on the water surface, which
	// the transparent water would show as a pale sheet) and thins upward.
	float height = smoothstep(0.0, 0.3, UVW.y) * mix(1.0, 1.0 - smoothstep(0.25, 1.0, UVW.y), pool);
	if (ragged > 0.0) {
		vec2 q = WORLD_POSITION.xz * 0.115 + drift.xz * TIME * 0.6;
		float lie = n3(vec3(q, 3.0)) * 0.62 + n3(vec3(q * 2.7 + 5.0, TIME * 0.03)) * 0.38;
		float top = mix(1.0, smoothstep(0.30, 0.78, lie) * 1.15, ragged);
		height = smoothstep(0.0, 0.10, UVW.y) * (1.0 - smoothstep(top * 0.25, max(top, 0.02), UVW.y));
		height *= mix(1.0, smoothstep(0.34, 0.60, lie), ragged);
	}
	DENSITY = density * wisps * inside * height;
	ALBEDO = tint;
	EMISSION = tint * glow * day_light;
}
