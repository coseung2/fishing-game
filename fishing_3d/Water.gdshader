shader_type spatial;
render_mode unshaded;

const vec2 WIND = vec2(0.92848, 0.37139);
varying vec3 wp;
uniform sampler2D surface : filter_linear, repeat_disable;
uniform vec3 ring = vec3(0.0, 0.0, 10.0);
// Per-place water. The defaults are the Sanbit reservoir's, unchanged.
uniform vec3 deep = vec3(0.055, 0.135, 0.135);
uniform vec3 shallow = vec3(0.047, 0.122, 0.131);
uniform vec3 reflect_far = vec3(0.83, 0.91, 0.92);
uniform vec3 reflect_near = vec3(0.86, 0.93, 0.94);
// Current in metres per second (rivers) and swell height in metres (sea).
uniform vec2 flow = vec2(0.0);
uniform float swell = 0.0;
// The swell runs on the place's own clock, set each frame by MapBase, so the
// bobber, the floats and the ripples (MapBase.swell_at) ride the drawn waves.
// TIME starts with the engine and stops while the window is minimised.
uniform float swell_time = 0.0;
// How much of the bed shows through close water: 0 tea-dark, 1 the default.
uniform float murk = 1.0;
// How much of the bed shows through at all: 1 for clear lakes, low for
// blackwater and silty rivers.
uniform float clarity = 1.0;
// Photoreal tier only: metres of water over which the surface fades in from
// the shore, and how much a lapping wet line shows at the edge.
uniform float shore_fade = 1.4;
uniform float shore_foam = 0.35;
// Photoreal tier only (set by MapBase when scanned): the wind-wave lattice
// and screen-space reflection wobble are screen-space tricks tuned for the
// web; on Forward+ the mirror reflection and depth fade carry the surface.
uniform float photoreal = 0.0;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
uniform sampler2D bed_depth : hint_depth_texture, filter_nearest;
// Photoreal tier: scales the wind chop and the reflected-sky banding. 1.0
// (default) keeps the old water; places set calmer values in their spec air.
uniform float wave_strength = 1.0;
// The colours above are authored for Compatibility's sRGB output.
vec3 lin(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}
#endif

float h(vec2 p) {
	vec3 q = fract(p.xyx * 0.1031);
	q += dot(q, q.yzx + 33.33);
	// Back under 1 before the last product: it stays small, so the GPU's
	// float32 and MapBase's float64 copy (_s_hash) round it the same way.
	q = fract(q);
	return fract((q.x + q.y) * q.z);
}

float n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x),
		mix(h(i + vec2(0.0, 1.0)), h(i + 1.0), f.x), f.y);
}

// A sum of wave trains in different directions and lengths, each bent by
// noise. One train alone draws straight parallel crests (the old look: the
// same 0.4 m stripes running one way across every lake); several crossing
// trains and a warped domain read as a real wind-roughened surface. Each
// train fades out before it gets finer than a pixel.
const float WAVE_ANGLE[5] = float[](-0.95, -0.42, 0.0, 0.47, 1.02);
const float WAVE_K[5] = float[](8.3, 11.9, 15.5, 19.7, 25.1);
const float WAVE_A[5] = float[](0.2, 0.24, 0.26, 0.18, 0.12);
float waves(vec2 x, float t, float l, out float slope) {
	vec2 warp = vec2(n(x * 0.43 + vec2(t * 0.21, 3.1)), n(x * 0.43 + vec2(7.7, -t * 0.17))) - 0.5;
	x += warp * 1.1;
	float sum = 0.0;
	slope = 0.0;
	for (int i = 0; i < 5; i++) {
		float a = WAVE_ANGLE[i];
		vec2 d = vec2(WIND.x * cos(a) - WIND.y * sin(a), WIND.x * sin(a) + WIND.y * cos(a));
		float k = WAVE_K[i];
		float ph = k * dot(x, d) - TIME * 2.16 * sqrt(k / 15.5) + 1.45 * l + float(i) * 1.7;
		float res = 1.0 - smoothstep(0.55, 1.65, fwidth(ph));
		// Each train swells and fades across the water, so crests come in
		// patches instead of running unbroken to the far shore.
		float spread = 0.55 + 0.9 * n(x * 0.21 + vec2(float(i) * 5.3, t * 0.13));
		sum += sin(ph) * WAVE_A[i] * res * spread;
		slope += cos(ph) * WAVE_A[i] * res * spread;
	}
	return sum;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (swell > 0.0) {
		// Three swells from different bearings, their height varying across
		// the sea, so the rolls never line up into a regular corrugation.
		float m = 0.65 + 0.7 * n(wp.xz * 0.013 + vec2(swell_time * 0.02, 0.0));
		float s = (sin(dot(wp.xz, vec2(0.11, 0.19)) - swell_time * 0.9) * 0.5
			+ sin(dot(wp.xz, vec2(-0.23, 0.07)) - swell_time * 1.3) * 0.3
			+ sin(dot(wp.xz, vec2(0.05, -0.29)) - swell_time * 1.7 + 2.0 * n(wp.xz * 0.031)) * 0.2) * m;
		VERTEX.y += swell * s;
		wp.y += swell * s;
	}
}

