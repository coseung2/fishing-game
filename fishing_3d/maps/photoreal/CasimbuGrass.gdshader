shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;
// Individually curved Poly Haven grass scan leaves. UVs stay the original
// photographic blade atlas; no plant-wide billboards or broad painted spears.
#include "res://maps/Wind.gdshaderinc"
uniform sampler2D leaf_color : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float stiffness = 1.55;
// Split, maximum distance, and near(-1)/mid(+1); 6m complementary overlap.
instance uniform vec3 cover_lod = vec3(16.0, 70.0, -1.0);
varying float rise;
varying flat float cover;
varying flat float variation;
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	// The scan baker stores relative blade position in COLOR.g. No need to
	// infer it from y of a large clump that is on a sloping bank.
	rise = COLOR.g;
	float tall = length(MODEL_MATRIX[1].xyz);
	vec2 push = wind_sway(root, tall, TIME, stiffness) * rise * rise * tall * 0.21;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(push.x, -dot(push,push)*0.50, push.y);
	float d = distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float mid = smoothstep(cover_lod.x - 3.0, cover_lod.x + 3.0, d);
	// The water mirror camera is below the y=0 surface. Its only
	// visible grass level is the original mid mesh; avoid a near hole.
	if (CAMERA_POSITION_WORLD.y < -0.015) mid = 1.0;
	cover = cover_lod.z < 0.0 ? 1.0-mid : mid*(1.0-smoothstep(cover_lod.y-8.0,cover_lod.y,d));
	variation = wind_own(root.xz).x;
}
void fragment() {
	if (cover < 1.0) {
		float n = fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(0.06711056,0.00583715))));
		if (cover_lod.z < 0.0 ? n >= cover : n < 1.0-cover) discard;
	}
	vec4 col = texture(leaf_color, UV);
	vec3 base = col.rgb * tint * mix(0.83,1.13,variation);
	// Scan metadata encodes openings, blade height, and random tint; not RGB.
	base *= mix(0.57,1.03,smoothstep(0.40,1.0,COLOR.r));
	base *= mix(0.88,1.08,COLOR.b);
	ALBEDO = base;
	NORMAL_MAP = texture(leaf_normal,UV).rgb;
	NORMAL_MAP_DEPTH = 0.60;
	ROUGHNESS = mix(0.83,0.95,rise);
	SPECULAR = 0.20;
	BACKLIGHT = base*vec3(.50,.58,.27);
	ALPHA = col.a;
	ALPHA_SCISSOR_THRESHOLD = 0.40;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(leaf_color,0));
}
