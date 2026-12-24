shader_type spatial;
// renderer: forward_plus
// Leaf sprays of modelled trees (tools/scenery/sprays): each card is a
// photograph of real modelled leaves, hung on its own twig.
//   - vertex colour: r how open to the sky the spray is, g how far it swings,
//     b a number of its own;
//   - the normals point out of the crown, so a tree is lit as one volume;
//   - blue of the second texture: how much light comes through (leaf 1, twig 0).
render_mode cull_disabled, alpha_to_coverage;
global uniform float rain_wet;
global uniform vec3 day_light; // 0 dry, 1 soaked: WeatherLook.gd
#include "res://maps/Wind.gdshaderinc"
uniform int tissue = 1; // 1 leaves on a twig, 2 a hanging drape
uniform bool green = false; // the drape is a leafy vine, not grey moss
uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief_map : filter_linear_mipmap_anisotropic, repeat_disable;
// The factor that keeps as much leaf over the cut in each mip as in the full
// picture (sprays.py: Atlas.keep), or far crowns thin out or clot.
uniform float keep[8];
uniform float model_height = 20.0;
// How the whole tree leans in the wind: has to match its bark's shader.
uniform float lean = 0.075;
uniform float stiffness = 9.2;
uniform vec3 tint_a : source_color = vec3(1.0);
uniform vec3 tint_b : source_color = vec3(1.0);
uniform float gain = 1.0;
uniform float through = 1.0;
uniform float waxy = 0.0;
// Share of the hanging moss a tree bears: from the barest to the fullest.
uniform vec2 share = vec2(1.0, 1.0);
// 1: drawn for the water's mirror camera alone, which looks up from below it.
uniform bool mirror_only = false;
// Start metres, blend half-width, end metres, blend half-width. -1: unbounded.
uniform vec4 ranges = vec4(-1.0, 1.0, -1.0, 1.0);
varying flat vec2 own;
varying vec3 sky_up;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	own = vec2(rand(floor(root.xz * 7.0)), rand(floor(root.zx * 5.0) + 3.7));
	float d = distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float come = ranges.x < 0.0 ? 1.0 : smoothstep(ranges.x - ranges.y, ranges.x + ranges.y, d);
	float gone = ranges.z < 0.0 ? 0.0 : smoothstep(ranges.z - ranges.w, ranges.z + ranges.w, d);
	sky_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	// One mesh hands over to the next card by card, never through a screen of dots.
	bool bare = tissue == 2 && COLOR.b > mix(share.x, share.y, own.y);
	if ((mirror_only && CAMERA_POSITION_WORLD.y >= 0.0) || COLOR.b >= come || COLOR.b < gone || bare) {
		VERTEX = vec3(0.0);
	} else {
		float tall = model_height * length(MODEL_MATRIX[1].xyz);
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 move = vec3(0.0);
		if (lean > 0.0) {
			float u = clamp(VERTEX.y / model_height, 0.0, 1.0);
			vec2 sway = wind_sway(root, tall, TIME, stiffness) * min(tall * lean, 1.45) * u * u;
			move = vec3(sway.x, -dot(sway, sway) * 0.12, sway.y);
		}
		float g = wind_gust(at, TIME);
		float phase = dot(at, vec3(0.9, 1.3, 0.7)) + COLOR.b * 6.283;
		if (tissue == 2) {
			// A drape swings like a pendulum, its foot farthest.
			vec2 w = normalize(wind_dir);
			float swing = (0.35 * g + 0.22 * sin(TIME * (1.1 + 0.5 * COLOR.b) + phase)) * gust * COLOR.g * COLOR.g;
			move += vec3(w.x, 0.0, w.y) * swing + vec3(-w.y, 0.0, w.x) * swing * 0.4 * sin(TIME * 0.7 + phase * 2.0);
		} else {
			float bough = wind_bough(at, COLOR.b, root, TIME) * COLOR.g * 0.05;
			float shiver = sin(TIME * (5.0 + 5.0 * fract(COLOR.b * 7.31)) + phase * 5.0) * 0.012 * gust * (0.25 + 1.2 * g) * COLOR.g;
			move += vec3(shiver, bough + shiver, 0.0);
		}
		VERTEX += inverse(mat3(MODEL_MATRIX)) * move;
	}
}

