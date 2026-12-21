shader_type spatial;
// renderer: forward_plus
// Fallen leaves (understory.py's litter): every leaf lies on the ground's own
// relief under it, and each has dried to its own colour.
render_mode cull_disabled;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	at.y = ground_base(at.xz) + 0.006 + ground_lift(at.xz, CAMERA_POSITION_WORLD, 3.0) + VERTEX.y * size * 0.75;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	COLOR.g = rand(floor(MODEL_MATRIX[3].xz * 9.0) + COLOR.b);
}

void fragment() {
	vec4 c = texture(colour, UV, -0.6);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	float light = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	float pick = fract(COLOR.b * 7.31 + COLOR.g);
	// Oak and birch gone brown, some still ochre, a few maple reds.
	vec3 dry = mix(vec3(0.20, 0.115, 0.06), vec3(0.40, 0.27, 0.15), fract(pick * 13.7));
	dry = mix(dry, vec3(0.62, 0.40, 0.12), step(0.74, pick));
	dry = mix(dry, vec3(0.47, 0.13, 0.06), step(0.93, pick));
	ALBEDO = dry * (light * 1.5 + 0.16);
	BACKLIGHT = ALBEDO * 0.35;
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
	NORMAL_MAP = texture(relief, UV).rgb;
}
