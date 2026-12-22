shader_type spatial;
// renderer: forward_plus
// Photoscanned trees (tools/scenery/trees): twig sprays photographed from the
// scan's own needles and leaves.
//   - vertex colour: r how open to the sky the spray is (0.4 inside the
//     crown), g how far out on its branch, b a number of its own;
//   - the normals point out of the crown, so a tree is lit as one volume
//     and no spray shows as a flat sheet;
//   - every tree takes its own shade between the two tints.
render_mode cull_disabled;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
#include "res://maps/Wind.gdshaderinc"
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float piece_height = 10.0;
// How stiffly the whole piece stands in the wind (a tree 5, grass 1).
uniform float stiffness = 5.0;
uniform float bend = 0.10;
uniform vec3 tint_a : source_color = vec3(1.0);
uniform vec3 tint_b : source_color = vec3(1.0);
// Broadleaves turning with the season: how many trees, and to what colour.
uniform float turning = 0.0;
uniform vec3 turned_a : source_color = vec3(0.75, 0.42, 0.08);
uniform vec3 turned_b : source_color = vec3(0.62, 0.2, 0.05);
uniform float gain = 1.0;
// 1: drawn for the water's mirror camera alone, which looks up from below it.
uniform bool mirror_only = false;
varying flat vec2 own;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	own = vec2(rand(floor(root.xz * 7.0)), rand(floor(root.zx * 5.0) + 3.7));
	float along = clamp(VERTEX.y / piece_height, 0.0, 1.0);
	float tall = piece_height * length(MODEL_MATRIX[1].xyz);
	vec2 push = wind_sway(root, tall, TIME, stiffness) * along * along * tall * bend;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float g = wind_gust(root, TIME);
	float phase = dot(at, vec3(0.9, 1.3, 0.7)) + COLOR.b * 6.283;
	float bough = wind_bough(at, COLOR.b, root, TIME) * COLOR.g * 0.055 * min(1.0, tall * 0.2);
	// Sprays shiver one by one, each at its own rate.
	float shiver = sin(TIME * (5.0 + 5.0 * fract(COLOR.b * 7.31)) + phase * 5.0) * 0.013 * gust * (0.25 + 1.2 * g) * COLOR.g;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(push.x + shiver, bough + shiver - dot(push, push) * 0.4, push.y);
	if (mirror_only && CAMERA_POSITION_WORLD.y > 0.0) VERTEX = vec3(0.0);
}

void fragment() {
	// A little sharper than the renderer's own pick: leaves, not blots.
	vec4 c = texture(colour, UV, -0.8);
	vec3 base = c.rgb;
	float open = COLOR.r;
	// Cut-outs thin away in the far mips; give back what they lose.
	vec2 size = vec2(textureSize(colour, 0));
	vec2 dx = dFdx(UV * size);
	vec2 dy = dFdy(UV * size);
	float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))) - 0.8);
	ALPHA = c.a * (1.0 + mip * 0.2);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	float green = smoothstep(-0.012, 0.02, base.g - max(base.b, base.r * 0.9));
	base *= mix(vec3(1.0), mix(tint_a, tint_b, own.x) * gain, green);
	if (turning > 0.0) {
		float turn = smoothstep(1.0 - turning, 1.0 - turning * 0.5, own.y + (COLOR.b - 0.5) * 0.25) * green;
		vec3 autumn = mix(turned_a, turned_b, own.x * own.x) * (dot(base, vec3(0.3, 0.59, 0.11)) * 4.2 + 0.02);
		base = mix(base, autumn, turn * 0.85);
	}
	base *= 0.84 + 0.32 * COLOR.b;
	BACKLIGHT = base * vec3(0.9, 0.95, 0.4) * green * open;
	ROUGHNESS = 0.74;
	SPECULAR = 0.2;
	NORMAL_MAP_DEPTH = 0.6;
	// Godot turns the normal of a back face; the crown's stays as it is.
	if (!FRONT_FACING) NORMAL = -NORMAL;
	NORMAL_MAP = texture(relief, UV).rgb;
	ALBEDO = base * mix(0.62, 1.0, smoothstep(0.35, 0.95, open));
	AO = open;
	AO_LIGHT_AFFECT = 0.2;
	ALBEDO *= mix(1.0, 0.82, rain_wet);
	ROUGHNESS = mix(ROUGHNESS, 0.42, rain_wet);
}
