shader_type spatial;
// renderer: forward_plus
// Fallen leaves (understory.py's litter): every leaf lies on the ground's own
// relief under it, and each has dried in its own way. Vertex colour: r how
// open to the sky that point of the leaf is, b the leaf's own number.
render_mode cull_disabled, alpha_to_coverage;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying flat vec2 own;
varying float open;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	at.y = ground_base(at.xz) + 0.012 + ground_lift(at.xz, 3.0) + VERTEX.y * size;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	open = COLOR.r;
	own = vec2(COLOR.b, rand(floor(MODEL_MATRIX[3].xz * 9.0)));
}

void fragment() {
	vec4 c = texture(colour, UV, -0.6);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	// The cut's own edge spread over the samples, or a far wood crawls.
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(colour, 0));
	float pick = fract(own.x + own.y);
	// The scan's own colour; some have dried past it to brown, some lie wet.
	float light = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	vec3 dry = mix(c.rgb, light * vec3(1.42, 0.95, 0.60), smoothstep(0.35, 1.0, fract(pick * 7.7)) * 0.75);
	dry *= mix(0.55, 1.08, fract(pick * 13.3));
	if (!FRONT_FACING) dry = mix(dry, vec3(dot(dry, vec3(0.34))), 0.35) * 1.1;
	// Its rim stands in the light, and its hollows in its own and its
	// neighbours' shade.
	float shade = mix(0.52, 1.0, smoothstep(0.25, 0.75, open));
	ALBEDO = dry * shade;
	BACKLIGHT = ALBEDO * 0.5;
	AO = shade;
	AO_LIGHT_AFFECT = 0.15;
	ROUGHNESS = 0.8;
	SPECULAR = mix(0.05, 0.3, rain_wet);
	NORMAL_MAP = texture(relief, UV).rgb;
	// Thin: a curl turned from the sky still takes some of its light.
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.45));
	ALBEDO *= mix(1.0, 0.66, rain_wet);
	ROUGHNESS = mix(ROUGHNESS, 0.35, rain_wet);
}
