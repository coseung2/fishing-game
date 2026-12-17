shader_type spatial;
render_mode cull_disabled;
// Spanish moss: grey-green strands hanging from cypress limbs.
uniform vec3 color : source_color = vec3(0.47, 0.50, 0.42);
#include "res://maps/Wind.gdshaderinc"
void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz;
	VERTEX.x += sin(TIME * 0.9 + p.x + p.z * 1.3) * 0.12 * UV.y * UV.y;
	vec2 push = wind_push(p, TIME, 1.4) * UV.y * UV.y * 0.6;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(push.x, 0.0, push.y);
}
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
void fragment() {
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
