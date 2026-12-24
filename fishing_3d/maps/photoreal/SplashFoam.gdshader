shader_type spatial;
// renderer: forward_plus
// Photoreal tier: the foam a splash leaves on the surface (Splash.gd). A disc
// of white water that spreads into a ring, breaks into patches and fades.
// The quad is one unit across; Splash.gd scales it with the splash's force.
// It draws after the water (WaterReal uses render_priority -1), and rides the
// sea swell exactly as WaterReal lifts the water, so a crest never hides it.

render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform float age = 0.0; // 0 at the splash, 1 when it is gone.
uniform float seed = 0.0;
uniform float swell = 0.0; // The place's swell, as WaterReal's.
uniform vec2 sea_offset = vec2(0.0); // The sea's own coordinates against the world's (0 where they are one).

varying flat float metres; // the quad's size
#include "res://maps/Swell.gdshaderinc"

void vertex() {
	metres = length(MODEL_MATRIX[0].xyz);
	if (swell > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		// The quad is scaled uniformly, so a world lift is VERTEX.y / scale.
		VERTEX.y += swell * swell_shape(wp.xz + sea_offset, swell_time) / length(MODEL_MATRIX[1].xyz);
	}
}

float h2(vec2 p) {
	p = fract(p * vec2(123.34, 456.21) + seed);
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p) * 2.0 + 0.30 * (vn(p * 5.0 + seed) - 0.5); // 0 centre, 1 the quad's edge.
	// The disc spreads quickly, then slows; its middle clears first.
	float front = 0.16 + 0.78 * (1.0 - pow(1.0 - age, 2.6));
	float ring = smoothstep(front - 0.42, front - 0.08, r) * (1.0 - smoothstep(front - 0.05, front, r));
	float fill = (1.0 - smoothstep(0.0, front * 0.8, r)) * (1.0 - smoothstep(0.0, 0.35, age));
	// Breaking into patches as it ages.
	vec2 q = p * metres; // Bubbles are one size, whatever threw them up.
	float patches = vn(q * 11.0 + seed) * 0.32 + vn(q * 29.0 - seed) * 0.36 + vn(q * 67.0 + 3.0 * seed) * 0.32;
	float keep = smoothstep(0.44 + 0.34 * age, 0.66 + 0.30 * age, patches);
	// Bubbles, with the water showing between them.
	keep *= mix(0.35, 1.0, smoothstep(0.35, 0.65, vn(q * 95.0 + seed) * 0.5 + vn(q * 210.0 - seed) * 0.5));
	// Froth where it went in, only shreds of it carried out.
	float foam = max(ring * 0.26, fill) * keep * (1.0 - smoothstep(0.55, 1.0, age));
	ALBEDO = vec3(0.86, 0.89, 0.88);
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
	ALPHA = foam * 0.7 * smoothstep(0.25, 1.4, metres);
}
