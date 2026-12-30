shader_type spatial;
// renderer: forward_plus
// Birds and crabs of the flat (TidalLife.gd), one MultiMesh to a kind. Colour
// is the animal's own, per vertex. UV.x: how far a point goes with the head;
// UV.y: which leg it is on (0 none), its size how far down.
// INSTANCE_CUSTOM: x the head's dip, y where in its stride, z how hard it
// strides (or beats its wings), w its own number.
render_mode cull_disabled;
#include "res://maps/photoreal/BirdShade.gdshaderinc"
global uniform float rain_wet;
uniform vec3 neck = vec3(0.0, 0.34, -0.13);
uniform float dip = 1.35;
// 1: wings spread and beating; 2: a crab, its legs lifting by turns.
uniform float kind = 0.0;
uniform float wet = 0.0;
// Feathers edged pale over darker middles, as waders are.
uniform float mottled = 0.0;
// 0 by day, 1 at night: crabs and birds drop to the dim blue-grey of the night
// mud and lose their wet gloss, instead of glowing as pale specks.
uniform float night = 0.0;
varying vec3 own_at;

float hash(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + 1.0), f.x), f.y);
}
varying vec3 tone;
varying vec2 wing;
varying vec3 world_at;

void vertex() {
	vec3 p = VERTEX;
	own_at = VERTEX;
	float own = INSTANCE_CUSTOM.w;
	if (kind < 0.5) {
		float a = -INSTANCE_CUSTOM.x * dip * UV.x;
		vec3 q = p - neck;
		q.yz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * q.yz;
		p = mix(p, neck + q, step(0.001, UV.x));
		NORMAL.yz = mix(NORMAL.yz, mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * NORMAL.yz, step(0.001, UV.x));
		if (UV.y != 0.0) {
			float swing = sin(INSTANCE_CUSTOM.y + (UV.y > 0.0 ? 0.0 : 3.1416));
			p.z += swing * INSTANCE_CUSTOM.z * abs(UV.y);
			p.y += max(0.0, cos(INSTANCE_CUSTOM.y + (UV.y > 0.0 ? 0.0 : 3.1416))) * INSTANCE_CUSTOM.z * 0.35 * abs(UV.y);
		}
	} else if (kind < 1.5) {
		// The hand lags the arm.
		float span = abs(p.x);
		float beat = sin(INSTANCE_CUSTOM.y - span * 2.6);
		p.y += beat * INSTANCE_CUSTOM.z * span * (0.55 + span * 1.6) + span * span * 0.10;
		p.x *= 1.0 - 0.12 * abs(beat) * INSTANCE_CUSTOM.z;
	} else if (UV.y != 0.0) {
		float beat = INSTANCE_CUSTOM.y + UV.y * 2.4;
		p.y += max(0.0, sin(beat)) * 0.10 * INSTANCE_CUSTOM.z * UV.x;
		p.x += cos(beat) * 0.09 * INSTANCE_CUSTOM.z * UV.x;
	}
	VERTEX = p;
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wing = UV;
	tone = COLOR.rgb * (0.85 + 0.3 * fract(own * 7.7));
}

void fragment() {
	// Not in the water's mirror, whose eye is under the water plane: drowned
	// crabs, mudskippers and bird legs are not part of the reflected picture.
	if (CAMERA_POSITION_WORLD.y < 0.0 && world_at.y < 0.0) discard;
	float quill = noise(vec2(own_at.x * 95.0 + own_at.y * 130.0, own_at.z * 42.0)) * 0.6 + noise(vec2(own_at.x * 260.0, own_at.z * 120.0 + own_at.y * 200.0)) * 0.4;
	vec3 coat = tone * mix(1.0, 0.42 + 1.1 * quill, mottled);
	if (kind > 0.5 && kind < 1.5 && wing.x > 0.0) {
		// Coverts scaled over the arm, long quills beyond with bars across them.
		float along = wing.x * 26.0 + wing.y * 5.0;
		float shaft = abs(fract(along) - 0.5) * 2.0;
		float quills = smoothstep(0.30, 0.55, wing.y);
		float bars = 0.5 + 0.5 * sin(wing.y * 38.0 + floor(along) * 2.1);
		float barred = mix(0.72 + 0.5 * quill, (0.62 + 0.38 * shaft) * mix(1.0, 0.62 + 0.55 * bars, mottled), quills);
		// White egrets keep soft grey quill lines, never dark painted bars.
		float pale = mix(0.88 + 0.12 * shaft, 1.0, quills * 0.5);
		coat *= mix(pale, barred, clamp(mottled, 0.0, 1.0));
		coat = mix(coat, vec3(0.58, 0.53, 0.45) * (0.8 + 0.3 * shaft), 0.6 * mottled * (FRONT_FACING ? 0.0 : 1.0));
	}
	coat = mix(coat, vec3(dot(coat, vec3(0.30, 0.59, 0.11))) * vec3(0.34, 0.40, 0.54), night);
	ALBEDO = coat * mix(1.0, 0.75, rain_wet);
	ROUGHNESS = mix(mix(0.85, 0.32, wet), 0.92, night);
	SPECULAR = mix(mix(0.12, 0.45, wet), 0.03, night);
	BACKLIGHT = tone * (kind > 0.5 && kind < 1.5 ? 0.35 : 0.0) * (1.0 - night);
	NORMAL = bird_facing(NORMAL, VIEW);
	AO = bird_shade(INV_VIEW_MATRIX, NORMAL);
	AO_LIGHT_AFFECT = .35;
}
