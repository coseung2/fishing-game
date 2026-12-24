shader_type spatial;
// renderer: forward_plus
// Krill and wet crumbs thrown in with a cast, one MultiMesh to a band
// (maps/ChumDrift.gd). Each grain flies in from the angler's side with its own
// ladle, breaks up on the water and sinks at its own pace, tumbling and
// spreading, until the sea has taken its colour.
// INSTANCE_CUSTOM: which ladle and when, how fast it sinks, phase, turn.
render_mode cull_disabled;
uniform vec3 water = vec3(0.0, 0.013, 0.040);
uniform float haze = 0.30;
instance uniform vec3 centre = vec3(0.0);
instance uniform float age = 0.0;
instance uniform vec2 from = vec2(0.0);
instance uniform float bed = 6.0;
instance uniform float strength = 1.0;
const float FLY = 0.8;
varying float deep;
varying vec3 at;

mat3 turned(vec3 axis, float a) {
	float c = cos(a), s = sin(a), k = 1.0 - c;
	return mat3(vec3(c + axis.x * axis.x * k, axis.y * axis.x * k + axis.z * s, axis.z * axis.x * k - axis.y * s),
		vec3(axis.x * axis.y * k - axis.z * s, c + axis.y * axis.y * k, axis.z * axis.y * k + axis.x * s),
		vec3(axis.x * axis.z * k + axis.y * s, axis.y * axis.z * k - axis.x * s, c + axis.z * axis.z * k));
}

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	at = VERTEX * 1000.0;
	vec3 slot = MODEL_MATRIX[3].xyz - centre;
	float ladle = min(floor(own.x * 3.0), 2.0);
	// The three of them fall a little apart (ChumDrift.LADLES).
	vec2 side = vec2(cos(ladle * 2.3 + 0.4), sin(ladle * 2.3 + 0.4)) * 0.34;
	float t = age - (0.25 + 0.52 * ladle) - 0.16 * fract(own.x * 3.0);
	float fall = max(t, 0.0);
	float sink = mix(0.045, 0.17, own.y * own.y);
	float down = min(0.10 * (1.0 - exp(-fall * 2.5)) + sink * fall, bed - 0.05);
	float wide = 0.34 + 0.030 * fall;
	vec3 place = vec3(slot.x * wide + side.x, -down, slot.z * wide + side.y);
	// Each swings on its way down.
	place.xz += 0.05 * min(fall, 2.0) * vec2(sin(fall * 0.9 + own.z * 40.0), cos(fall * 0.7 + own.z * 57.0));
	if (t < 0.0) {
		float u = clamp(1.0 + t / FLY, 0.0, 1.0);
		place.xz += from * (1.0 - u) * 0.8;
		place.y += 1.9 * (1.0 - u * u) + 0.5 * u * (1.0 - u);
	}
	float span = mix(0.75, 1.35, clamp(strength, 0.0, 1.0));
	float there = step(-FLY, t) * smoothstep(0.0, 0.10, strength);
	mat3 lie = turned(normalize(vec3(own.w - 0.5, own.z - 0.5, 0.31)), age * mix(0.5, 1.7, own.w) * (t < 0.0 ? 5.0 : 1.0) + own.z * 6.28);
	vec3 p = lie * mat3(MODEL_MATRIX) * VERTEX * (there * span);
	vec3 world = centre + place + p;
	deep = max(centre.y - world.y, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * (lie * mat3(MODEL_MATRIX) * NORMAL));
}

float hash(vec3 p) { return fract(sin(dot(floor(p), vec3(127.1, 311.7, 74.7))) * 43758.5453); }

void fragment() {
	float w = clamp(strength, 0.0, 1.0);
	float clear = exp(-deep * haze * mix(1.15, 0.55, w));
	vec3 c = COLOR.rgb * mix(0.75, 1.20, w) * mix(0.72, 1.15, hash(at * 1.6));
	ALBEDO = c * clear;
	EMISSION = water * (1.0 - clear) * mix(1.0, 0.35, w);
	BACKLIGHT = c * 0.45 * clear;
	ROUGHNESS = 0.32;
	SPECULAR = 0.45 * clear;
}
