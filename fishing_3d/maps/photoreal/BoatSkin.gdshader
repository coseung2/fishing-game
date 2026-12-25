shader_type spatial;
// renderer: forward_plus
// A working fishing boat's painted plastic (FRP under gelcoat), its plated
// steel and its ropes, worn as salt, sun and diesel wear them: chalk where the
// sun stands, grey runs under every edge that drips, rust weeping from the
// fittings, dirt where the deck is hosed against a wall, scuffs at hand and
// knee. All of it is worked out in the boat's own metres (CharterBoat.gd).
global uniform float rain_wet;
global uniform vec3 day_light;

uniform vec3 paint : source_color = vec3(0.80, 0.80, 0.77);
uniform float gloss = 0.34;
uniform float metal = 0.0;
// How much runs, rust and dirt it has gathered, 0 to 1.
uniform float runs = 0.6;
uniform float rust = 0.4;
uniform float dirt = 0.5;
// The floor it stands on, where splashed dirt gathers (y, in the boat).
uniform float floor_y = 1.05;
// The deck line in the boat's own frame (the cabin's window sills sit above).
const float DECK_Y = 1.05;
// The hull: a band under the sheer (COLOR.r is metres below it over 2.5), the
// boot stripe and the antifouling at the water.
uniform float hull = 0.0;
uniform vec3 band_paint : source_color = vec3(0.16, 0.33, 0.55);
uniform vec3 bottom_paint : source_color = vec3(0.23, 0.10, 0.08);
// Scuppers drain down the side every so many metres from this z.
uniform float drain_every = 1.5;
uniform float drain_at = 0.4;
// Laid rope: strands round U, along V.
uniform float rope = 0.0;
// How hard it has been used: stains, scratches, dulled and chipped paint.
uniform float wear = 0.0;
uniform sampler2D stains : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
// Where water runs down it from: 0 nowhere, 1 an edge COLOR.r * 2.5 metres
// above, 2 a wheelhouse's eave and its window sills.
uniform float drips = 0.0;
// For 2: how high over floor_y the sills and the eave stand.
uniform vec2 edges = vec2(1.22, 2.17);
// The top of the antifouling, over the still waterline: the boot stripe stands
// on it, so that no pale paint goes under as she rolls.
uniform float load_line = 0.30;
// The inside of a bulwark: laid by hand, seen close to, dirty along its foot.
uniform float inside = 0.0;
// The water's mirror must not see what is under the water.
uniform float mirror_level = -10000.0;
// Lighthouse and station lights keep their paint in the moon's own light.
uniform float night_keep = 0.0;
// The swell the sea is drawn with, so the wet line on the hull and what is cut
// under it follow the water's own height the hour she rises and falls.
uniform float swell = 0.0;
uniform vec2 sea_offset = vec2(0.0);
#include "res://maps/Swell.gdshaderinc"

varying vec3 p;
varying vec3 ln;
varying float world_y;
varying float water_y;

float h1(vec2 q) { vec3 a = fract(q.xyx * 0.1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
float n2(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + 1.0), f.x), f.y);
}
float fbm(vec2 q) { return n2(q) * 0.53 + n2(q * 2.13 + 7.1) * 0.27 + n2(q * 4.37 + 3.3) * 0.13 + n2(q * 9.1) * 0.07; }

// Weather film as on the harbour stone: a slow wash, a run down a steep face, a
// coarse grain and a fine dust, all added and cut by one threshold so the edge
// of dirt breaks up naturally instead of fading as a neat airbrush band.
float film_at(vec2 wall, float steep, float tone) {
	float runny = fbm(vec2(wall.x * 5.2, wall.y * .55) + 31.0);
	float speck = fbm(wall * 23.0 + 3.0);
	return mix(fbm(wall * 1.1 + 5.0), runny, .62 * steep) + .42 * (speck - .5) + .20 * (n2(wall * 70.0) - .5) + .34 * (tone - .5) + .30 * (n2(wall * .42 + 9.0) - .5);
}

// Runs of dirty water: x along the wall, d metres below the edge they leave.
// Here and there one, each its own length and strength, thinning as it goes.
float drip(float x, float d, float wide, float chance, float seed) {
	float cell = floor(x / wide);
	float own = h1(vec2(cell, seed));
	if (own > chance || d < 0.0) return 0.0;
	float k = h1(vec2(cell, seed + 7.0));
	float long = 0.05 + 0.75 * k * k;
	float w = 0.009 + 0.024 * h1(vec2(cell, seed + 13.0));
	float at = (0.2 + 0.6 * h1(vec2(cell, seed + 3.0))) * wide + 0.022 * (n2(vec2(d * 5.0, cell + seed)) - 0.5);
	float off = abs(x - cell * wide - at);
	float broken = 0.50 + 0.50 * n2(vec2(x * 55.0 + seed, d * 7.5));
	return (1.0 - smoothstep(w * 0.25, w * (1.0 + 0.9 * d / long), off)) * (1.0 - smoothstep(long * 0.2, long, d)) * smoothstep(0.0, 0.018, d) * (0.35 + 0.65 * k) * broken;
}

// A soft rust stain weeping from a fitting: broader and patchier than a dirt
// run, fading into the paint, never a hard thin line that could read as a cord.
float weep(float x, float d, float wide, float chance, float seed) {
	float cell = floor(x / wide);
	float own = h1(vec2(cell, seed));
	if (own > chance || d < 0.0) return 0.0;
	float k = h1(vec2(cell, seed + 7.0));
	float long = 0.08 + 0.55 * k * k;
	float w = 0.012 + 0.028 * h1(vec2(cell, seed + 13.0));
	float at = (0.2 + 0.6 * h1(vec2(cell, seed + 3.0))) * wide;
	float off = abs(x - cell * wide - at);
	float grain = 0.42 + 0.58 * n2(vec2(x * 68.0 + seed, d * 8.0));
	return (1.0 - smoothstep(w * 0.15, w * (1.0 + 0.7 * d / long), off)) * (1.0 - smoothstep(long * 0.25, long, d)) * smoothstep(0.0, 0.022, d) * grain * (0.35 + 0.65 * k);
}

