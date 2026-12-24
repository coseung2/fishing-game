shader_type spatial;
// renderer: forward_plus
// Rings spreading from whatever touches the lake (LakeLife.gd): a skater's
// stroke, a feeding fish, a frog going in. Each ring is a real little wave:
// one flank takes the sky, the other shows the dark water.
// INSTANCE_CUSTOM: birth on the ring clock, strength, how fast it dies.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The hour's light on what draws itself unlit: 1 on a clear day (WeatherLook.gd).
global uniform vec3 day_light;
uniform float now = 0.0;
uniform vec3 sky : source_color = vec3(0.80, 0.87, 0.90);
varying flat vec3 own;
varying vec2 lit;

void vertex() {
	own = INSTANCE_CUSTOM.xyz;
	lit = normalize(-(INV_VIEW_MATRIX[3].xz - MODEL_MATRIX[3].xz) + vec2(0.001));
}

void fragment() {
	float age = mod(now - own.x + 64.0, 64.0);
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float life = 1.0 - smoothstep(0.35, 1.0, age * own.z);
	float front = 0.04 + age * own.z * 0.92;
	float slope = 0.0;
	// A packet of fine waves, the longest leading; the shorter trail and die.
	for (int i = 0; i < 4; i++) {
		float r = front - float(i) * (0.105 - 0.010 * float(i));
		float x = (d - r) * (30.0 + 7.0 * float(i));
		slope += step(0.0, r) * -x * exp(-x * x * 0.5) * (1.0 - float(i) * 0.24);
	}
	// It only shows where a flank is turned to the sky or away from it: a ring
	// bright all the way round is a hoop lying on the water.
	float turn = dot(q / max(d, 0.001), lit);
	slope *= turn * abs(turn);
	float at = atan(q.y, q.x);
	float torn = 0.62 + 0.38 * sin(at * 3.0 + own.x * 5.0 + d * 4.0) * sin(at * 7.0 - own.x * 3.0);
	ALBEDO = (slope > 0.0 ? sky : vec3(0.012, 0.03, 0.028)) * day_light;
	ALPHA = clamp(abs(slope) * torn * own.y * (slope > 0.0 ? 0.26 : 0.34) * life * (1.0 - smoothstep(0.86, 1.0, d)), 0.0, 0.4);
}
