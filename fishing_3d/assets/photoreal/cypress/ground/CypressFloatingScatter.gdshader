shader_type spatial;
// renderer: forward_plus
// Scattered duckweed and salvinia: centimetre leaves in loose clumps, never a
// woven lattice or a perforated sheet. The carrier stays the authored mesh.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
varying flat float organ;
varying vec2 on_water;
varying vec2 root_xz;

float hash(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	organ = COLOR.a;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Clumps ride the ripples a few millimetres up and down instead of lying
	// as a decal glued to the water plane.
	at.y += .0055 * sin(TIME * 1.15 + at.x * 3.3 + at.z * 4.7) + .0025 * sin(TIME * .72 - at.x * 5.1 + at.z * 2.9);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	on_water = at.xz;
	root_xz = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz;
}

void fragment() {
	// The carrier tile (alpha .81) is only a pose helper; the visible duckweed
	// is the real grain geometry (3-5 round fronds per card, alpha .95).
	if (organ>.74 && organ<.90) discard;
	vec3 c=COLOR.rgb;
	c*=mix(.84,1.06,noise(on_water*7.1+root_xz*3.3));
	ALBEDO=c;
	ROUGHNESS=.46;
	SPECULAR=.20;
	BACKLIGHT=c*vec3(.30,.36,.18)*.28;
	AO=.88;
	AO_LIGHT_AFFECT=.30;
}