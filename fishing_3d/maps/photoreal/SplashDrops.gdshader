shader_type particles;
// renderer: forward_plus
// The drops a splash's sheet tears into (Splash.gd). Each flies the arc of the
// piece of sheet it was part of and only shows once that has torn, so the wall
// is seen to become drops. The first BIG of them are given by Splash.gd, which
// knows from that where and when they strike the water again.
// How a torn shred rounds itself into a drop, how the air holds back the small
// ones and the late spout from the middle follow David Xu's water-shader-lab
// (github.com/dxu/water-shader-lab, spray.mjs).
render_mode disable_velocity, disable_force;
const int BIG = 14;
const int ALL = 110; // As Splash.gd's DROPS_ALL.
uniform vec4 given[14]; // bearing, moment it leaves, metres a second up, out
uniform vec3 from = vec3(0.0);
uniform float base = 0.08;
uniform float up = 1.6;
uniform float out_ = 0.6;
uniform float feed = 0.1;
uniform float seed = 0.0;
uniform vec2 lean = vec2(0.0);
uniform float water_y = 0.0;
uniform float loose = 0.0; // 1 for water shaken off in the air: every way at once

float hash(uint i, float k) { return fract(sin(float(i) * 12.9898 + k * 78.233 + seed * 3.17) * 43758.5453); }

void start() {
	// Only as many as were asked for, the given ones first.
	if (float(INDEX) >= AMOUNT_RATIO * float(ALL)) { ACTIVE = false; }
	else {
	uint i = INDEX;
	float a = hash(i, 1.0) * TAU;
	float leave = hash(i, 2.0) * feed;
	float rise = up * mix(0.35, 1.18, pow(hash(i, 3.0), 0.8));
	float run = out_ * mix(0.35, 1.7, hash(i, 4.0));
	if (int(i) < BIG && loose < 0.5) {
		a = given[i].x; leave = given[i].y; rise = given[i].z; run = given[i].w;
	} else {
		float tilt = 1.0 + dot(vec2(cos(a), sin(a)), lean);
		rise *= tilt; run *= tilt;
	}
	if (int(i) >= BIG && loose < 0.5 && hash(i, 8.0) < 0.16) {
		// The hole closes and a few go straight up out of the middle.
		leave = 0.135 + 0.05 * hash(i, 9.0);
		rise = up * mix(0.62, 1.05, hash(i, 10.0));
		run = out_ * mix(0.05, 0.30, hash(i, 4.0));
	}
	if (loose > 0.5) { rise = up * (hash(i, 5.0) * 1.3 - 0.35); leave = 0.0; }
	CUSTOM = vec4(a, leave, rise, run);
	USERDATA1 = vec4(0.0, mix(0.03, 0.22, hash(i, 6.0)) * (1.0 - loose), mix(0.40, 1.35, pow(hash(i, 7.0), 2.0)) * (int(i) < BIG ? 1.6 : 1.0), run < out_ * 0.31 ? 0.0 : 1.0);
	TRANSFORM = EMISSION_TRANSFORM;
	TRANSFORM[3].xyz = from;
	COLOR = vec4(1.0, 1.0, 1.0, 0.0);
	ACTIVE = true;
	}
}

void process() {
	USERDATA1.x += DELTA;
	float s = USERDATA1.x - CUSTOM.y;
	vec3 way = vec3(cos(CUSTOM.x), 0.0, sin(CUSTOM.x));
	float t = max(s, 0.0);
	// Held back by the air, the finer the sooner.
	float held = 0.42 / USERDATA1.z;
	float gone = (1.0 - exp(-held * t)) / held;
	if (int(INDEX) < BIG) gone = t;
	vec3 at = from + way * (base * USERDATA1.w + CUSTOM.w * gone) + vec3(0.0, CUSTOM.z * t - 4.905 * t * t, 0.0);
	VELOCITY = way * CUSTOM.w + vec3(0.0, CUSTOM.z - 9.81 * t, 0.0);
	float shown = smoothstep(USERDATA1.y - 0.03, USERDATA1.y + 0.02, s);
	float fresh = max(s - USERDATA1.y, 0.0);
	float stretch = 1.0 + 0.15 * length(VELOCITY) + 1.9 * exp(-22.0 * fresh) + 0.08 * sin(64.0 * t + CUSTOM.x * 9.0);
	float size = USERDATA1.z / sqrt(stretch);
	TRANSFORM[0].xyz = vec3(size, 0.0, 0.0);
	TRANSFORM[1].xyz = vec3(0.0, USERDATA1.z * stretch, 0.0);
	TRANSFORM[2].xyz = vec3(0.0, 0.0, size);
	TRANSFORM[3].xyz = at;
	COLOR.a = shown;
	if (s > 0.05 && at.y < water_y) ACTIVE = false;
}
