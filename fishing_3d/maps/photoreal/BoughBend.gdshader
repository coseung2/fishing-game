shader_type spatial;
// renderer: forward_plus
// A cypress bough hung with a yo-yo reel (assets/photoreal/cypress/yoyo/bough.glb).
// The pivot sits on the trunk bark, +X runs out along the bough and +Y is up.
// The model stores the bending weight in vertex colour G (0 at the trunk, 1 at
// the tip), so a fish pulling the tip down is drawn as a smooth bend from the
// base rather than a rigid turn of the whole bough. YoYoBayou gives each bough
// its own copy of this material and sets `bend` in radians (positive bends the
// tip down), moving the reel, twine, line and tag on CPU with the same weighted
// rotation. The first root_flare_len metres flare the root 1.6-1.8x into the
// trunk and blend the touching root_blend metres towards the trunk's bleached
// bark, tone and stain; the trunk mesh is untouched. The bough's own bark
// material is carried over (albedo, normal, roughness, metallic, AO); vertex
// colour is never multiplied into albedo.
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
// 밑동은 줄기 쪽으로 나팔처럼 벌어지고(30 cm에 걸쳐 1.6~1.8배) 닿는 6 cm는
// 줄기 껍질 색으로 섞어 경계를 감춘다. 줄기 메시는 건드리지 않는다.
uniform float root_flare = 1.72;
uniform float root_flare_len = 0.30;
uniform float root_blend = 0.06;
uniform sampler2D trunk_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float trunk_tone = 1.0;
uniform float trunk_stain = 0.0;

varying vec3 root_local;

void vertex() {
	root_local = VERTEX;
	float w = clamp(COLOR.g, 0.0, 1.0);
	float a = bend * w;
	float c = cos(a);
	float s = sin(a);
	// Flare the root about the branch axis before bending. The bend weight is
	// zero at the root, so this only shapes the connection at the trunk.
	float t = clamp(VERTEX.x / max(root_flare_len, 0.001), 0.0, 1.0);
	float u = 1.0 - t;
	float flare = 1.0 + (root_flare - 1.0) * pow(u, 1.7);
	float dflare = 0.0;
	if (t < 1.0) {
		dflare = -(root_flare - 1.0) * 1.7 / max(root_flare_len, 0.001) * pow(u, 0.7);
	}
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	p.y *= flare;
	p.z *= flare;
	float inv = 1.0 / max(flare, 0.001);
	n.x = n.x - (dflare * inv) * (VERTEX.y * NORMAL.y + VERTEX.z * NORMAL.z);
	n.y *= inv;
	n.z *= inv;
	n = normalize(n);
	VERTEX = vec3(p.x * c + p.y * s, -p.x * s + p.y * c, p.z);
	NORMAL = vec3(n.x * c + n.y * s, -n.x * s + n.y * c, n.z);
}

void fragment() {
	vec3 bark = albedo_color.rgb * texture(albedo_tex, UV).rgb;
	float blend = 1.0 - smoothstep(0.0, max(root_blend, 0.001), clamp(root_local.x, 0.0, 1.0));
	// The trunk's own shade: bleached scan, per-tree tone and stain.
	vec3 tex = texture(trunk_tex, vec2(root_local.z * 1.35 + 0.37, root_local.y * 0.8 + 0.21)).rgb;
	const vec3 EYE = vec3(0.2126, 0.7152, 0.0722);
	float lum = dot(tex, EYE);
	vec3 bleached = vec3(lum) * vec3(1.08, 1.02, 0.93);
	float unbleached = mix(0.26, 0.66, trunk_tone * trunk_tone);
	vec3 trunk = mix(bleached, tex, unbleached) * mix(1.02, 1.25, trunk_stain) * trunk_tone * 0.95;
	ALBEDO = mix(bark, trunk, clamp(blend * 1.10, 0.0, 1.0));
	float rough = roughness * (use_roughness ? dot(texture(roughness_tex, UV), roughness_channel) : 1.0);
	ROUGHNESS = mix(rough, 0.86, blend * 0.65);
	METALLIC = metallic * (use_metallic ? dot(texture(metallic_tex, UV), metallic_channel) : 1.0);
	AO = use_ao ? dot(texture(ao_tex, UV), ao_channel) : 1.0;
	AO_LIGHT_AFFECT = 0.25;
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
}
