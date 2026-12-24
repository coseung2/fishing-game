shader_type spatial;
// renderer: forward_plus
// Bayou summer litter: soaked, faded brown leaves in overlapping layers under
// the cypress, not bright yellow confetti. Vertex colour: r open sky, b own.
render_mode cull_disabled, alpha_to_coverage;
global uniform float rain_wet;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float soak : hint_range(0., 1.) = 0.62;
varying flat vec2 own;
varying float open;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	// Hug the ground relief; higher banks sit a little proud of the coarse
	// sample so the far drifts read over the low ground mesh instead of being
	// swallowed by it.
	float gb=ground_base(at.xz);
	at.y = gb + 0.018 + ground_lift(at.xz, 3.0) + smoothstep(1.75,2.35,gb)*0.26 + VERTEX.y * size;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	open = COLOR.r;
	own = vec2(COLOR.b, rand(floor(MODEL_MATRIX[3].xz * 9.0)));
}

void fragment() {
	vec4 c = texture(colour, UV, -0.6);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(colour, 0));
	float pick = fract(own.x + own.y);
	float light = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	// Faded to wet umber and tape-brown, keeping only a hint of the scan's red.
	vec3 base = mix(c.rgb, vec3(light) * vec3(1.02, 0.80, 0.58), 0.78);
	base *= vec3(0.62, 0.52, 0.40);
	base *= mix(0.76, 1.08, fract(pick * 13.3));
	base = mix(base, base * vec3(0.88, 0.82, 0.72), smoothstep(0.35, 1.0, fract(pick * 7.7)));
	if (!FRONT_FACING) base = mix(base, vec3(dot(base, vec3(0.34))), 0.35);
	float shade = mix(0.58, 1.0, smoothstep(0.25, 0.75, open));
	float wet = clamp(max(rain_wet, soak), 0.0, 1.0);
	ALBEDO = base * shade * mix(1.0, 0.60, wet);
	BACKLIGHT = ALBEDO * 0.22;
	AO = shade;
	AO_LIGHT_AFFECT = 0.15;
	ROUGHNESS = mix(0.86, 0.44, wet);
	SPECULAR = mix(0.04, 0.22, wet);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.42));
}
