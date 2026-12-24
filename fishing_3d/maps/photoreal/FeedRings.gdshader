shader_type spatial;
// renderer: forward_plus
// Water worried by a shoal feeding just under it (ChumDrift.gd): rings running
// into one another over a surface that has lost its mirror. Seen low and from
// twenty metres off, so its waves are broader than a skater's (WaterRings).
// INSTANCE_CUSTOM: birth on the ring clock, strength, how fast it dies.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://maps/Swell.gdshaderinc"
// The height of the place's swell (MapBase.swell): they ride it with the water.
uniform float swell = 0.0;
// The hour's light on what draws itself unlit: 1 on a clear day (WeatherLook.gd).
global uniform vec3 day_light;
uniform float now = 0.0;
uniform vec3 sky : source_color = vec3(0.56, 0.70, 0.83);
uniform vec3 deep : source_color = vec3(0.015, 0.07, 0.13);
varying flat vec3 own;
varying vec2 lit;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at.y += swell * swell_shape(at.xz, swell_time);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	own = INSTANCE_CUSTOM.xyz;
	lit = normalize(-(INV_VIEW_MATRIX[3].xz - MODEL_MATRIX[3].xz) + vec2(0.001));
}

void fragment() {
	float age = mod(now - own.x + 64.0, 64.0) * own.z;
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	// Not a compass circle: other water runs through it.
	d += 0.05 * sin(q.x * 9.0 + own.x * 7.0) * sin(q.y * 8.0 + own.x * 11.0);
	float life = smoothstep(0.0, 0.06, age) * (1.0 - smoothstep(0.35, 1.0, age));
	float front = 0.10 + age * 0.86;
	float slope = 0.0;
	for (int i = 0; i < 3; i++) {
		float r = front - float(i) * 0.27;
		float x = (d - r) * 9.0;
		slope += step(0.0, r) * -x * exp(-x * x * 0.5) * (1.0 - float(i) * 0.3);
	}
	// The side towards the eye takes the sky, the far side the dark below.
	slope *= 0.25 + 0.75 * dot(q / max(length(q), 0.001), lit);
	float rim = 1.0 - smoothstep(0.80, 1.0, d);
	float up = smoothstep(-0.05, 0.40, slope);
	float rough = 0.16 * (1.0 - smoothstep(0.0, 0.9, d));
	ALBEDO = mix(deep, sky, up) * day_light;
	ALPHA = clamp((smoothstep(0.0, 0.7, abs(slope)) * 0.75 + rough) * own.y * life * rim, 0.0, 0.55);
}