// A rust weep from a real fitting at `origin`: its width .5-4 cm and length
// 3-35 cm differ widely from one fitting to the next, dense at the bolt and
// spreading wider and fainter as it runs down, never a ruled line.
float at_trail(float along, float drop, float origin, float seed, float cap) {
	if (drop < -0.02) return 0.0;
	float k = h1(vec2(origin * 11.3, seed));
	if (k > 0.40) return 0.0;
	float hw0 = 0.0028 + 0.0172 * pow(h1(vec2(origin * 5.7, seed + 11.0)), 1.4);
	float d = max(drop, 0.0);
	float len = mix(0.03, min(cap, 0.35), pow(h1(vec2(origin * 7.1, seed + 23.0)), 0.70));
	float down = clamp(d / max(len, 0.01), 0.0, 1.0);
	float spread = 1.0 + 0.30 * smoothstep(0.0, 1.0, down);
	float wob = (n2(vec2(d * 11.0, origin * 3.0 + seed)) - 0.5) * 0.012 * smoothstep(0.01, 0.10, d);
	float hw = hw0 * spread;
	float edge = 1.0 - smoothstep(hw * 0.20, hw, abs(along - origin - wob));
	float body = smoothstep(0.0, 0.008, d) * (1.0 - smoothstep(0.15, 1.0, down));
	float fade = mix(1.0, 0.22, smoothstep(0.0, 1.0, down));
	float bead = exp(-pow(d / 0.010, 2.0)) * 0.55 * smoothstep(0.0, 0.02, d);
	float grain = 0.50 + 0.50 * n2(vec2(along * 70.0 + seed, d * 26.0));
	float strength = mix(0.60, 1.0, h1(vec2(origin * 3.3, seed + 31.0)));
	return edge * (body * fade + bead) * grain * strength;
}

void vertex() {
	p = VERTEX;
	ln = NORMAL;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_y = wp.y;
	water_y = swell * swell_shape(wp.xz + sea_offset, swell_time);
}

