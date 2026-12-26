shader_type spatial;
// renderer: forward_plus
// A cypress bough hung with a yo-yo reel (assets/photoreal/cypress/yoyo/bough.glb).
// The pivot sits on the trunk bark, +X runs out along the bough and +Y is up.
// The model stores the bending weight in vertex colour G (0 at the trunk, 1 at
// the tip), so a fish pulling the tip down is drawn as a smooth bend from the
// base rather than a rigid turn of the whole bough. YoYoBayou gives each bough
// its own copy of this material and sets `bend` in radians (positive bends the
// tip down), moving the reel, twine, line and tag on CPU with the same weighted
// rotation. The bough's own bark material is carried over (albedo, normal,
// roughness, metallic, AO); vertex colour is never multiplied into albedo.
uniform float bend = 0.0;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform bool use_normal = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_strength = 1.0;
uniform bool use_ao = false;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 ao_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform bool use_roughness = false;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 roughness_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float roughness = 1.0;
uniform bool use_metallic = false;
uniform sampler2D metallic_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 metallic_channel = vec4(0.0, 1.0, 0.0, 0.0);
uniform float metallic = 0.0;

void vertex() {
	float w = clamp(COLOR.g, 0.0, 1.0);
	float a = bend * w;
	float c = cos(a);
	float s = sin(a);
	VERTEX = vec3(VERTEX.x * c + VERTEX.y * s, -VERTEX.x * s + VERTEX.y * c, VERTEX.z);
	NORMAL = vec3(NORMAL.x * c + NORMAL.y * s, -NORMAL.x * s + NORMAL.y * c, NORMAL.z);
}

void fragment() {
	ALBEDO = albedo_color.rgb * texture(albedo_tex, UV).rgb;
	ROUGHNESS = roughness * (use_roughness ? dot(texture(roughness_tex, UV), roughness_channel) : 1.0);
	METALLIC = metallic * (use_metallic ? dot(texture(metallic_tex, UV), metallic_channel) : 1.0);
	AO = use_ao ? dot(texture(ao_tex, UV), ao_channel) : 1.0;
	AO_LIGHT_AFFECT = 0.25;
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
}
