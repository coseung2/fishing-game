shader_type spatial;
render_mode cull_disabled;
// Spanish moss: grey-green strands hanging from cypress limbs.
uniform vec3 color : source_color = vec3(0.47, 0.50, 0.42);
// Photoreal tier only: 1 lays ragged overlapping moss locks instead of the
// web's evenly spaced strands; 0 leaves the web shader untouched.
uniform float clump = 0.0;
#include "res://maps/Wind.gdshaderinc"
void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz;
	VERTEX.x += sin(TIME * 0.9 + p.x + p.z * 1.3) * 0.12 * UV.y * UV.y;
	vec2 push = wind_push(p, TIME, 1.4) * UV.y * UV.y * 0.6;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(push.x, 0.0, push.y);
}
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
void fragment() {
	if (clump > 0.5) {
		// Photoreal tier: hanging Spanish moss as ragged overlapping locks with
		// depth instead of evenly spaced vertical threads. A card holds several
		// locks of different length and curl; each frays into wisps.
		float tufts = 6.0;
		float k = floor(UV.x * tufts);
		float local = fract(UV.x * tufts) - 0.5;
		float r0 = h(vec2(k, 3.0));
		// Leave open air between some locks so a card never reads as a bar.
		if (h(vec2(k, 13.0)) > 0.76) discard;
		float drop = 0.32 + 0.62 * r0;
		float y = UV.y / drop;
		if (y > 1.0) discard;
		// Curl and sway: a lock snakes as it hangs and frays near its end.
		float kink = sin(UV.y * 4.2 + k * 2.31 + r0 * 6.0) * 0.11
			+ sin(UV.y * 10.5 + k * 4.7) * 0.035;
		float x = local + (h(vec2(k, 17.0)) - 0.5) * 0.2 + kink * UV.y;
		// Ragged outline, widest at the shoulder, tapering to wisps.
		float shoulder = sin(3.14159 * clamp(y * 0.88 + 0.06, 0.0, 1.0));
		float ragged = 0.5 + 0.5 * h(vec2(k, floor(UV.y * 26.0) + 11.0));
		float half_width = 0.34 * pow(max(shoulder, 0.0), 0.65) * ragged * (0.72 + 0.28 * r0);
		if (abs(x) > half_width) discard;
		// Curly strands woven across the lock; they thin to wisps with height.
		float u = (x * 1.7 + 0.5) * 26.0 + sin(UV.y * 8.0 + k * 2.9 + r0 * 5.0) * 1.4;
		float s_id = floor(u) + k * 41.0;
		float strand_len = 0.42 + 0.58 * h(vec2(s_id, 7.0));
		strand_len *= 1.0 - 0.5 * pow(clamp(abs(x) / max(half_width, 0.001), 0.0, 1.0), 2.0);
		if (y > strand_len) discard;
		float thread = abs(fract(u) - 0.5);
		float blur = fwidth(u);
		if (thread > max(0.33 - 0.15 * y, 0.5 * blur)) discard;
		// Dense heart with gaps between locks so the sky shows through.
		float gap = h(vec2(k, floor(UV.y * 40.0) + 5.0));
		if (gap > 0.48 + 0.26 * (1.0 - y) * r0) discard;
		float shade = 0.62 + 0.38 * h(vec2(s_id, 9.0));
		ALBEDO = color * shade * mix(0.74, 1.08, y);
		ROUGHNESS = 0.97;
		BACKLIGHT = color * 0.5;
	} else {
	// A card holds a few hanging tufts. Each tuft is narrow where it hangs from
	// the limb, fullest a third of the way down and wisps away to a ragged
	// point; inside it, fine wavy strands come and go, so it reads as a soft
	// grey beard instead of a curtain of lines.
	float tufts = 5.0;
	float k = floor(UV.x * tufts);
	float local = fract(UV.x * tufts) - 0.5;
	float drop = 0.45 + 0.55 * h(vec2(k, 3.0));
	if (h(vec2(k, 11.0)) > 0.82) discard;
	float y = UV.y / drop;
	if (y > 1.0) discard;
	float bell = pow(sin(3.14159 * clamp(y * 0.85 + 0.08, 0.0, 1.0)), 0.8);
	float sway = sin(UV.y * 6.0 + k * 1.7) * 0.08 * UV.y;
	float half_width = 0.46 * bell * (0.75 + 0.25 * h(vec2(k, 5.0)));
	float x = local + sway;
	if (abs(x) > half_width) discard;
	// Fine strands: many per tuft, each its own length.
	float u = (x + 0.5) * 30.0 + sin(UV.y * 14.0 + k) * 0.5;
	float s_id = floor(u) + k * 31.0;
	float strand_len = 0.55 + 0.45 * h(vec2(s_id, 7.0));
	strand_len *= 1.0 - 0.6 * pow(abs(x) / max(half_width, 0.001), 2.0);
	if (y > strand_len) discard;
	float thread = abs(fract(u) - 0.5);
	// Far away a strand is thinner than a pixel and would flicker as stripes:
	// there the strands merge into the tuft's soft mass instead.
	float blur = fwidth(u);
	if (thread > max(0.34 - 0.22 * y, 0.5 * blur)) discard;
	float shade = 0.8 + 0.25 * h(vec2(s_id, 9.0));
	ALBEDO = color * shade * mix(0.7, 1.05, y);
	ROUGHNESS = 0.95;
	BACKLIGHT = color * 0.4;
	}
}
