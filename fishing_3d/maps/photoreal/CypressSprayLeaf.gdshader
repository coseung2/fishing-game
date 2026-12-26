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
uniform float fine_far = 1.0;
// Share of the hanging moss a tree bears: from the barest to the fullest.
uniform vec2 share = vec2(1.0, 1.0);
// 1: drawn for the water's mirror camera alone, which looks up from below it.
uniform bool mirror_only = false;
// Start metres, blend half-width, end metres, blend half-width. -1: unbounded.
uniform vec4 ranges = vec4(-1.0, 1.0, -1.0, 1.0);
varying flat vec2 own;
varying vec3 sky_up;
varying vec3 in_crown; // where in its tree the spray hangs, in metres, and how far the eye is
varying float away;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float grain_at(vec3 p) {
	p = fract(floor(p) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
// An even spread of 0..1 fixed to the spray, about a pixel to a grain however
// far it is (after Wyman and McGuire, Hashed Alpha Testing, 2017).
float grain_of(vec3 p, float pixel) {
	float lod = log2(1.0 / max(pixel, 1e-5));
	float t = fract(lod);
	float a = mix(grain_at(p * exp2(floor(lod))), grain_at(p * exp2(ceil(lod)) + 7.0), t);
	float m = min(t, 1.0 - t);
	float n = 1.0 - m;
	return a < m ? a * a / max(2.0 * m * n, 1e-4) : (a < n ? (a - 0.5 * m) / n : 1.0 - (1.0 - a) * (1.0 - a) / max(2.0 * m * n, 1e-4));
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	own = vec2(rand(floor(root.xz * 7.0)), rand(floor(root.zx * 5.0) + 3.7));
	float d = distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float come = ranges.x < 0.0 ? 1.0 : smoothstep(ranges.x - ranges.y, ranges.x + ranges.y, d);
	float gone = ranges.z < 0.0 ? 0.0 : smoothstep(ranges.z - ranges.w, ranges.z + ranges.w, d);
	sky_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	in_crown = VERTEX;
	away = d;
	// One mesh hands over to the next card by card, never through a screen of dots.
	bool bare = tissue == 2 && COLOR.b > mix(share.x, share.y, own.y);
	bool dead_tree = INSTANCE_CUSTOM.w > 0.5;
	if ((mirror_only && CAMERA_POSITION_WORLD.y >= 0.0) || COLOR.b >= come || COLOR.b < gone || bare || dead_tree) {
		VERTEX = vec3(0.0);
	} else {
		if (INSTANCE_CUSTOM.z > 0.5 && model_height > 5.0) VERTEX.y = min(VERTEX.y, model_height * 0.80);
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
			float rhythm = green ? (0.35 * g + 0.22 * sin(TIME * (1.1 + 0.5 * COLOR.b) + phase)) : (0.16 * g + 0.10 * sin(TIME * (0.46 + 0.20 * COLOR.b) + phase));
			float swing = rhythm * gust * COLOR.g * COLOR.g;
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
	// Moss uses wider mip coverage compensation, particularly beyond 40m;
	// its lower frayed third thins out to separate hanging threads.
	bool moss = tissue == 2 && !green;
	if (moss) {
		ALPHA *= mix(1.0, 0.52, smoothstep(0.35, 1.0, COLOR.g + 0.30 * (fract(COLOR.b * 57.3) - 0.5)));
		// Edges break into fine vertical thread bundles, sparser down the drape.
		float sf=sin(UV.x*83.0+sin(UV.y*15.0+COLOR.b*6.0)*2.2)*.5+.5;
		float strands=smoothstep(.40,.72,sf);
		float down=smoothstep(.25,1.,COLOR.g);
		ALPHA *= mix(1.,strands,mix(.30,.94,down));
		float edge=abs(UV.x-.5)*2.;
		ALPHA *= mix(1.,strands,smoothstep(.52,1.,edge)*.92);
	}
	// Once the gaps between needles are finer than a pixel, a cut at one height
	// fills the whole card and it stands there as a single lobed leaf. From
	// there as many grains of it are left out as it lets light through.
	float fine = fine_far * smoothstep(1.2, 2.6, mip);
	float open_share = clamp(texture(base_map, UV, -0.8).a * (moss ? ALPHA / max(leaf.a, 0.02) * 0.95 : 1.15), 0.0, 1.0);
	// (Moss is left out thread by thread, long ways, not in dots.)
	float grain = clamp(grain_of(in_crown * (moss ? vec3(1.0, 0.11, 1.0) : vec3(1.0)), max(length(fwidth(in_crown)) * 0.6, 0.0015)), 0.04, 0.97);
	ALPHA = mix(ALPHA, open_share, fine);
	ALPHA_SCISSOR_THRESHOLD = mix(moss ? 0.34 : 0.4, grain, fine);
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(base_map, 0));
	vec3 nt = texture(relief_map, UV).rgb;
	vec2 slope = nt.rg * 2.0 - 1.0;
	float open = COLOR.r;

	vec3 base = leaf.rgb * mix(vec3(1.0), mix(tint_a, tint_b, own.x), nt.b) * gain;
	// No two trees, and no two sprays, are the same green.
	base *= moss ? mix(0.94, 1.06, own.y) : mix(0.82, 1.16, own.y) * (0.86 + 0.28 * mix(COLOR.b, 0.5, smoothstep(7.0, 20.0, away)));
	if (!FRONT_FACING) NORMAL = -NORMAL;
	// Leaves are thin: one seen from below still glows with the sky above it.
	NORMAL = normalize(mix(NORMAL, sky_up, 0.5 * smoothstep(0.35, -0.5, dot(NORMAL, sky_up))));
	NORMAL_MAP = vec3(nt.rg, 0.5 + 0.5 * sqrt(max(0.0, 1.0 - dot(slope, slope))));
	// A drape has no front and back: threads all round it take the light alike.
	if (moss) NORMAL = normalize(mix(NORMAL, normalize(sky_up + vec3(0.0, 0.0, 0.8)), 0.65));
	NORMAL_MAP_DEPTH = moss ? 0.12 : 0.6;
	ALBEDO = base * mix(0.55, 1.0, smoothstep(0.20, 0.85, open)) * mix(1.0, 0.8, rain_wet);
	// Moss keeps its grey-green reading even when the canopy behind it is in shade.
	float lit=dot(day_light,vec3(0.333));
	float night=1.0-smoothstep(0.25,0.75,lit);
	if (moss) {
		// Grey-green-brown moss keeps a low, matte reflectance (around
		// .13,.135,.10, capped at .20) instead of picking up the blue sky.
		EMISSION = vec3(0.0);
		float lum=dot(base, vec3(0.3, 0.59, 0.11));
		vec3 grey=mix(vec3(lum), base, 0.40);
		// (Most of its light is the blue of the sky: a straw tint keeps it grey-green.)
		ALBEDO = min(grey * mix(vec3(0.37, 0.352, 0.252), vec3(0.47, 0.48, 0.385), rain_wet) * mix(0.55, 1.0, smoothstep(0.25, 0.85, open)) * mix(0.72, 1.18, fract(COLOR.b * 23.7)) * mix(1.0, 0.84, rain_wet), vec3(0.21));
		float nl=dot(ALBEDO, vec3(0.3, 0.59, 0.11));
		ALBEDO = mix(vec3(nl), ALBEDO, mix(1.0, 0.40, night)) * mix(1.0, 0.70, night);
	}
	if (!moss) {
		// Near by each feathery spray carries its own tone (.70-1.15). From further
		// off one differently lit from the next reads as a single great leaf: there
		// whole boughs are light or dark, metres across.
		vec3 c = in_crown * vec3(1.05, 1.5, 1.05) + own.x * 19.0;
		float bough = 0.5 + 0.25 * (sin(c.x + 1.7 * sin(c.y * 0.6)) * sin(c.z + 1.3 * sin(c.x * 0.7)) + sin(c.y * 1.3 + c.x * 0.6) * sin(c.z * 0.9 - c.y * 0.5));
		float spray = fract(COLOR.b * 37.9 + own.x * 5.3);
		ALBEDO *= mix(0.70, 1.15, mix(spray, smoothstep(0.15, 0.85, bough), smoothstep(7.0, 20.0, away) * 0.85));
		// By night leaves lose the sunlit mint cast and read as dark blue-grey silhouettes.
		vec3 nleaf = mix(vec3(dot(base, vec3(0.3, 0.59, 0.11))), base, 0.26) * vec3(0.34, 0.43, 0.56);
		ALBEDO = mix(ALBEDO, nleaf, night * 0.88);
	}
	BACKLIGHT = base * nt.b * through * mix(0.45, 1.0, open) * (moss ? vec3(0.30, 0.28, 0.16) : vec3(0.82, 0.90, 0.38)) * (moss ? mix(1.0, 0.45, night) : mix(1.0, 0.30, night));
	ROUGHNESS = mix(mix(0.76, 0.46, waxy), 0.40, rain_wet);
	SPECULAR = moss ? 0.0 : mix(0.08 + 0.26 * waxy, 0.30, rain_wet) * open;
	AO = mix(0.55, 1.0, smoothstep(0.25, 0.85, open));
	AO_LIGHT_AFFECT = moss ? 0.9 : 0.2;
}
