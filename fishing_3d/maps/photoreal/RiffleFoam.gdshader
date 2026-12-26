shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, diffuse_burley;
// renderer: forward_plus
// Broken water on a riffle: bubbles torn into lace and strung out downstream,
// lit like everything round it. Laid flat on the river; runs along UV.y.
// The broken-water pattern is baked into one tileable texture (red broad
// sheets, green lace net, blue 1-3 cm bubbles, alpha scatter) so the fragment
// shader only samples it. Close up the along-flow stretch is cut to a third
// and a 1-3 cm grain breaks the edges; brightness and coverage stay as they were.
global uniform float rain_wet;
// 1 on a clear day; dims and warms with dusk/night like the water surface.
global uniform vec3 day_light;
uniform sampler2D foam_noise : repeat_enable, filter_linear_mipmap, hint_default_white;
uniform float speed = 1.1;
// How much of the patch is white, 0 to 1.
uniform float cover = 0.45;
uniform float opacity = 0.85;
// Where the river runs, on the ground.
uniform vec2 way = vec2(0.0, 1.0);
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// One drifting sheet of froth: broad blobs and lace net drift downstream while
// the life fades in and out, so the pattern re-forms instead of sliding by.
float sheet(vec2 p, float life, float salt, float nearf) {
	// Along-flow stretch: far keeps the gentle old stretch; close up (< ~6 m)
	// across/along frequencies become nearly equal (a third of the stretch).
	float along = mix(0.093, 0.32, nearf);
	float along2 = along * 2.45;
	float net_across = mix(0.80, 2.30, nearf);
	float net_along = mix(0.48, 4.26, nearf);
	float net_along2 = net_along * 2.35;
	vec2 drift = vec2(0.0, -(life - 0.5) * speed * 1.6);
	vec2 q = p + drift;
	vec2 off = vec2(salt * 0.37, salt * 0.61);
	float b1 = texture(foam_noise, vec2(q.x * 0.22, q.y * along) + off).r;
	float b2 = texture(foam_noise, vec2(q.x * 0.22 * 2.4, q.y * along2) + off.yx).r;
	float big = clamp((b1 * 0.62 + b2 * 0.38 - 0.44) * 1.65 + 0.5, 0.0, 1.0);
	float n1 = texture(foam_noise, vec2(q.x * net_across, q.y * net_along) + off + vec2(0.21, 0.43)).g;
	float n2 = texture(foam_noise, vec2(q.x * net_across * 2.18, q.y * net_along2) + off.yx + vec2(0.57, 0.13)).g;
	float net = clamp((n1 * 0.55 + n2 * 0.45 - 0.5) * 1.45 + 0.5, 0.0, 1.0);
	float w = smoothstep(1.0 - cover, 1.28 - cover * 0.7, big + (net - 0.5) * 0.55);
	// Holes in it everywhere but where it is thickest.
	w *= smoothstep(mix(0.62, 0.15, w), mix(0.86, 0.45, w), net);
	// Far ribbons break into drifting patches instead of whole-width bars.
	float patch = texture(foam_noise, vec2(q.x * 0.30, q.y * 0.17) + off * 1.3 + vec2(0.41, 0.19)).a;
	w *= mix(mix(0.18, 1.0, smoothstep(0.25, 0.58, patch)), 1.0, nearf);
	// Baked 1-3 cm bubbles (B, isotropic clumps) break the sheet into clumps.
	float g1 = texture(foam_noise, q * 1.10 + off * 1.7 + vec2(salt * 0.13, salt * 0.07)).b;
	float g2 = texture(foam_noise, q * 0.58 + off.yx * 1.3 + vec2(salt * 0.21, salt * 0.11)).b;
	float clump = smoothstep(0.26, 0.62, g1 * 0.55 + g2 * 0.45);
	w *= mix(mix(0.50, 1.0, clamp(g1 * 0.6 + g2 * 0.4, 0.0, 1.0)), 0.24 + 0.76 * clump, nearf);
	return w;
}

float froth(vec2 p, float t, float nearf) {
	float sum = 0.0;
	for (int i = 0; i < 2; i++) {
		float phase = t * 0.35 + float(i) * 0.5;
		float life = fract(phase);
		float gen = floor(phase);
		// Each generation starts from a fresh place in the baked tile.
		vec2 salt = vec2(float(i) * 0.53 + gen * 0.37, float(i) * 0.71 + gen * 0.61);
		sum += sheet(p, life, salt.x + salt.y * 0.7, nearf) * (1.0 - abs(life * 2.0 - 1.0));
	}
	return sum;
}

void fragment() {
	vec2 p = vec2(dot(wp.xz, vec2(-way.y, way.x)), dot(wp.xz, way));
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float nearf = 1.0 - smoothstep(4.5, 8.0, dist);
	float w = froth(p, TIME, nearf);
	float edge = smoothstep(0.0, 0.32, UV.x) * smoothstep(1.0, 0.68, UV.x) * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.55, UV.y);
	// Torn along its edge, not faded out evenly.
	float torn = texture(foam_noise, p * vec2(0.19, 0.13) + vec2(0.31, 0.57)).a;
	w *= smoothstep(0.12, 0.55, edge + (torn - 0.5) * 0.5);
	// Downstream (UV.y -> 1) the lace breaks into scattered flecks instead of
	// stopping at a border.
	float tail = smoothstep(0.45, 1.0, UV.y);
	float scatter = texture(foam_noise, p * vec2(0.46, 0.28) + vec2(0.7, 0.2)).a;
	w *= mix(1.0, smoothstep(0.34, 0.92, scatter), tail);
	// Foam in shade is grey, not painted white, and follows the hour's light.
	ALBEDO = vec3(0.70, 0.73, 0.71) * day_light * 0.60;
	ROUGHNESS = 0.9;
	SPECULAR = 0.06;
	ALPHA = clamp(w * opacity * 0.9, 0.0, 0.85);
}
