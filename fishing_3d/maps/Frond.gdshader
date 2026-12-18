shader_type spatial;
render_mode cull_disabled;
// Palm frond cut out of a quad: a midrib along UV.y and drooping leaflets.
uniform vec3 base : source_color = vec3(0.16, 0.30, 0.10);
uniform vec3 tip : source_color = vec3(0.42, 0.52, 0.17);
uniform float leaflets = 26.0;
#include "res://maps/Wind.gdshaderinc"
varying float sway;
varying float tone;
void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz;
	sway = sin(TIME * 1.3 + p.x * 0.7 + p.z * 0.4);
	tone = fract(sin(dot(p.xz + p.y * 0.31, vec2(12.9898, 78.233))) * 43758.5453);
	VERTEX.y += sway * 0.05 * UV.y * UV.y;
	vec2 push = wind_push(p, TIME, 1.0) * UV.y * UV.y * 0.5;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(push.x, -length(push) * 0.4, push.y);
}
void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float along = UV.y;
	// Leaflets are thin diagonal strips, longest mid-frond.
	float width = sin(along * 3.14159) * 0.95 + 0.05;
	float strip = fract(along * leaflets + abs(x) * 1.6);
	float leaf = step(0.32, strip) * step(abs(x), width);
	float rib = step(abs(x), 0.035);
	if (max(leaf, rib) < 0.5 || along > 0.98) discard;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Photoreal tier (desktop Forward+): the map's lime-yellow frond colours
	// are authored for the web's flat light. Here the sun is stronger, so use
	// a deeper waxy green, slightly desaturated, olive toward the tips and
	// different on every frond, and let real light and shadow shape it.
	vec3 c = mix(base, tip, clamp(along * 0.55 + abs(x) * 0.22, 0.0, 1.0));
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, 0.62);
	c *= mix(0.46, 0.72, tone);
	c *= 0.84 + 0.16 * strip;
	// A few dry brown leaflet tips.
	c = mix(c, c.gbr * vec3(0.80, 0.62, 0.42), smoothstep(0.84, 1.0, along) * 0.35);
	ALBEDO = c;
	ROUGHNESS = 0.62;
	BACKLIGHT = vec3(0.09, 0.13, 0.04);
#else
	ALBEDO = mix(base, tip, along * 0.8 + abs(x) * 0.3) * (0.85 + 0.15 * strip);
	ROUGHNESS = 0.7;
	BACKLIGHT = vec3(0.25, 0.3, 0.1);
#endif
}
