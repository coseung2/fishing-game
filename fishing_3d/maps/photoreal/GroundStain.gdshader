shader_type spatial;
// renderer: forward_plus
// Drawn over anything that stands in the soil (material_overlay): rain throws
// mud up the foot of a wall or a post, damp creeps after it, moss follows,
// and the last few centimetres lie in the shade of the ground itself.
render_mode blend_mix, depth_draw_never;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform float reach = 0.42;
uniform vec3 mud : source_color = vec3(0.17, 0.125, 0.085);
uniform vec3 moss : source_color = vec3(0.16, 0.19, 0.07);
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float along = wp.x + wp.z * 1.37;
	float up = wp.y - ground_base(wp.xz) - ground_lift(wp.xz, 5.0);
	float edge = reach * (0.45 + 0.75 * noise(vec2(along * 1.9, 3.0)) + 0.25 * noise(vec2(along * 9.0, wp.y * 7.0)));
	float splash = 1.0 - smoothstep(0.0, edge, up);
	float spots = smoothstep(0.52, 0.78, noise(vec2(along * 46.0, wp.y * 46.0))) * (1.0 - smoothstep(edge * 0.4, edge * 1.7, up));
	float shade = 1.0 - smoothstep(0.0, 0.13, up);
	float green = smoothstep(0.45, 0.8, noise(vec2(along * 1.1 + 9.0, wp.y * 2.3))) * splash;
	ALBEDO = mix(mix(mud, moss, green * 0.7), vec3(0.018, 0.014, 0.01), shade * 0.75);
	ALPHA = clamp(max(splash * splash * 0.82 + shade * 0.5, spots * 0.4), 0.0, 0.96);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
