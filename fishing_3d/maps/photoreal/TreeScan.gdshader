shader_type spatial;
// renderer: forward_plus
// Photoscanned trees (tools/scenery/trees): twig sprays photographed from the
// scan's own needles and leaves.
//   - vertex colour: r how open to the sky the spray is (0.4 inside the
//     crown), g how far out on its branch, b a number of its own;
//   - the normals point out of the crown, so a tree is lit as one volume
//     and no spray shows as a flat sheet;
//   - every tree takes its own shade between the two tints.
render_mode cull_disabled, alpha_to_coverage;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
global uniform vec3 day_light; // WeatherLook.gd
// How many mip levels sharper than usual the view reads (Graphics.gd), which
// far leaves do without: read so, they crawl. far_soft 0 turns that off.
global uniform float leaf_mip_back;
uniform float far_soft = 1.0;
// Place-set night fill: keeps a wood readable without raising ambient light.
uniform float night_lift = 0.0;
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
uniform vec3 turned_c : source_color = vec3(0.84, 0.62, 0.14);
// Late October: how far the green itself has gone to olive and straw.
uniform float season = 0.0;
uniform float gain = 1.0;
// 1: drawn for the water's mirror camera alone, which looks up from below it.
uniform bool mirror_only = false;
// Tall trees in a stand drop their lowest boughs for want of light: metres of
// bare trunk under the crown (0 leaves the scan as it is).
uniform float pruned = 0.0;
// r50: prune all tall trees from a height above ground, independent of size.
uniform float prune_floor = 0.0;
// Fixed metres above the trunk base below which no leaf spray is drawn. Used
// with TreeBark's stem prune so no needles are left floating on cut boughs.
uniform float prune_world = 0.0;
// r50: dither leaves away within this camera distance (0 keeps the old look).
uniform float near_fade = 0.0;
// Extra light through leaves inside a dense wood (1 keeps the old look).
uniform float backlight_gain = 1.0;
// r58: far hillside leaves at night are dark, colourless silhouettes, quieter
// than the sky. 0 leaves every place as it was; 1 dims leaves beyond the
// distance window (night only) by night_far_lift (emission), night_far_dim
// (lit colour) and leaves night_far_sat of their chroma. Near woods keep the
// night_lift the place gave them.
uniform float night_far = 0.0;
uniform float night_far_start = 40.0;
uniform float night_far_end = 44.0;
uniform float night_far_lift = 0.24;
uniform float night_far_dim = 0.14;
uniform float night_far_sat = 0.0;
// For the trees that only cast shade: how much of the canopy stands open. The
// gaps run along the light, through every crown in the way, so whole patches
// of sun reach the floor (0: none).
uniform float gaps = 0.0;
// How bright the stems are beside the leaves.
uniform float stem = 1.0;
varying float sky;
varying flat vec2 own;
// How far the middle distance's looks have come in on this tree: 0 for one near
// by, which is drawn as it always was, 1 from far_full metres. Only the trees
// of a wood take it (not ground cover).
uniform float far_from = 27.0;
uniform float far_full = 40.0;
varying flat float far_look;
// Middle distance, 1: each spray stands in tiers, lit above and shaded below
// (0: flat, as the crown's one round normal leaves it). The atlas holds square
// pictures, spray_columns across (ScanTrees).
uniform float far_layers = 1.0;
uniform float spray_columns = 8.0;
// Middle distance, 1: deeper shade inside the crown and brighter tips, from the
// vertex colours (r open to the sky, g how far out). 0 turns it off.
uniform float far_hollow = 1.0;
// Middle distance, 1: the sprays of one tree come near one another in colour,
// the trees differ, and the turned leaves are less loud. 0 turns it off.
uniform float far_even = 1.0;
// 1 for trees that stand in a wood.
uniform float wooded = 0.0;
varying float rise;
varying flat float hollow;
varying float lift;
varying vec3 sky_up;
varying vec3 leaf_wp;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float patchy(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rand(i), rand(i + vec2(1.0, 0.0)), f.x), mix(rand(i + vec2(0.0, 1.0)), rand(i + 1.0), f.x), f.y);
}