void fragment() {
	vec3 deep_c = deep;
	vec3 shallow_c = shallow;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	deep_c = lin(deep);
	shallow_c = lin(shallow);
#endif
	vec3 from_eye = wp - CAMERA_POSITION_WORLD;
	float eye_distance = length(from_eye);
	float look_y = from_eye.y / max(eye_distance, 0.0001);
	float downward = clamp(-look_y, 0.0, 1.0);
	float near_water = 1.0 - smoothstep(6.0, 24.0, eye_distance);
	vec2 drift = wp.xz - flow * TIME;
	// Grain stretched along the wind (as wind-roughened water looks), not
	// along the world axes, where it lined up into horizontal streaks.
	vec2 p = vec2(dot(drift, WIND), dot(drift, vec2(-WIND.y, WIND.x))) * vec2(2.4, 4.1);
	float t = TIME * 0.36;
	float f = n(p + t) - 0.5;
	float g = n(p * 2.37 - t * 1.5) - 0.5;
	float l = n(p * 0.36 + vec2(t * 0.76, -t)) - 0.5;

	// World-anchored crests from crossing wave trains (see waves()).
	float along = dot(drift, WIND);
	float across = dot(drift, vec2(-WIND.y, WIND.x));
	float wind_slope;
	float wind_wave = waves(drift, t, l, wind_slope);
	wind_slope *= 0.84 + 0.38 * l;
	float wav = 1.0;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	wav = wave_strength;
	wind_wave *= wav;
	wind_slope *= wav;
#endif

	// Keep the gameplay ring's spread, lifetime, and signal strength.
	float dist = length(wp.xz - ring.xy) - ring.z * 1.23;
	float ripple = sin(dist * 21.0) * exp(-abs(dist) * 3.0) * (1.0 - smoothstep(0.0, 3.0, ring.z));
	vec2 legacy_offset = vec2(g * 0.009 * wav, 0.043 * (wav * (f + 0.55 * g + 0.7 * l) + 0.59 * ripple));
	vec2 wind_offset = vec2(wind_slope * 0.004, 0.014 * wind_slope + 0.043 * 0.59 * ripple);
	vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y)
		+ mix(legacy_offset * mix(1.0, 0.35, photoreal), wind_offset * mix(1.0, 0.3, photoreal), near_water) * smoothstep(0.0, 0.16, downward);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if (photoreal > 0.0) {
		// Long, slow swells bend the mirror image into ripples on the
		// photoreal tier, so reflections of rocks and hills are not glass.
		vec2 swell_uv = vec2(
			sin(across * 0.8 + l * 3.0 + TIME * 0.6) * 0.007 + g * 0.014,
			sin(along * 0.55 + f * 2.0 - TIME * 0.8) * 0.018 + (l + 0.35 * g) * 0.040);
		uv += swell_uv * smoothstep(0.0, 0.22, downward);
	}
#endif
	vec3 refl = texture(surface, clamp(uv, vec2(0.002), vec2(0.998))).rgb;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if (photoreal > 0.0) {
		// Photoreal tier: a five-tap soft reflection, so mirrored rocks and
		// hills break up into ripples instead of a hard glass silhouette.
		vec2 px = vec2(0.0018, 0.0042);
		vec3 ra = texture(surface, clamp(uv + px * vec2(1.0, 0.3), vec2(0.002), vec2(0.998))).rgb;
		vec3 rb = texture(surface, clamp(uv - px * vec2(1.0, 0.3), vec2(0.002), vec2(0.998))).rgb;
		vec3 rc = texture(surface, clamp(uv + px * vec2(-0.6, 1.0), vec2(0.002), vec2(0.998))).rgb;
		vec3 rd = texture(surface, clamp(uv - px * vec2(-0.6, 1.0), vec2(0.002), vec2(0.998))).rgb;
		refl = mix(refl, (refl * 2.0 + ra + rb + rc + rd) / 6.0, 0.9);
	}
#endif

	float fresnel = pow(1.0 - abs(look_y), 3.0);
	vec3 far_color = mix(deep_c, refl * reflect_far,
		0.38 + 0.53 * fresnel) + 0.028 * (f + l + g) * mix(1.0, 0.45, photoreal);
	vec3 near_color = mix(shallow_c, refl * reflect_near,
		0.30 + 0.59 * fresnel);
	float crest = smoothstep(0.70, 0.96, wind_wave);
	near_color += (vec3(0.004, 0.008, 0.008) * wind_wave
		+ vec3(0.006, 0.010, 0.011) * crest * (0.93 + 0.28 * l)) * mix(1.0, 0.12, photoreal);

	// See more of the existing bed only while looking down into nearby water.
	// This is the existing transparent surface, not a depth/refraction pass.
	float close_transmission = near_water * smoothstep(0.24, 0.68, downward) * murk;
	ALPHA = 1.0 - (0.22 - 0.21 * fresnel + 0.145 * close_transmission) * clarity;
	ALBEDO = mix(far_color, near_color, near_water) + 0.073 * ripple;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Water thickness along the view ray from the depth of the bed behind it:
	// thin water at the shore turns clear and shows the stones, so the
	// waterline follows the ground smoothly instead of the mesh's facets,
	// and a faint wet line laps at the very edge.
	float bed_z = texture(bed_depth, SCREEN_UV).r;
	vec4 bed = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, bed_z, 1.0);
	bed.xyz /= bed.w;
	float thick = max(length(bed.xyz) - length(VERTEX), 0.0);
	float body = smoothstep(0.0, shore_fade, thick);
	float lap = (1.0 - smoothstep(0.02, 0.22, thick)) * (0.55 + 0.45 * sin(TIME * 1.4 + dot(wp.xz, vec2(0.7, 0.45)) + 3.0 * l));
	ALBEDO = mix(ALBEDO, vec3(0.78, 0.8, 0.78), lap * shore_foam);
	ALPHA = ALPHA * mix(0.12, 1.0, body) + lap * shore_foam * 0.5;
	ALPHA = clamp(ALPHA, 0.0, 1.0);
#endif
}
