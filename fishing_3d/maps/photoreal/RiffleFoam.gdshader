shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, diffuse_burley;
// renderer: forward_plus
// Broken water on a riffle: bubbles torn into lace and strung out downstream,
// lit like everything round it. Laid flat on the river; runs along UV.y, and
// its grain is in metres, so a wide patch is not a stretched one.
global uniform float rain_wet;
// 1 on a clear day; dims and warms with dusk/night like the water surface.
global uniform vec3 day_light;
uniform float speed = 1.1;
// How much of the patch is white, 0 to 1.
uniform float cover = 0.45;
uniform float opacity = 0.85;
varying vec3 wp;
// Where the river runs, on the ground.
uniform vec2 way = vec2(0.0, 1.0);

float h(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + 1.0), f.x), f.y); }
float lace(vec2 p) { return 1.0 - abs(2.0 * n(p) - 1.0); }

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float froth(vec2 p, float t) {
	// Two sheets a half life apart, so the pattern dies and is made again
	// instead of sliding by for ever.
	float sum = 0.0;
	for (int i = 0; i < 2; i++) {
		float life = fract(t * 0.35 + float(i) * 0.5);
		vec2 q = p - vec2(0.0, (life - 0.5) * speed * 1.6) + float(i) * 37.0 + floor(t * 0.35 + float(i) * 0.5) * 5.3;
		q += (vec2(n(q * 1.7), n(q * 1.7 + 9.0)) - 0.5) * 0.7;
		float big = n(q * vec2(1.3, 0.55)) * 0.62 + n(q * vec2(3.1, 1.4) + 4.0) * 0.38;
		float net = lace(q * vec2(5.5, 3.4)) * 0.55 + lace(q * vec2(12.0, 8.0) + 3.0) * 0.45;
		float w = smoothstep(1.0 - cover, 1.28 - cover * 0.7, big + (net - 0.5) * 0.55);
		// Lace: holes in it everywhere but where it is thickest.
		w *= smoothstep(mix(0.62, 0.15, w), mix(0.86, 0.45, w), net) * mix(0.45, 1.0, n(q * 34.0));
		sum += w * (1.0 - abs(life * 2.0 - 1.0));
	}
	return sum;
}

void fragment() {
	vec2 p = vec2(dot(wp.xz, vec2(-way.y, way.x)), dot(wp.xz, way));
	float w = froth(p, TIME);
	float edge = smoothstep(0.0, 0.32, UV.x) * smoothstep(1.0, 0.68, UV.x) * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.55, UV.y);
	// Torn along its edge, not faded out evenly.
	w *= smoothstep(0.12, 0.55, edge + (n(p * 1.9) - 0.5) * 0.5);
	// Downstream (UV.y -> 1) the lace breaks into scattered flecks instead of
	// stopping at a border.
	float tail = smoothstep(0.45, 1.0, UV.y);
	float scatter = n(p * vec2(2.6, 1.5) + vec2(7.0, floor(TIME * 0.22) * 3.1));
	scatter = scatter * 0.72 + n(p * vec2(6.5, 4.1) + 3.0) * 0.28;
	w *= mix(1.0, smoothstep(0.34, 0.92, scatter), tail);
	// Foam in shade is grey, not painted white, and follows the hour's light.
	ALBEDO = vec3(0.70, 0.73, 0.71) * day_light * 0.60;
	ROUGHNESS = 0.9;
	SPECULAR = 0.06;
	ALPHA = clamp(w * opacity * 0.9, 0.0, 0.85);
}