// Metres round the eye within which a weed leans aside (Wind.gdshaderinc); 0: never.
uniform float parting = 0.0;
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	own = vec2(rand(floor(root.xz * 7.0)), rand(floor(root.zx * 5.0) + 3.7));
	far_look = step(0.5, wooded) * smoothstep(far_from, far_full, distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
	float scale_y = length(MODEL_MATRIX[1].xyz);
	lift = VERTEX.y * scale_y - (pruned * smoothstep(4.0, 8.0, piece_height * scale_y) + prune_floor * smoothstep(2.5, 4.0, piece_height * scale_y)) * (0.7 + 0.6 * own.y) - prune_world;
	sky_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float along = clamp(VERTEX.y / piece_height, 0.0, 1.0);
	float tall = piece_height * length(MODEL_MATRIX[1].xyz);
	rise = along;
	hollow = smoothstep(0.30, 0.62, patchy(root.xz * 0.045 + 9.0) * 0.7 + patchy(root.xz * 0.11) * 0.3);
	vec2 push = wind_sway(root, tall, TIME, stiffness) * along * along * tall * bend;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float g = wind_gust(root, TIME);
	float phase = dot(at, vec3(0.9, 1.3, 0.7)) + COLOR.b * 6.283;
	float bough = wind_bough(at, COLOR.b, root, TIME) * COLOR.g * 0.055 * min(1.0, tall * 0.2);
	// Sprays shiver one by one, each at its own rate.
	float shiver = sin(TIME * (5.0 + 5.0 * fract(COLOR.b * 7.31)) + phase * 5.0) * 0.013 * gust * (0.25 + 1.2 * g) * COLOR.g;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * (vec3(push.x + shiver, bough + shiver - dot(push, push) * 0.4, push.y)
			+ make_way(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz, max(at.y - root.y, 0.0), parting));
	if (gaps > 0.0) {
		// In the shadow pass the camera is the sun.
		vec3 to_sun = normalize(INV_VIEW_MATRIX[2].xyz);
		vec2 lit_at = at.xz - to_sun.xz * (at.y / max(to_sun.y, 0.2));
		sky = patchy(lit_at * 0.33) * 0.6 + patchy(lit_at * 1.1 + 31.0) * 0.4;
	}
	if (mirror_only && CAMERA_POSITION_WORLD.y > 0.0) VERTEX = vec3(0.0);
	leaf_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Colour a little sharper than the renderer's own pick, so that leaves are
	// leaves and not blots; the cut a little softer, or a far wood crawls.
	// Not the mirror's trees, whose view is not sharpened, nor the shade's.
	float soft = mirror_only || gaps > 0.0 ? 0.0 : leaf_mip_back * far_look * far_soft;
	vec4 c = vec4(texture(colour, UV, soft - 0.2).rgb, texture(colour, UV, soft + 0.3).a);
	vec3 base = c.rgb;
	float open = COLOR.r;
	// Cut-outs thin away in the far mips; give back what they lose.
	vec2 size = vec2(textureSize(colour, 0));
	vec2 dx = dFdx(UV * size);
	vec2 dy = dFdy(UV * size);
	vec3 step_x = dFdx(VERTEX);
	vec3 step_y = dFdy(VERTEX);
	float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))) - 0.8);
	ALPHA = c.a * (1.0 + mip * 0.2);
	if (near_fade > 0.0) {
		float fd = length(CAMERA_POSITION_WORLD - leaf_wp);
		float fade = smoothstep(near_fade * 0.72, near_fade, fd);
		float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (dither > fade) discard;
	}
	if (pruned > 0.0 || prune_world > 0.0) ALPHA *= smoothstep(-0.5, 0.35, lift + (COLOR.b - 0.5) * 1.6);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	// The cut's own edge spread over the samples, or a far wood crawls.
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(colour, 0));
	if (gaps > 0.0) {
		// Trunks still draw their lines across the light.
		ALPHA *= max(1.0 - smoothstep(1.0 - gaps - 0.03, 1.0 - gaps + 0.03, sky), 1.0 - smoothstep(0.03, 0.10, COLOR.g));
	}
	float green = smoothstep(-0.012, 0.02, base.g - max(base.b, base.r * 0.9));
	base *= mix(vec3(stem), mix(tint_a, tint_b, own.x) * gain, green);
	base = mix(base, dot(base, vec3(0.3, 0.59, 0.11)) * vec3(1.22, 1.04, 0.36), season * green);
	float even = far_look * far_even;
	if (turning > 0.0) {
		// The top and the outside of a crown turn first.
		float turn = smoothstep(1.0 - turning, 1.0 - turning * 0.35, own.y + (COLOR.b - 0.5) * mix(0.4, 0.08, even) + (rise - 0.5) * 0.25) * green;
		float hue = fract(own.x * 3.1 + own.y) + (COLOR.b - 0.5) * mix(0.25, 0.05, even);
		vec3 autumn = mix(mix(turned_c, turned_a, smoothstep(0.30, 0.65, hue)), turned_b, smoothstep(0.76, 1.02, hue)) * (dot(base, vec3(0.3, 0.59, 0.11)) * 4.2 + 0.02);
		autumn = mix(autumn, vec3(dot(autumn, vec3(0.3, 0.59, 0.11))), 0.18 * even);
		base = mix(base, autumn, turn * 0.85);
	}
	base *= mix(0.84 + 0.32 * COLOR.b, 1.0, 0.75 * even);
	// Tree by tree, a warmer or a cooler green.
	base *= mix(vec3(1.0), mix(vec3(1.08, 1.0, 0.86), vec3(0.90, 1.0, 1.08), fract(own.x * 5.7 + own.y * 2.3)), even * green);
	// No two trees are the same green, and a wood is dark under its lit tops.
	base *= mix(0.68, 1.26, fract(own.x * 7.31 + own.y * 3.7));
	base *= mix(1.0, mix(0.52, 1.08, smoothstep(0.05, 0.75, rise)) * mix(0.50, 1.16, hollow), wooded);
	// The palest leaves would burn out to pink and mint in the sun.
	base = mix(vec3(dot(base, vec3(0.3, 0.59, 0.11))), base, 0.90);
	base /= 1.0 + 1.2 * max(dot(base, vec3(0.3, 0.59, 0.11)) - 0.13, 0.0);
	// The crown's normal is one for a whole spray, so at a distance, where the
	// leaves' own relief has averaged away, each is one flat dab of colour.
	float tiers = far_look * far_layers;
	float higher = 0.0; // -0.5 the spray's foot to 0.5 its top
	if (tiers > 0.0) {
		// Which way the picture's v runs on this spray, from the screen's steps.
		vec3 run = (step_y * dx.x - step_x * dy.x) * sign(dx.x * dy.y - dy.x * dx.y);
		float up = dot(run, sky_up) / max(length(run), 1e-8);
		higher = (fract(UV.y * size.y * spray_columns / size.x) - 0.5) * up * tiers;
		vec3 face = normalize(cross(step_x, step_y));
		face *= sign(dot(face, VIEW));
		float under = smoothstep(0.1, 0.7, -dot(face, sky_up)) * tiers;
		base *= (1.0 + 0.6 * higher) * mix(1.0, 0.72, under);
	}
	BACKLIGHT = base * vec3(1.05, 1.1, 0.45) * green * mix(0.45, 1.0, open) * backlight_gain;
	ROUGHNESS = 0.74;
	// At a low sun even a little sheen veils whole crowns in pink and mint.
	SPECULAR = 0.12 * rain_wet;
	NORMAL_MAP_DEPTH = 0.6;
	// Godot turns the normal of a back face; the crown's stays as it is.
	if (!FRONT_FACING) NORMAL = -NORMAL;
	// Leaves are thin: one seen from below still glows with the sky above it.
	NORMAL = normalize(mix(NORMAL, sky_up, 0.55 * smoothstep(0.35, -0.5, dot(NORMAL, sky_up))));
	// The upper half turns to the sky and the lower from it, for the sun too.
	NORMAL = normalize(NORMAL + sky_up * higher * 1.2);
	NORMAL_MAP = texture(relief, UV, soft).rgb;
	float night_lift_mix = 1.0 - smoothstep(0.22, 0.70, dot(day_light, vec3(0.333333)));
	float far_k = night_lift_mix * night_far
			* smoothstep(night_far_start, night_far_end, length(CAMERA_POSITION_WORLD - leaf_wp));
	float far_lum = dot(base, vec3(0.3, 0.59, 0.11));
	base = mix(base, vec3(far_lum), far_k * (1.0 - night_far_sat));
	BACKLIGHT *= mix(1.0, night_far_dim, far_k);
	ALBEDO = base * mix(0.74, 1.0, smoothstep(0.35, 0.95, open));
	ALBEDO *= mix(1.0, night_far_dim, far_k);
	AO = open;
	AO_LIGHT_AFFECT = 0.2;
	// Only the trees' shadow meshes shade one another, so a crown has little
	// depth of its own far off.
	float hollowed = far_look * far_hollow;
	float depth = mix(1.0, mix(0.62, 1.08, smoothstep(0.42, 0.95, open)) * mix(0.93, 1.07, COLOR.g), hollowed);
	ALBEDO *= depth;
	BACKLIGHT *= depth;
	AO *= mix(1.0, open, hollowed);
	ALBEDO *= mix(1.0, 0.82, rain_wet);
	ROUGHNESS = mix(ROUGHNESS, 0.42, rain_wet);
	// Lift the outer and upper leaves; the hollow inside the crown stays dark.
	float lift_mask = smoothstep(0.24, 0.86, open * 0.72 + rise * 0.52 + (COLOR.g - 0.5) * 0.18);
	EMISSION = base * vec3(0.56, 0.68, 0.88) * night_lift_mix * night_lift * (0.20 + 0.80 * lift_mask)
			* mix(1.0, night_far_lift, far_k);
}
