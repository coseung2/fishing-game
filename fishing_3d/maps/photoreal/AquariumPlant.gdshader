shader_type spatial;
// Ribbon water plants that sway in the current. Vertex colour red: height
// along the leaf, green: the leaf's own shade.
render_mode cull_disabled;

#include "res://maps/photoreal/AquariumCaustics.gdshaderinc"

uniform vec3 root_color : source_color = vec3(0.10, 0.24, 0.10);
uniform vec3 tip_color : source_color = vec3(0.46, 0.66, 0.22);
uniform float phase = 0.0;

varying float along;
varying float shade;
varying vec3 model_pos;

void vertex() {
	along = COLOR.r;
	shade = COLOR.g;
	model_pos = VERTEX;
	float bend = along * along;
	float t = TIME + phase;
	VERTEX.x += sin(t * 0.85 + VERTEX.y * 1.9 + shade * 6.28) * 0.055 * bend;
	VERTEX.z += cos(t * 0.63 + VERTEX.y * 2.3 + shade * 4.0) * 0.030 * bend;
}

void fragment() {
	vec3 color = mix(root_color, tip_color, smoothstep(0.0, 1.0, along));
	color *= 0.75 + 0.5 * shade;
	// A pale midrib with fine side veins.
	float midrib = 1.0 - smoothstep(0.0, 0.10, abs(UV.x - 0.5));
	float veins = smoothstep(0.65, 1.0, sin(UV.y * 90.0 - abs(UV.x - 0.5) * 30.0));
	color += color * midrib * 0.35;
	color *= 1.0 - veins * 0.12;
	float light = caustic(model_pos.xz + vec2(model_pos.y * 0.4), TIME * 0.9 + phase);
	ALBEDO = color;
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
	BACKLIGHT = color * 0.45;
	EMISSION = color * (0.06 + light * 0.22 * smoothstep(0.2, 1.0, along));
}
