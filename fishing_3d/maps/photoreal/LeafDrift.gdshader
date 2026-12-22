shader_type spatial;
// renderer: forward_plus
// Single leaves (life/leaves.glb, cut from the ground litter). afloat 0: they
// come down round the eye, rocking and tumbling, each on its own timing.
// afloat 1: they lie on the lake and creep before the breeze.
render_mode cull_disabled;
#include "res://maps/Wind.gdshaderinc"
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float afloat = 0.0;
uniform float reach = 13.0;
uniform float fall = 9.0;
uniform vec3 eye = vec3(0.0);
varying flat float own;

float hh(float x) { return fract(sin(x * 91.7) * 43758.5453); }

mat3 turned(vec3 axis, float a) {
	float c = cos(a), s = sin(a);
	vec3 t = axis * (1.0 - c);
	return mat3(vec3(t.x * axis.x + c, t.x * axis.y + s * axis.z, t.x * axis.z - s * axis.y),
		vec3(t.y * axis.x - s * axis.z, t.y * axis.y + c, t.y * axis.z + s * axis.x),
		vec3(t.z * axis.x + s * axis.y, t.z * axis.y - s * axis.x, t.z * axis.z + c));
}

void vertex() {
	float id = float(INSTANCE_ID) + 1.0;
	float r1 = hh(id * 1.13), r2 = hh(id * 1.7 + 3.1), r3 = hh(id * 2.9 + 7.7);
	own = hh(id * 3.7 + 1.9);
	vec3 root = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec2 wind = normalize(wind_dir);
	vec3 p = mat3(MODEL_MATRIX) * VERTEX;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 at;
	if (afloat > 0.5) {
		// Flat on the water, its rim curling up out of it.
		at = root + vec3(wind.x, 0.0, wind.y) * 0.22 * sin(TIME * 0.05 * (0.6 + r1) + id)
			+ vec3(-wind.y, 0.0, wind.x) * 0.12 * sin(TIME * 0.07 * (0.6 + r2) + id * 2.0);
		p = turned(vec3(0.0, 1.0, 0.0), 0.5 * sin(TIME * 0.06 + id * 3.0)) * p;
		p *= 1.0 - smoothstep(26.0, 38.0, distance(at, eye));
		at.y = 0.004;
		p.y = max(p.y * 0.45, -0.002);
	} else {
		float t = TIME * (0.55 + 0.35 * r1) + r2 * 40.0;
		float down = mod(t, fall);
		float turn = floor(t / fall);
		vec2 seat = (vec2(hh(id + turn * 7.1), hh(id * 2.3 + turn * 3.3)) * 2.0 - 1.0) * reach;
		vec2 xz = eye.xz + seat - wind * 2.0 + wind * down * (0.10 + 0.55 * gust * wind_gust(vec3(seat.x, 0.0, seat.y), TIME));
		float rock = TIME * (1.5 + r3) + id;
		at = vec3(xz.x + sin(rock) * 0.32, eye.y - 1.7 + fall - down * 1.0 - 0.10 * abs(cos(rock)), xz.y + cos(rock * 0.8) * 0.24);
		// It rocks like a boat and, every so often, spins over.
		vec3 axis = normalize(vec3(r1 - 0.5, 0.15, r2 - 0.5));
		mat3 pose = turned(axis, 0.9 * sin(rock) + step(0.55, r3) * TIME * (1.5 + 2.5 * r1)) * turned(vec3(0.0, 1.0, 0.0), rock * 0.5);
		float shown = smoothstep(0.0, 0.5, down);
		p = pose * p * shown;
		n = pose * n;
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at + p, 1.0)).xyz;
	NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * n);
}

void fragment() {
	vec4 c = texture(colour, UV, -0.6);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	float light = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	vec3 dry = mix(vec3(0.42, 0.25, 0.09), vec3(0.66, 0.43, 0.11), fract(own * 7.7));
	dry = mix(dry, vec3(0.56, 0.13, 0.05), step(0.72, own));
	dry = mix(dry, vec3(0.22, 0.13, 0.07), step(own, 0.25) * afloat);
	ALBEDO = dry * (light * 1.6 + 0.2);
	BACKLIGHT = ALBEDO * 0.7;
	ROUGHNESS = mix(0.75, 0.35, afloat);
	SPECULAR = 0.3;
	NORMAL_MAP = texture(relief, UV).rgb;
}