void fragment() {
	if (CAMERA_POSITION_WORLD.y < mirror_level && world_y < mirror_level) discard;
	// Keep the anchor line out of the water's mirror as well, so no pale ghost
	// carries on under the surface from its reflection.
	if (rope > 0.5 && CAMERA_POSITION_WORLD.y < mirror_level) discard;
	// Nothing of the boat is drawn below the water she is actually floating on.
	// The surface is transparent and reads the opaque scene into its refraction:
	// the lower hull under the lamp came up through it as warm pale patches. It
	// is the world's sea surface under this point, not a line in her own frame,
	// so she rises and falls on the swell without the cut drifting above or below.
	if (hull > 0.5 && world_y < water_y - 0.012) discard;
	// The anchor line stays whole into the sea: the water covers it and its
	// own refraction is cut off near the hull, so it enters the surface as a
	// continuous line at any wave height instead of ending in a cut above it.
	if (rope > 0.5 && world_y < water_y - 1.35) discard;
	float depth = world_y - water_y;
	vec3 nn = normalize(ln);
	// Along the wall and up it; on flat tops, plan.
	float facing_x = step(abs(nn.z), abs(nn.x));
	float upright = 1.0 - smoothstep(0.35, 0.75, abs(nn.y));
	vec2 wall = vec2(mix(p.x, p.z, facing_x), p.y);
	vec2 at = mix(p.xz, wall, step(0.5, upright));
	float side_seed = facing_x * 17.0 + step(0.0, nn.x) * 5.0 + step(0.0, nn.z) * 9.0;

	vec3 base = paint;
	float rough = gloss;
	float metallic = metal;
	float contact = 0.0;
	float foot_matte = 0.0;
	float hand_matte = 0.0;
	float mottle = fbm(at * 1.3 + side_seed);
	float fine = fbm(at * 9.0 + side_seed);
	// The gelcoat cures in broad cloudy blotches with a fine dust of specks:
	// roughness swings .18-.55 over soft half-metre patches and the tone shifts
	// up to ±6 %, never in a repeating panel grid.
	float gel_big = fbm(at * vec2(.42, .55) + side_seed * .37 + 13.0);
	float gel_mid = fbm(at * 1.65 + side_seed * .61 + 4.0);
	float gel_speck = n2(at * 74.0 + side_seed) * .62 + n2(at * 131.0 + side_seed * 1.7) * .38;
	float gel = smoothstep(.37, .65, gel_big * .78 + gel_mid * .22);
	// Gelcoat gloss contrast raised 1.5x about its midpoint: broad cloudy
	// patches of wiped gloss and dull chalk, with a dust of fine specks.
	float gel_r = .365 + ((.18 + .37 * gel + (gel_speck - .5) * .07) - .365) * 1.5;
	gel_r = clamp(gel_r, .10, .68);
	rough = clamp(mix(rough, gel_r, .90 * (1.0 - metal)), .08, .95);
	base *= 1.0 + (.06 * mix(1.0, 0.35, inside)) * (clamp(gel_big * .82 + gel_mid * .18, 0.0, 1.0) * 2.0 - 1.0);
	base *= .988 + .024 * gel_speck;
	float film = smoothstep(.40, .74, film_at(wall, upright, gel));
	float film_edge = mix(.38, 1.0, film);

	if (hull > 0.5) {
		float below = COLOR.r * 2.5;
		float edge = (n2(vec2(wall.x * 9.0, 3.0)) - 0.5) * 0.008;
		base = mix(base, band_paint, smoothstep(0.170, 0.174, below + edge) * (1.0 - smoothstep(0.330, 0.334, below + edge)));
		base = mix(base, band_paint, smoothstep(0.365, 0.368, below + edge) * (1.0 - smoothstep(0.385, 0.388, below + edge)));
		base = mix(base, band_paint, 1.0 - smoothstep(load_line + 0.150, load_line + 0.155, p.y + edge));
		base = mix(base, bottom_paint, 1.0 - smoothstep(load_line, load_line + 0.006, p.y + edge));
	}

	// Sun-chalked: paler and duller, most on what faces up.
	float chalk = smoothstep(0.35, 0.75, mottle) * (0.35 + 0.65 * clamp(nn.y, 0.0, 1.0));
	base = mix(base, mix(vec3(dot(base, vec3(0.3, 0.6, 0.1))), vec3(0.72), 0.35), chalk * 0.16 * (1.0 - metal));
	rough = mix(rough, 0.66, chalk * 0.34 * (1.0 - metal));
	base *= 0.96 + 0.075 * fine;

	// Laid up by hand and rolled with paint: it is never quite flat.
	vec3 along_wall = mix(vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), facing_x);
	vec3 up_wall = upright > 0.5 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
	float px = max(length(fwidth(at)), 0.0003);
	vec2 e = vec2(0.02, 0.0);
	// Only a breath of waviness in the laid-up skin: enough to keep a sun
	// reflection from looking like a flat plastic sheet, never enough to throw
	// fern-shaped light and dark lobes that read as a shadow of nothing.
	vec2 lean = vec2(fbm((at + e.xy) * 2.4) - fbm((at - e.xy) * 2.4), fbm((at + e.yx) * 2.4) - fbm((at - e.yx) * 2.4)) * 0.095;
	vec2 q2 = at * 260.0;
	lean += vec2(n2(q2 + vec2(0.5, 0.0)) - n2(q2 - vec2(0.5, 0.0)), n2(q2 + vec2(0.0, 0.5)) - n2(q2 - vec2(0.0, 0.5))) * 0.07 * (1.0 - inside) * (1.0 - smoothstep(0.0012, 0.005, px));
	// Roller ripple in the skin of the upright paint only: the flat bulwark
	// tops and their rounded edges stay straight and smooth, never rippling.
	vec2 rq = at * 15.0 + side_seed;
	lean += vec2(n2(rq + vec2(0.5, 0.0)) - n2(rq - vec2(0.5, 0.0)), n2(rq + vec2(0.0, 0.5)) - n2(rq - vec2(0.0, 0.5))) * 0.10 * (1.0 - smoothstep(0.006, 0.020, px)) * (1.0 - 0.6 * metal);
	// The inner bulwark sheet stays flat and evenly lit: no normal ripple or
	// mottled shading on it, only the real seam, foot and fitting shadows.
	lean *= smoothstep(0.74, 0.96, upright) * mix(1.0, 0.0, inside);
	if (rope < 0.5) NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(nn - (along_wall * lean.x + up_wall * lean.y) * (1.0 - 0.7 * metal)), 0.0)).xyz);
	// A few soft knocks where gear has leaned against the gelcoat.
	float rub = smoothstep(0.76, 0.88, fbm(at * vec2(2.1, 1.4) + side_seed + 9.0)) * smoothstep(0.52, 0.76, fbm(at * 0.9 + side_seed + 11.0));
	base = mix(base, base * vec3(0.74, 0.72, 0.67), rub * 0.26 * dirt * (1.0 - metal) * (1.0 - 0.85 * hull));

	float from_edge = COLOR.r * 2.5;
	float below = from_edge - 0.52 * hull - 0.03;
	if (drips > 1.5) below = floor_y + (p.y < floor_y + edges.x ? edges.x : edges.y) - p.y;
	if (drips > 0.5 && hull < 0.5) {
		// Dirt runs down the upright walls, never across: the hull keeps its
		// paint clean and gets only its own narrow runs from fittings below.
		float strong = drip(wall.x, below, 0.13, 0.30 * runs, side_seed) + 0.8 * drip(wall.x, below, 0.31, 0.50 * runs, side_seed + 31.0) + 0.7 * drip(wall.x + 0.07, below, 0.19, 0.26 * runs, side_seed + 57.0);
		strong = clamp(strong, 0.0, 1.0) * upright;
		base = mix(base, base * vec3(0.60, 0.56, 0.48), strong * 0.60);
		rough = mix(rough, 0.74, strong * 0.42);
		// A little chalk where the runs dry, never a painted white line.
		float salt_run = clamp((drip(wall.x + 0.11, below, 0.23, 0.40 * runs, side_seed + 113.0) + 0.7 * drip(wall.x + 0.03, below, 0.41, 0.28 * runs, side_seed + 127.0)) * upright, 0.0, 1.0);
		base = mix(base, base * 1.05 + vec3(0.010, 0.010, 0.008), salt_run * 0.22);
		rough = mix(rough, 0.82, salt_run * 0.20);
		// Long soft washes that run down the wall and gather as they fall.
		float flow_big = fbm(vec2(wall.x * 3.2 + side_seed, wall.y * 0.24));
		float flow_thin = fbm(vec2(wall.x * 7.5 + side_seed + 41.0, wall.y * 0.34 - 0.5));
		float flow = smoothstep(0.40, 0.78, flow_big * 0.62 + flow_thin * 0.38 + 0.14 * (flow_big - 0.5)) * upright;
		base = mix(base, base * vec3(0.81, 0.78, 0.72), flow * mix(.40, 1.0, film) * runs * 0.28);
		rough = mix(rough, 0.72, flow * runs * 0.20);
		// Dirt gathers as it runs down the wall, following the wet paths, its
		// lower edge broken by the film's gravel and grain rather than ruled.
		if (drips > 1.5) {
			float drop = (floor_y + edges.y - p.y) / max(edges.y, 0.3);
			float down = smoothstep(0.12, 0.95, clamp(drop, 0.0, 1.0)) * upright;
			float path = 0.45 + 0.55 * fbm(vec2(wall.x * 4.2 + side_seed, wall.y * 0.26));
			base = mix(base, base * vec3(0.73, 0.70, 0.62), down * path * film_edge * dirt * 0.36);
			rough = mix(rough, 0.78, down * path * dirt * 0.18);
			base = mix(base, base * vec3(0.82, 0.79, 0.72), film * upright * dirt * 0.28);
			// Hands at the grab rail and door, knees and boots at the wall's
			// foot: the gelcoat there stays matte, so it never flashes plastic.
			float touch_h = exp(-pow((p.y - (floor_y + 0.98)) / 0.24, 2.0)) * upright;
			float touch_f = (1.0 - smoothstep(0.02, 0.30, p.y - floor_y)) * upright;
			float push = clamp(max(touch_h * (0.45 + 0.55 * smoothstep(.34, .72, fbm(wall * vec2(3.4, 2.0) + 16.0))), touch_f * (0.55 + 0.45 * n2(vec2(wall.x * 5.0, side_seed)))), 0.0, 1.0);
			hand_matte = max(hand_matte, push);
			base = mix(base, base * vec3(0.80, 0.77, 0.70), push * dirt * 0.18);
		}
		// Darker creep at the very foot of the wall, caught in its corner.
		float foot_shadow = exp(-max(p.y - floor_y, 0.0) * 12.0) * upright;
		base *= 1.0 - 0.32 * foot_shadow * (0.5 + 0.5 * fbm(wall * vec2(6.0, 2.0)));
		contact = max(contact, foot_shadow * 0.55);
	}
	if (inside > 0.5) {
		// Every panel is its own sheet: dirt gathers under the capping and in
		// the corner where the bulwark meets the deck, and rust runs down from
		// the freeing-port drain slots over the paint.
		float up_ = p.y - floor_y;
		float gate = exp(-pow(abs(fract((p.z - drain_at) / drain_every + 0.5) - 0.5) * drain_every / 0.24, 2.0)) * facing_x;
		// Contact shadow where the shell of the bulwark turns into the deck:
		// 6.6-9.8 cm up the wall and round its cove, broken along its length,
		// at most 45 % darker and matte so the paint and the deck's own colour
		// still read through it and the cove never flashes a pale tube of light.
		float cw = 0.066 + 0.032 * n2(vec2(wall.x * 3.4, side_seed));
		float contact_mask = 1.0 - smoothstep(0.0, cw, up_);
		float contact_dark = 0.45 * (0.80 + 0.20 * n2(vec2(wall.x * 7.0 + 2.0, side_seed)));
		base *= 1.0 - contact_dark * contact_mask;
		// The damp matte zone around the foot covers the lower 7 cm and fades
		// out over the next 19 cm, turning its sky reflection almost off so no
		// glossy lip or narrow mirror line along its edge reads as a pale cord.
		foot_matte = 1.0 - smoothstep(0.07, 0.26, up_);
		rough = mix(rough, 0.97, foot_matte * 0.95);
		contact = max(contact, contact_mask * upright * 0.08);
		// A little damp dirt creeps just above the contact band, never stacking
		// on it into more than the 45 % darkness of the contact itself.
		float tide = cw + 0.022 + 0.035 * n2(vec2(wall.x * 1.9, side_seed)) + 0.020 * gate;
		float foot = smoothstep(cw * 0.90, cw * 1.08, up_) * (1.0 - smoothstep(cw * 1.05, tide, up_)) * (0.45 + 0.40 * fbm(wall * vec2(7.0, 9.0)));
		base = mix(base, base * vec3(0.82, 0.79, 0.71), clamp(foot, 0.0, 1.0) * mix(.55, 1.0, film) * upright * 0.55);
		// Grime tucked into the eave corner under the capping.
		float eave_in = exp(-max(from_edge, 0.0) * 15.0) * upright;
		base *= 1.0 - 0.34 * eave_in * (0.45 + 0.55 * n2(vec2(wall.x * 11.0, side_seed + 3.0)));
		contact = max(contact, eave_in * 0.30);
		// Sparse rust rivulets from the real fittings under the capping: the
		// bolts at the head of each frame where it meets the capping, the
		// rod-holder sockets and the cleats. Each is its own width, strength
		// and 4-60 cm length.
		float cap_drop = from_edge - 0.12;
		// On the curved bow the wall's normal turns toward the stem; use the
		// side frames for every station forward of the transom so the rust
		// stands under the real frame bolts all round the bow too.
		float cap_along = p.z < 6.9 ? p.z : wall.x;
		float cap_trail = 0.0;
		if (p.z < 6.9) {
			float port_side = step(0.0, nn.x);
			float tseed = port_side > 0.5 ? 17.0 : 26.0;
			cap_trail += at_trail(cap_along, cap_drop, mix(-7.14, -7.28, port_side), tseed + 101.0, .56);
			cap_trail += at_trail(cap_along, cap_drop, mix(-6.10, -6.24, port_side), tseed + 102.0, .48);
			cap_trail += at_trail(cap_along, cap_drop, mix(-5.02, -5.17, port_side), tseed + 103.0, .54);
			cap_trail += at_trail(cap_along, cap_drop, mix(-3.91, -4.05, port_side), tseed + 104.0, .58);
			cap_trail += at_trail(cap_along, cap_drop, mix(-2.75, -2.91, port_side), tseed + 105.0, .50);
			cap_trail += at_trail(cap_along, cap_drop, mix(-1.58, -1.74, port_side), tseed + 106.0, .56);
			cap_trail += at_trail(cap_along, cap_drop, mix(-0.40, -0.56, port_side), tseed + 107.0, .46);
			cap_trail += at_trail(cap_along, cap_drop, mix(0.78, 0.62, port_side), tseed + 108.0, .52);
			cap_trail += at_trail(cap_along, cap_drop, mix(1.96, 1.80, port_side), tseed + 109.0, .56);
			cap_trail += at_trail(cap_along, cap_drop, mix(3.14, 2.98, port_side), tseed + 110.0, .48);
			cap_trail += at_trail(cap_along, cap_drop, mix(4.32, 4.16, port_side), tseed + 111.0, .54);
			cap_trail += at_trail(cap_along, cap_drop, mix(5.50, 5.34, port_side), tseed + 112.0, .50);
			cap_trail += at_trail(cap_along, cap_drop, mix(6.68, 6.52, port_side), tseed + 113.0, .56);
			cap_trail += at_trail(cap_along, cap_drop, 6.10, tseed + 114.0, .50);
			cap_trail += at_trail(cap_along, cap_drop, 4.35, tseed + 115.0, .46);
			cap_trail += at_trail(cap_along, cap_drop, -0.60, tseed + 116.0, .52);
			cap_trail += at_trail(cap_along, cap_drop, 6.75, tseed + 117.0, .54);
			cap_trail += at_trail(cap_along, cap_drop, -3.90, tseed + 118.0, .48);
		} else {
			// Stern transom frames and the four stern rod-holder sockets.
			cap_trail += at_trail(cap_along, cap_drop, -1.85, side_seed + 121.0, .54);
			cap_trail += at_trail(cap_along, cap_drop, -0.67, side_seed + 122.0, .48);
			cap_trail += at_trail(cap_along, cap_drop, 0.51, side_seed + 123.0, .56);
			cap_trail += at_trail(cap_along, cap_drop, 1.69, side_seed + 124.0, .50);
			cap_trail += at_trail(cap_along, cap_drop, -1.78, side_seed + 125.0, .46);
			cap_trail += at_trail(cap_along, cap_drop, -1.12, side_seed + 126.0, .52);
			cap_trail += at_trail(cap_along, cap_drop, 1.18, side_seed + 127.0, .48);
			cap_trail += at_trail(cap_along, cap_drop, 1.80, side_seed + 128.0, .54);
		}
		cap_trail = clamp(cap_trail, 0.0, 1.0) * upright;
		base = mix(base, base * vec3(0.46, 0.30, 0.16), cap_trail * 0.90);
		rough = mix(rough, 0.68, cap_trail * 0.42);
		float dc = (p.z - drain_at) / drain_every;
		float dk = floor(dc);
		float dz = min((dc - dk) * drain_every, drain_every - (dc - dk) * drain_every);
		float dww = 0.0015 + 0.0042 * h1(vec2(dk, side_seed + 17.0));
		float ddrop = 0.15 - up_;
		float drain_trail = (1.0 - smoothstep(dww * 0.62, dww, dz)) * smoothstep(0.0, 0.012, ddrop) * (1.0 - smoothstep(0.09, 0.21, ddrop)) * upright * facing_x;
		drain_trail *= 0.45 + 0.55 * n2(vec2(p.z * 150.0, up_ * 14.0));
		base = mix(base, base * vec3(0.46, 0.30, 0.16), clamp(drain_trail, 0.0, 1.0) * 0.90);
		rough = mix(rough, 0.68, clamp(drain_trail, 0.0, 1.0) * 0.42);
		// Downward grime paths stay a faint background tone under the trails,
		// broken up by the film's own grain.
		float flow_in = smoothstep(0.42, 0.78, fbm(vec2(wall.x * 7.0 + side_seed + 57.0, wall.y * 0.22)) * 0.65 + fbm(vec2(wall.x * 2.8 + side_seed + 3.0, wall.y * 0.18 - 0.4)) * 0.35) * upright;
		base = mix(base, base * vec3(0.84, 0.81, 0.74), flow_in * mix(.55, 1.0, film) * dirt * 0.05);
		base = mix(base, base * vec3(0.88, 0.85, 0.78), film * upright * dirt * 0.02);
		// Where hands and lines lean on the inside of the bulwark: matte and
		// darker in a broad band, never glossy gelcoat.
		float hb = p.y - floor_y;
		float hand_in = exp(-pow((hb - 0.74) / 0.20, 2.0)) * upright * smoothstep(0.22, 0.70, fbm(wall * vec2(4.5, 2.6) + side_seed + 17.0));
		base = mix(base, base * vec3(0.74, 0.71, 0.64), hand_in * 0.26 * dirt);
		hand_matte = max(hand_matte, hand_in * .70);
		rough = mix(rough, 0.88, hand_in * 0.55);
		foot_matte = max(foot_matte, hand_in * 0.45);
		rough = mix(rough, 0.86, foot * 0.5);
	}
	// Under each scupper a broad brown fan, and slime at the waterline.
	if (hull > 0.5) {
		float off = abs(fract((p.z - drain_at) / drain_every + 0.5) - 0.5) * drain_every;
		float under = 1.05 - p.y;
		float fan = (1.0 - smoothstep(0.0, 0.10 + 0.05 * max(under, 0.0), off + 0.02 * (n2(vec2(p.z * 22.0, p.y * 2.0)) - 0.5))) * smoothstep(0.0, 0.05, under) * (1.0 - smoothstep(0.35, 1.05, under)) * step(-6.6, p.z);
		fan *= 0.45 + 0.75 * n2(vec2(p.z * 34.0, p.y * 1.4)) * step(0.5, facing_x);
		base = mix(base, base * vec3(0.56, 0.45, 0.31), clamp(fan, 0.0, 1.0) * 0.70);
		// Sparse rust rivulets from the real scupper drains: each starts at its
		// slot and runs its own 4-60 cm down the paint.
		float sc_drop = (DECK_Y + 0.035) - p.y;
		float hull_trail = 0.0;
		hull_trail += at_trail(p.z, sc_drop, 6.40, side_seed + 131.0, .58);
		hull_trail += at_trail(p.z, sc_drop, 4.90, side_seed + 132.0, .46);
		hull_trail += at_trail(p.z, sc_drop, 3.40, side_seed + 133.0, .54);
		hull_trail += at_trail(p.z, sc_drop, 1.90, side_seed + 134.0, .50);
		hull_trail += at_trail(p.z, sc_drop, 0.40, side_seed + 135.0, .56);
		hull_trail += at_trail(p.z, sc_drop, -1.10, side_seed + 136.0, .48);
		hull_trail += at_trail(p.z, sc_drop, -2.60, side_seed + 137.0, .52);
		hull_trail = clamp(hull_trail, 0.0, 1.0) * upright * step(0.5, facing_x);
		base = mix(base, base * vec3(0.48, 0.33, 0.18), hull_trail * 0.78);
		rough = mix(rough, 0.68, hull_trail * 0.34);
		float over = depth;
		float slime = (1.0 - smoothstep(-0.05, 0.30 + 0.30 * n2(vec2(wall.x * 2.3, 1.0)), over)) * (0.45 + 0.55 * fbm(vec2(wall.x * 6.0, depth * 9.0)));
		base = mix(base, base * vec3(0.55, 0.60, 0.42) + vec3(0.004, 0.008, 0.0), slime * 0.62);
		// Weed in a dark, broken beard along the very waterline.
		float beard = 1.0 - smoothstep(-0.16, 0.02 + 0.10 * n2(vec2(wall.x * 7.0, 2.0)), over);
		base = mix(base, vec3(0.020, 0.026, 0.013) * (0.6 + 0.8 * fbm(vec2(wall.x * 23.0, depth * 7.0))), beard * 0.72);
		rough = mix(rough, 0.62, slime);
		// A clearly readable wet strip where the real water surface meets the
		// hull: 5-12 cm above the sea under this point, the paint darkened to
		// .45x and mirror-glossy, its top edge broken by fine wavelets.
		float slosh = 0.5 + 0.5 * sin(p.z * 1.10 + TIME * 1.05 + 2.4 * n2(vec2(wall.x * 0.8 + TIME * 0.10, 2.0)));
		float wet_up = 0.052 + 0.062 * slosh * (0.55 + 0.45 * n2(vec2(wall.x * 1.6, 4.0)));
		wet_up = clamp(wet_up + 0.010 * (n2(vec2(wall.x * 9.0, 3.0)) - 0.5), 0.050, 0.120);
		float wedges = n2(vec2(wall.x * 24.0, 5.0)) * 0.60 + n2(vec2(wall.x * 53.0 + TIME * 0.08, 2.0)) * 0.40;
		float hedge = (wedges - 0.5) * 0.028;
		float hull_wet = smoothstep(-0.015, 0.012, depth) * (1.0 - smoothstep(wet_up - 0.004, wet_up + 0.016, depth + hedge)) * upright;
		base = mix(base, base * 0.45, hull_wet * 0.96);
		rough = mix(rough, 0.045, hull_wet * 0.96);
	}
	// Rust weeps softly from the fittings along the edge, never a cord on the
	// inside of the bulwark.
	if (rust > 0.0 && drips > 0.5) {
		// Soft rust only from fittings, never a free-floating stain along the
		// cabin's clean eave: the white wheelhouse gets its rust at the real
		// sheet steps and screwed frames above.
		float weep_v = (weep(wall.x, below, 0.57, 0.44 * rust, side_seed + 71.0) + 0.6 * weep(wall.x + 0.006, below, 0.57, 0.44 * rust, side_seed + 71.0)) * upright * (1.0 - 0.92 * inside) * step(drips, 1.5);
		weep_v = clamp(weep_v, 0.0, 1.0);
		base = mix(base, base * vec3(0.76, 0.48, 0.25), weep_v * 0.42);
		rough = mix(rough, 0.78, weep_v * 0.55);
	}
	if (metal > 0.0) {
		// Stainless and aluminium: a faint brushed grain along the part, not a
		// field of dots; a little tea-stain and hand polish.
		vec2 brush = vec2(upright > 0.5 ? p.y * 3.2 : dot(p.xz, vec2(2.0, 1.7)), dot(p, vec3(62.0, 10.0, 62.0)));
		float grain = n2(brush) * 0.72 + n2(brush * vec2(2.4, 0.40) + 7.0) * 0.28;
		grain = (grain - 0.5) * 2.0 * (1.0 - smoothstep(0.0010, 0.0038, px));
		float dull = fbm(vec2(p.x + p.z, p.y) * 5.0);
		base *= 0.975 + 0.045 * grain + 0.035 * dull;
		rough = mix(rough, 0.46, smoothstep(0.4, 0.75, dull) * 0.5) + 0.035 * grain;
		float tea = smoothstep(0.66, 0.82, fbm(vec2(p.x - p.z, p.y * 1.3) * 19.0 + 5.0)) * rust;
		base = mix(base, base * vec3(0.72, 0.52, 0.34), tea * 0.55);
	}
	// Hosed dirt where wall meets deck, hands and knees above it.
	float up = p.y - floor_y;
	// Years of work in the gelcoat's own skin: broad concrete-scan tone at a
	// human scale, broken into panels, keeps the upright paint from reading as
	// flat plastic in direct sun.
	float wall_stain = dot(texture(stains, vec2(wall.x * 0.21 + side_seed * 0.13, wall.y * 0.17)).rgb, vec3(0.3333));
	base *= mix(1.0, 0.86 + 0.30 * wall_stain, 0.55 * (1.0 - 0.85 * metal) * (1.0 - 0.8 * hull) * (1.0 - 0.95 * inside));
	float splash = exp(-max(up, 0.0) * 14.0) * smoothstep(-0.05, 0.02, up) * upright * (1.0 - hull) * (1.0 - 0.85 * inside);
	float grime = clamp(splash * (0.35 + 1.0 * fbm(wall * vec2(7.0, 4.0) + side_seed)), 0.0, 1.0);
	float touched = smoothstep(0.58, 0.76, fbm(wall * vec2(2.1, 1.7) + side_seed + 40.0)) * upright * (1.0 - hull) * (1.0 - 0.75 * inside);
	base = mix(base, base * vec3(0.42, 0.38, 0.30), grime * dirt * 0.72);
	base = mix(base, base * vec3(0.72, 0.68, 0.59), touched * dirt * 0.66);
	// Hands, knees and lines rub a dirty band on the upright walls.
	float hand_h = exp(-pow((p.y - (floor_y + 0.98)) / 0.30, 2.0)) * upright * (1.0 - inside) * (1.0 - hull);
	float hand_wear = smoothstep(0.34, 0.72, fbm(wall * vec2(3.0, 2.2) + side_seed + 23.0)) * hand_h;
	base = mix(base, base * vec3(0.77, 0.74, 0.67), hand_wear * 0.30 * dirt);
	base = mix(base, base * 1.07, hand_wear * 0.14 * (0.5 + 0.5 * fbm(wall * 8.0)));
	hand_matte = max(hand_matte, hand_wear * 0.55);
	rough = mix(rough, 0.84, hand_wear * 0.44);
	// Years of it, worked into the whole, along the fall of the wall.
	base = mix(base, base * vec3(0.88, 0.86, 0.80), dirt * 0.16 * smoothstep(0.40, 0.72, fbm(vec2(wall.x * 4.2 + side_seed + 61.0, wall.y * 0.24))) * (1.0 - metal) * (1.0 - 0.6 * hull));
	rough = mix(rough, 0.78, max(grime, touched * 0.4) * dirt);

	if (wear > 0.0) {
		// Soot, salt and sun read only as broad, quiet tone of their own: no
		// copied wall stains laid across the gelcoat, no painted scratches.
		float broad = fbm(at * vec2(0.42, 0.82) + side_seed + 70.0);
		base *= 0.965 + 0.07 * broad * wear;
		// Polished where it is rubbed and wiped, dead flat where it is not:
		// slow, smooth changes of sheen instead of grainy roughness.
		rough = clamp(rough + (broad - 0.48) * 0.16 * wear, 0.10, 0.95);
		// Salt only as a soft, broad chalk veil: no white speckle or drops.
		float salt = 0.55 * smoothstep(0.50, 0.84, fbm(at * vec2(0.85, 1.55) + 90.0)) * (1.0 - 0.8 * metal);
		base = mix(base, base * 1.06 + vec3(0.012, 0.012, 0.010), clamp(salt, 0.0, 1.0) * 0.42 * wear);
		rough = mix(rough, 0.78, clamp(salt, 0.0, 1.0) * 0.20);
		// Scuffs and dulled patches from boxes and lines: soft, never strokes.
		float scuff = smoothstep(0.62, 0.86, fbm(at * vec2(2.8, 1.3) + side_seed + 136.0)) * smoothstep(0.42, 0.74, fbm(at * 1.15 + side_seed + 141.0));
		base = mix(base, base * vec3(0.88, 0.87, 0.82), scuff * wear * 0.30 * (1.0 - metal));
		rough = mix(rough, 0.66, scuff * wear * 0.18);
		if (drips > 1.5) {
			// The paint is sealed at shallow sheet steps and screwed window
			// frames: damp and rust start at those real joints and corners and
			// break up along the film's own grain.
			float cu_w = facing_x > 0.5 ? (4.51 - p.z) : (wall.x + 1.36);
			float seam_drop = (floor_y + edges.y - 0.03) - p.y;
			float win_drop = (floor_y + 1.90) - p.y;
			float light_drop = (floor_y + 1.80) - p.y;
			float door_drop = (floor_y + 1.95) - p.y;
			float seam_d = 1.0;
			if (facing_x > 0.5) {
				seam_d = min(min(abs(cu_w - 0.156), abs(cu_w - 1.376)), abs(cu_w - 2.596));
			} else {
				seam_d = min(min(abs(cu_w - 0.066), abs(cu_w - 1.066)), abs(cu_w - 1.456));
			}
			float seam_grime = (1.0 - smoothstep(0.0, 0.065 + 0.045 * film, seam_d)) * upright * (0.35 + 0.65 * film);
			base = mix(base, base * vec3(0.58, 0.55, 0.48), seam_grime * dirt * 0.72);
			float head_run = 0.0;
			if (facing_x > 0.5) {
				// Just outside each window frame's top and lower corners, where
				// the wall is and the screwed frame sheds its water.
				head_run += at_trail(cu_w, seam_drop, 0.156, side_seed + 91.0, .52);
				head_run += at_trail(cu_w, seam_drop, 1.376, side_seed + 92.0, .48);
				head_run += at_trail(cu_w, seam_drop, 2.596, side_seed + 93.0, .56);
				head_run += at_trail(cu_w, win_drop, 0.26, side_seed + 94.0, .50);
				head_run += at_trail(cu_w, win_drop, 1.36, side_seed + 95.0, .56);
				head_run += at_trail(cu_w, win_drop, 1.54, side_seed + 96.0, .48);
				head_run += at_trail(cu_w, win_drop, 2.56, side_seed + 97.0, .54);
				head_run += at_trail(cu_w, win_drop, 2.74, side_seed + 98.0, .50);
				head_run += at_trail(cu_w, win_drop, 3.40, side_seed + 99.0, .56);
			} else {
				head_run += at_trail(cu_w, seam_drop, 0.066, side_seed + 91.0, .52);
				head_run += at_trail(cu_w, seam_drop, 1.066, side_seed + 92.0, .48);
				head_run += at_trail(cu_w, seam_drop, 1.456, side_seed + 93.0, .56);
				head_run += at_trail(cu_w, light_drop, 0.14, side_seed + 94.0, .46);
				head_run += at_trail(cu_w, light_drop, 0.82, side_seed + 96.0, .50);
				head_run += at_trail(cu_w, door_drop, 1.49, side_seed + 97.0, .48);
				head_run += at_trail(cu_w, door_drop, 2.29, side_seed + 99.0, .54);
			}
			head_run = clamp(head_run * upright * mix(.75, 1.0, film), 0.0, 1.0);
			base = mix(base, base * vec3(0.32, 0.18, 0.075), head_run * 0.95);
			rough = mix(rough, 0.76, head_run * 0.48);
			// Black along the eave, green where the wall never dries.
			float eave = exp(-max(floor_y + edges.y - p.y, 0.0) * 9.0) * step(p.y, floor_y + edges.y) * upright;
			base *= mix(vec3(1.0), vec3(0.42, 0.40, 0.34), eave * (0.4 + 0.7 * fbm(vec2(wall.x * 5.0, 3.0))));
			contact = max(contact, eave * 0.30);
			// The wall's foot on the deck: a narrow damp seam 8 cm high, at most
			// 44 % darker and quiet, then rust from the window corners.
			float wall_foot = (1.0 - smoothstep(0.0, 0.080, p.y - floor_y)) * (0.5 + 0.5 * n2(vec2(wall.x * 5.0, side_seed)));
			base *= 1.0 - 0.44 * wall_foot;
			contact = max(contact, wall_foot * 0.25);
			if (facing_x > 0.5) {
				float cu = 4.51 - p.z;
				float sill_drop = (DECK_Y + 1.24) - p.y;
				float sill_run = 0.0;
				sill_run += at_trail(cu, sill_drop, 0.26, side_seed + 61.0, .46);
				sill_run += at_trail(cu, sill_drop, 1.36, side_seed + 62.0, .44);
				sill_run += at_trail(cu, sill_drop, 1.54, side_seed + 63.0, .48);
				sill_run += at_trail(cu, sill_drop, 2.56, side_seed + 64.0, .42);
				sill_run += at_trail(cu, sill_drop, 2.74, side_seed + 65.0, .50);
				sill_run += at_trail(cu, sill_drop, 3.40, side_seed + 66.0, .44);
				sill_run = clamp(sill_run * smoothstep(-0.01, 0.015, sill_drop) * upright, 0.0, 1.0);
				base = mix(base, base * vec3(0.32, 0.18, 0.075), sill_run * 0.95);
				rough = mix(rough, 0.76, sill_run * 0.48);
				float sill_shadow = (1.0 - smoothstep(0.0, 0.012, abs(p.y - (DECK_Y + 1.24)))) * step(0.26, cu) * step(cu, 3.40) * upright;
				base *= 1.0 - 0.42 * sill_shadow;
				contact = max(contact, sill_shadow * 0.35);
				// Damp dirt that has crept out from under the sills, broken up
				// along the film rather than fading as a clean strip.
				float under_sill = (1.0 - smoothstep(0.0, 0.11 + 0.13 * film, sill_drop)) * step(0.0, sill_drop) * step(0.26, cu) * step(cu, 3.40) * upright * film_edge;
				base = mix(base, base * vec3(0.66, 0.63, 0.56), under_sill * dirt * 0.85);
			}
		}
	}

	if (rope > 0.0) {
		// Three strands laid up, each of its own yarns, the hollows dark.
		float lay = fract(UV.x * 3.0 + UV.y * 1.35);
		float ridge = 1.0 - pow(abs(lay * 2.0 - 1.0), 2.4);
		float yarn = 0.86 + 0.28 * n2(vec2(UV.x * 40.0 - UV.y * 26.0, UV.y * 3.0));
		base = paint * mix(0.24, 1.06, ridge) * yarn * (0.80 + 0.35 * fbm(vec2(UV.y * 0.8, 4.0)));
		// Wet rope right at the actual waterline goes dark, so the line sinks into
		// the sea with no pale cut end where it meets the surface.
		float rope_wet = 1.0 - smoothstep(0.08, 0.42, depth);
		base *= mix(1.0, 0.34, rope_wet);
		rough = mix(0.92, 0.42, rope_wet);
	}

	// Gelcoat keeps a changing sheen: the broad cure blotches above carry most
	// of the gloss swing; this only adds a slow drift over them.
	if (metal < 0.5 && rope < 0.5) {
		float sheen = fbm(at * vec2(0.24, 0.56) + side_seed + 120.0);
		base *= 0.988 + 0.024 * sheen;
		rough = clamp(rough + (sheen - 0.5) * 0.07, 0.07, 0.95);
	}
	// What lies under the real water surface is dark, wet and colourless, so the
	// water does not read it as a bright teal blotch (ropes included). The hull
	// keeps its own damp band above the waterline undimmed.
	float under = hull > 0.5 ? (1.0 - smoothstep(-0.025, -0.002, depth)) : (1.0 - smoothstep(-0.20, 0.10, depth));
	// Rope under water stays a dark wet line instead of being blacked out, so
	// the anchor line reads on down below the surface.
	base = mix(base, vec3(0.010, 0.014, 0.015), under * mix(0.86, 0.55, rope));
	float wet = rain_wet;
	base *= mix(1.0, 0.74, wet * (1.0 - metal));
	rough = mix(rough, 0.16, wet * 0.8);
	// At night the boat's paint and metal sink with the hour instead of
	// shining on their own; the lamps are what light her then. Railing and
	// fittings keep less of their reflection so the lamps read as sources,
	// not as blown white bars.
	// At night the boat's paint sinks with the hour; stainless rail keeps a
	// floor of ambient-lit steel so its outline reads without any emission.
	float nightness = 1.0 - smoothstep(0.10, 0.45, dot(day_light, vec3(0.3333)));
	base *= mix(clamp(day_light * 0.95, vec3(0.025), vec3(1.0)), vec3(1.0), night_keep);
	// At night the boat's gelcoat takes the lamps as a broad soft wash: its
	// gloss is flattened and its mirror lobe pulled down so no bright band
	// floats on a rail or capping.
	float night_gate = nightness * (1.0 - night_keep);
	rough = mix(rough, max(rough, 0.68), night_gate * (1.0 - 0.55 * metal));
	if (metal > 0.5) {
		// The 0.36 steel floor is for night only: by day the metal keeps its
		// own daylight paint instead of being dimmed to a third.
		base *= mix(1.0, 0.36, nightness * (1.0 - night_keep));
		base = mix(base, paint * 0.44, nightness * (1.0 - night_keep));
	}
	ALBEDO = base;
	float metal_night = clamp((metal - 0.35) / 0.65, 0.0, 1.0);
	METALLIC = metallic * mix(1.0, mix(1.0, 0.74, metal_night), nightness * (1.0 - night_keep));
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	foot_matte = max(foot_matte, hand_matte * 0.55);
	// Under the water there is no sky for it to shine with. At night only the
	// lighthouse and station paint keep their full sheen; the boat's gelcoat
	// turns down its mirror lobe so the lamps read as light, not a white panel.
	SPECULAR = (rope > 0.0 ? 0.2 : 0.5) * smoothstep(-0.12, 0.02, depth) * (1.0 - 0.90 * foot_matte) * mix(1.0, 0.16, inside) * mix(1.0, mix(0.10, 0.40, metal_night), nightness * (1.0 - night_keep));
	// Dirt also shuts out the sky down in the corner and beside every seam.
	AO = clamp(1.0 - 0.45 * splash - contact, 0.18, 1.0);
	AO_LIGHT_AFFECT = 0.2;
	// The anchor line: soaked where it meets the sea and lost in the dark a
	// forearm further down, or the water lights it up like a tube.
	if (rope > 0.5) {
		float sunk = smoothstep(0.22, -0.45, world_y);
		ALBEDO *= mix(1.0, 0.02, sunk);
		SPECULAR *= 1.0 - sunk;
		EMISSION *= 1.0 - sunk;
	}
}