void fragment() {
	float mip = clamp(textureQueryLod(base_map, UV).y, 0.0, 6.99);
	int low = int(mip);
	vec4 leaf = texture(base_map, UV);
	ALPHA = clamp(leaf.a * mix(keep[low], keep[low + 1], fract(mip)), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(base_map, 0));
	vec3 nt = texture(relief_map, UV).rgb;
	vec2 slope = nt.rg * 2.0 - 1.0;
	float open = COLOR.r;
	bool moss = tissue == 2 && !green;
	// Spanish moss is grey with a green cast, not straw; warmer where only the sky's blue reaches it.
	if (moss) leaf.rgb = mix(vec3(dot(leaf.rgb, vec3(0.3, 0.59, 0.11))), leaf.rgb, 0.50) * vec3(0.58, 0.64, 0.48) * mix(vec3(1.0, 0.98, 0.90), vec3(1.0), open);
	vec3 base = leaf.rgb * mix(vec3(1.0), mix(tint_a, tint_b, own.x), nt.b) * gain;
	// No two trees, and no two sprays, are the same green.
	base *= mix(0.82, 1.16, own.y) * (0.86 + 0.28 * COLOR.b);
	if (!FRONT_FACING) NORMAL = -NORMAL;
	// Leaves are thin: one seen from below still glows with the sky above it.
	NORMAL = normalize(mix(NORMAL, sky_up, 0.5 * smoothstep(0.35, -0.5, dot(NORMAL, sky_up))));
	NORMAL_MAP = vec3(nt.rg, 0.5 + 0.5 * sqrt(max(0.0, 1.0 - dot(slope, slope))));
	NORMAL_MAP_DEPTH = moss ? 0.35 : 0.6;
	ALBEDO = base * mix(0.62, 1.0, smoothstep(0.1, 0.8, open)) * mix(1.0, 0.8, rain_wet);
	// Moss keeps its grey-green reading even when the canopy behind it is in shade.
	float lit=dot(day_light,vec3(0.333));
	float night=1.0-smoothstep(0.25,0.75,lit);
	if (moss) {
		// Day moss keeps a faint grey-green lift; at night it takes the moon's
		// blue-grey with saturation cut 60%, and emits nothing of its own.
		EMISSION = vec3(0.085, 0.095, 0.070) * (0.55 + 0.45 * nt.b) * mix(0.65, 1.0, smoothstep(0.1, 0.8, open)) * (1.0 - night);
		float lum=dot(ALBEDO, vec3(0.3, 0.59, 0.11));
		ALBEDO = mix(vec3(lum), ALBEDO, mix(1.0, 0.40, night)) * mix(1.0, 0.70, night);
	}
	if (!moss) {
		// By night leaves lose the sunlit mint cast and read as dark blue-grey silhouettes.
		vec3 nleaf = mix(vec3(dot(base, vec3(0.3, 0.59, 0.11))), base, 0.26) * vec3(0.34, 0.43, 0.56);
		ALBEDO = mix(ALBEDO, nleaf, night * 0.88);
	}
	BACKLIGHT = base * nt.b * through * mix(0.45, 1.0, open) * (moss ? vec3(0.44, 0.47, 0.32) : vec3(0.82, 0.90, 0.38)) * (moss ? mix(1.0, 0.45, night) : mix(1.0, 0.30, night));
	ROUGHNESS = mix(mix(0.76, 0.46, waxy), 0.40, rain_wet);
	SPECULAR = mix(0.08 + 0.26 * waxy, 0.30, rain_wet) * open;
	AO = moss ? mix(0.38, 1.0, open) : open;
	AO_LIGHT_AFFECT = moss ? 0.55 : 0.2;
}
