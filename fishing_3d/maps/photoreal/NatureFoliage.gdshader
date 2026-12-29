shader_type spatial;
// renderer: forward_plus
// Photoreal tier: the nature kit's trees and ground cover (bark and leaf
// scans baked by tools/scenery/nature), swaying in the place's shared wind.
// NatureKit.gd turns each baked glTF material into one of these, and
// MapBase.scenery() each downloaded plant's (MapBase.SWAYING):
//   - colour: the scan, tinted by the piece's vertex colours as the glTF
//     says it should be, its alpha cut at `cutoff` (0 for bark);
//   - normal: the scan's relief, imported as a two-channel normal map (the
//     renderer rebuilds z);
//   - leaves are drawn on both sides and lit through from behind.
// The sway bends the whole piece from its base: nothing moves at the root
// and the top moves most, by the same gusts as the reeds and crowns
// (Wind.gdshaderinc); leaves also flutter on their own. A tree is stiffer
// than a reed. The web never loads it.
render_mode cull_disabled, alpha_to_coverage;
#include "res://maps/Wind.gdshaderinc"

uniform sampler2D colour : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_strength = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
// The Poly Haven plants that MapBase.scenery() sways bring their own tint
// and roughness map (read by roughness_channel); the kit leaves both white.
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D roughness_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 roughness_channel = vec4(0.0, 1.0, 0.0, 0.0);
uniform float cutoff : hint_range(0.0, 1.0) = 0.0;
uniform vec3 backlight : source_color = vec3(0.0);
// The piece's baked height in metres, so the bend runs from its base (y 0)
// to its top whatever it is scaled to.
uniform float piece_height = 1.0;
uniform float stiffness = 1.0;
// How far a leaf flutters on its own, in metres at full gust.
uniform float flutter = 0.0;
// How far a plant's green has gone to straw with the year (set per node, as
// other places share the material).
instance uniform float season : hint_range(0.0, 1.0) = 0.0;

// Split, cover limit, layer (-1 near, +1 middle, 0 ordinary foliage).
instance uniform vec3 cover_lod = vec3(0.0);
// Tidal flat only: clumps whose top stands less than this height (metres)
// above the water plane (y=0) are hidden; 0 leaves every other place as it was.
uniform float tide_cut = 0.0;
// The fallen log only: its bake painted moss over the whole upper half in
// vertex colours. At 1 the bark is wet brown and the moss stays in patches on
// top and in the furrows. 0 leaves every other piece as it was.
uniform float moss_patches : hint_range(0.0, 1.0) = 0.0;
varying float up_facing;
varying flat float coverage;
varying vec3 world_at;
varying float world_top;

float moss_hash(vec3 q) {
	q = fract(q * 0.1031);
	q += dot(q, q.zyx + 31.32);
	return fract((q.x + q.y) * q.z);
}

float moss_noise(vec3 q) {
	vec3 i = floor(q);
	vec3 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	float low = mix(mix(moss_hash(i), moss_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
		mix(moss_hash(i + vec3(0.0, 1.0, 0.0)), moss_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
	float high = mix(mix(moss_hash(i + vec3(0.0, 0.0, 1.0)), moss_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
		mix(moss_hash(i + vec3(0.0, 1.0, 1.0)), moss_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y);
	return mix(low, high, f.z);
}

void vertex() {
	float along = clamp(VERTEX.y / max(piece_height, 0.01), 0.0, 1.0);
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	coverage = 1.0;
	if (cover_lod.z != 0.0) {
		float d = distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
		float mid = smoothstep(cover_lod.x - 4.0, cover_lod.x + 4.0, d);
		coverage = cover_lod.z < 0.0 ? 1.0 - mid : mid * (1.0 - smoothstep(cover_lod.y - 10.0, cover_lod.y, d));
	}
	float tall = piece_height * length(MODEL_MATRIX[1].xyz);
	up_facing = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
	vec2 push = wind_sway(root, tall, TIME, stiffness) * along * along * tall * 0.22;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float g = wind_gust(root, TIME);
	float leaf = sin(TIME * (5.0 + 3.0 * wind_own(root.xz).z) + dot(wp, vec3(2.3, 1.7, 2.9))) * flutter * gust * (0.3 + g) * along;
	// Bending also lowers the top a little, so the piece keeps its length.
	vec2 dir = normalize(wind_dir);
	vec3 moved = vec3(push.x + dir.x * leaf * 0.5, leaf - dot(push, push) * 0.6, push.y + dir.y * leaf * 0.5);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * moved;
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_top = root.y + tall;
}

void fragment() {
	if (tide_cut > 0.0) {
		if (world_top < tide_cut) discard;
		if (CAMERA_POSITION_WORLD.y < 0.0 && world_at.y < 0.0) discard;
	}
	if (coverage < 1.0) {
		// Interleaved gradient noise, inverted for the second mesh.
		float noise = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (cover_lod.z < 0.0 ? noise >= coverage : noise < 1.0 - coverage) {
			discard;
		}
	}
	vec4 c = texture(colour, UV);
	vec3 leaf = c.rgb * COLOR.rgb * tint.rgb;
	if (season > 0.0) {
		float grey = dot(leaf, vec3(0.3, 0.59, 0.11));
		leaf = mix(leaf, grey * vec3(1.42, 1.12, 0.42), season * smoothstep(-0.01, 0.03, leaf.g - leaf.r));
	}
	float sheen = 1.0;
	// Bark and baked moss are darker than this; the sawn ends are lighter.
	if (moss_patches > 0.0 && COLOR.r < 0.22) {
		vec3 bare = c.rgb * tint.rgb * vec3(0.150, 0.090, 0.050);
		vec3 green = c.rgb * tint.rgb * vec3(0.040, 0.062, 0.012);
		float furrow = 1.0 - smoothstep(0.15, 0.35, c.r);
		float room = max(smoothstep(0.35, 0.9, up_facing), 0.7 * furrow * smoothstep(-0.1, 0.4, up_facing));
		float spots = moss_noise(world_at * 6.0) * 0.65 + moss_noise(world_at * 17.0) * 0.35;
		float mossy = room * smoothstep(0.46, 0.60, spots);
		leaf = mix(leaf, mix(bare, green, mossy), moss_patches);
		sheen = mix(1.0, mix(0.62, 1.0, mossy), moss_patches);
	}
	ALBEDO = leaf;
	ROUGHNESS = roughness * dot(texture(roughness_map, UV), roughness_channel) * sheen;
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = relief_strength;
	BACKLIGHT = backlight;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	// The cut's own edge spread over the samples, or a far wood crawls.
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(colour, 0));
}
