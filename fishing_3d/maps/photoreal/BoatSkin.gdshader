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

varying vec3 p;
varying vec3 ln;
varying float world_y;

float h1(vec2 q) { vec3 a = fract(q.xyx * 0.1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
float n2(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + 1.0), f.x), f.y);
}
float fbm(vec2 q) { return n2(q) * 0.53 + n2(q * 2.13 + 7.1) * 0.27 + n2(q * 4.37 + 3.3) * 0.13 + n2(q * 9.1) * 0.07; }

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

void vertex() {
	p = VERTEX;
	ln = NORMAL;
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (CAMERA_POSITION_WORLD.y < mirror_level && world_y < mirror_level) discard;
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
	float mottle = fbm(at * 1.3 + side_seed);
	float fine = fbm(at * 9.0 + side_seed);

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
	base = mix(base, mix(vec3(dot(base, vec3(0.3, 0.6, 0.1))), vec3(0.72), 0.35), chalk * 0.20 * (1.0 - metal));
	rough = mix(rough, 0.72, chalk * 0.5 * (1.0 - metal));
	base *= 0.95 + 0.09 * fine;

	// Laid up by hand and rolled with paint: it is never quite flat.
	vec3 along_wall = mix(vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), facing_x);
	vec3 up_wall = upright > 0.5 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
	float px = max(length(fwidth(at)), 0.0003);
	vec2 e = vec2(0.02, 0.0);
	vec2 lean = vec2(fbm((at + e.xy) * 3.1) - fbm((at - e.xy) * 3.1), fbm((at + e.yx) * 3.1) - fbm((at - e.yx) * 3.1)) * 0.36;
	vec2 q2 = at * 260.0;
	lean += vec2(n2(q2 + vec2(0.5, 0.0)) - n2(q2 - vec2(0.5, 0.0)), n2(q2 + vec2(0.0, 0.5)) - n2(q2 - vec2(0.0, 0.5))) * 0.07 * (1.0 - smoothstep(0.0012, 0.005, px)) * (1.0 + inside);
	if (rope < 0.5) NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(nn - (along_wall * lean.x + up_wall * lean.y) * (1.0 - 0.7 * metal)), 0.0)).xyz);
	// Rubs and knocks: short, level more often than not, few.
	float rub = smoothstep(0.74, 0.85, n2(vec2(at.x * 5.0 + at.y * 1.7, at.y * 61.0 + side_seed))) * smoothstep(0.58, 0.72, n2(at * 2.3 + side_seed + 11.0));
	base = mix(base, base * vec3(0.60, 0.58, 0.53), rub * 0.44 * dirt * (1.0 - metal));

	float from_edge = COLOR.r * 2.5;
	float below = from_edge - 0.52 * hull - 0.03;
	if (drips > 1.5) below = floor_y + (p.y < floor_y + edges.x ? edges.x : edges.y) - p.y;
	if (drips > 0.5) {
		float strong = drip(wall.x, below, 0.13, 0.32 * runs, side_seed) + 0.8 * drip(wall.x, below, 0.31, 0.52 * runs, side_seed + 31.0) + 0.7 * drip(wall.x + 0.07, below, 0.19, 0.28 * runs, side_seed + 57.0);
		strong = clamp(strong, 0.0, 1.0) * upright;
		base = mix(base, base * vec3(0.54, 0.50, 0.42), strong * 0.72);
		rough = mix(rough, 0.74, strong * 0.50);
		// A little chalk where the runs dry, never a painted white line.
		float salt_run = clamp((drip(wall.x + 0.11, below, 0.23, 0.40 * runs, side_seed + 113.0) + 0.7 * drip(wall.x + 0.03, below, 0.41, 0.28 * runs, side_seed + 127.0)) * upright, 0.0, 1.0);
		base = mix(base, base * 1.05 + vec3(0.010, 0.010, 0.008), salt_run * 0.28);
		rough = mix(rough, 0.82, salt_run * 0.26);
		// Broad, faint washes under them.
		float wash = smoothstep(0.40, 0.78, fbm(vec2(wall.x * 2.3 + side_seed, wall.y * 0.38))) * upright;
		base = mix(base, base * vec3(0.81, 0.78, 0.70), wash * runs * 0.64);
		// Dirt gathers as it runs down the wall, following the wet paths.
		if (drips > 1.5) {
			float drop = (floor_y + edges.y - p.y) / max(edges.y, 0.3);
			float down = smoothstep(0.18, 0.95, clamp(drop, 0.0, 1.0)) * upright;
			float path = 0.50 + 0.50 * fbm(vec2(wall.x * 3.0 + side_seed, wall.y * 0.32));
			base = mix(base, base * vec3(0.64, 0.60, 0.51), down * path * dirt * 0.72);
			rough = mix(rough, 0.78, down * path * dirt * 0.35);
		}
		// Darker creep at the very foot of the wall, caught in its corner.
		float foot_shadow = exp(-max(p.y - floor_y, 0.0) * 12.0) * upright;
		base *= 1.0 - 0.34 * foot_shadow * (0.5 + 0.5 * fbm(wall * vec2(6.0, 2.0)));
		contact = max(contact, foot_shadow * 0.55);
	}
	if (inside > 0.5) {
		// A joint where two mouldings meet: a sealed step with its own contact
		// shadow and a thin light lip, not a painted crack.
		float seam = abs(fract((wall.x + 0.6) / 2.44) - 0.5) * 2.44;
		float joint_d = 1.22 - seam;
		float joint = (1.0 - smoothstep(0.0035, 0.012, joint_d)) * upright;
		base *= 1.0 - 0.50 * joint;
		float joint_contact = (1.0 - smoothstep(0.0, 0.11, joint_d)) * upright;
		base *= 1.0 - 0.24 * joint_contact * (0.5 + 0.5 * fbm(vec2(wall.x * 2.0, wall.y * 0.6) + side_seed));
		float lip = (1.0 - smoothstep(0.0, 0.016, abs(joint_d - 0.022))) * upright * step(0.0, fract((wall.x + 0.6) / 2.44) - 0.5);
		base = mix(base, base * 1.06 + vec3(0.008), lip * 0.45);
		contact = max(contact, joint_contact * 0.55);
		base *= 0.94 + 0.08 * h1(vec2(floor((wall.x + 1.82) / 2.44), side_seed));
		// Dried tide of deck water along the foot, thick by the scuppers; its
		// edge breaks softly into the paint instead of painting speckles.
		float up_ = p.y - floor_y;
		float gate = exp(-pow(abs(fract((p.z - drain_at) / drain_every + 0.5) - 0.5) * drain_every / 0.24, 2.0)) * facing_x;
		float tide = 0.05 + 0.13 * n2(vec2(wall.x * 1.9, side_seed)) + 0.04 * n2(vec2(wall.x * 6.0, 4.0)) + 0.07 * gate;
		float foot = (1.0 - smoothstep(tide * 0.20, tide * 1.35, up_)) * (0.55 + 0.55 * fbm(wall * vec2(7.0, 9.0)));
		float line = (1.0 - smoothstep(0.0, 0.032, abs(up_ - tide * 0.92))) * 0.10 * n2(wall * vec2(6.0, 2.0));
		base = mix(base, base * vec3(0.45, 0.40, 0.30), clamp(foot * (0.72 + 0.48 * gate) + line, 0.0, 1.0) * upright);
		// Broad grime and a darker dirty tide, with the dark deck seam.
		float grime_big = smoothstep(0.30, 0.72, fbm(wall * vec2(1.0, 0.65) + side_seed + 71.0)) * upright;
		base = mix(base, base * vec3(0.70, 0.66, 0.57), grime_big * 0.42 * dirt);
		float deck_seam = (1.0 - smoothstep(0.0, 0.060, up_)) * upright;
		base *= 1.0 - 0.42 * deck_seam * (0.5 + 0.5 * n2(wall * vec2(5.0, 2.0)));
		contact = max(contact, deck_seam * 0.60 + foot * 0.35);
		// Where hands and lines lean on the inside of the bulwark.
		float hb = p.y - floor_y;
		float hand_in = exp(-pow((hb - 0.74) / 0.20, 2.0)) * upright * smoothstep(0.22, 0.70, fbm(wall * vec2(4.5, 2.6) + side_seed + 17.0));
		base = mix(base, base * vec3(0.68, 0.64, 0.56), hand_in * 0.46 * dirt);
		rough = mix(rough, 0.64, hand_in * 0.40);
		rough = mix(rough, 0.86, foot);
	}
	// Under each scupper a broad brown fan, and slime at the waterline.
	if (hull > 0.5) {
		float off = abs(fract((p.z - drain_at) / drain_every + 0.5) - 0.5) * drain_every;
		float under = 1.05 - p.y;
		float fan = (1.0 - smoothstep(0.0, 0.10 + 0.05 * max(under, 0.0), off + 0.02 * (n2(vec2(p.z * 22.0, p.y * 2.0)) - 0.5))) * smoothstep(0.0, 0.05, under) * (1.0 - smoothstep(0.35, 1.05, under)) * step(-6.6, p.z);
		fan *= 0.45 + 0.75 * n2(vec2(p.z * 34.0, p.y * 1.4)) * step(0.5, facing_x);
		base = mix(base, base * vec3(0.56, 0.45, 0.31), clamp(fan, 0.0, 1.0) * 0.70);
		float over = p.y - load_line;
		float slime = (1.0 - smoothstep(-0.05, 0.30 + 0.30 * n2(vec2(wall.x * 2.3, 1.0)), over)) * (0.45 + 0.55 * fbm(vec2(wall.x * 6.0, p.y * 9.0)));
		base = mix(base, base * vec3(0.55, 0.60, 0.42) + vec3(0.004, 0.008, 0.0), slime * 0.62);
		// Weed in a dark, broken beard along the very waterline.
		float beard = 1.0 - smoothstep(-0.16, 0.02 + 0.10 * n2(vec2(wall.x * 7.0, 2.0)), over);
		base = mix(base, vec3(0.020, 0.026, 0.013) * (0.6 + 0.8 * fbm(vec2(wall.x * 23.0, p.y * 7.0))), beard * 0.72);
		rough = mix(rough, 0.62, slime);
		// A narrow wet strip only where the still waterline meets the hull
		// (p.y = 0 in the boat's frame), dark and glossy, with a broken upper
		// edge. No line climbs up across the boot stripe or the topsides.
		float slosh = 0.5 + 0.5 * sin(p.z * 1.35 + TIME * 1.05 + 2.4 * n2(vec2(wall.x * 0.8 + TIME * 0.10, 2.0)));
		float wet_up = 0.025 + 0.085 * slosh * (0.55 + 0.45 * n2(vec2(wall.x * 1.6, 4.0)));
		float hull_wet = smoothstep(-0.04, 0.0, p.y) * (1.0 - smoothstep(wet_up, wet_up + 0.075, p.y)) * upright;
		base = mix(base, base * vec3(0.64, 0.70, 0.70), hull_wet * 0.80);
		rough = mix(rough, 0.08, hull_wet * 0.90);
	}
	// Rust weeps softly from the fittings along the edge, never a cord on the
	// inside of the bulwark.
	if (rust > 0.0 && drips > 0.5) {
		float weep_v = (weep(wall.x, below, 0.57, 0.44 * rust, side_seed + 71.0) + 0.6 * weep(wall.x + 0.006, below, 0.57, 0.44 * rust, side_seed + 71.0)) * upright * (1.0 - 0.92 * inside);
		weep_v = clamp(weep_v, 0.0, 1.0);
		base = mix(base, base * vec3(0.78, 0.53, 0.31), weep_v * 0.62);
		rough = mix(rough, 0.82, weep_v * 0.7);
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
	float splash = exp(-max(up, 0.0) * 11.0) * smoothstep(-0.05, 0.02, up) * upright * (1.0 - hull);
	float grime = clamp(splash * (0.35 + 1.0 * fbm(wall * vec2(7.0, 4.0) + side_seed)), 0.0, 1.0);
	float touched = smoothstep(0.58, 0.76, fbm(wall * vec2(2.1, 1.7) + side_seed + 40.0)) * upright;
	base = mix(base, base * vec3(0.36, 0.32, 0.25), grime * dirt);
	base = mix(base, base * vec3(0.72, 0.68, 0.59), touched * dirt * 0.66);
	// Hands, knees and lines rub a dirty band on the upright walls.
	float hand_h = exp(-pow((p.y - (floor_y + 0.98)) / 0.30, 2.0)) * upright * (1.0 - inside);
	float hand_wear = smoothstep(0.34, 0.72, fbm(wall * vec2(3.0, 2.2) + side_seed + 23.0)) * hand_h;
	base = mix(base, base * vec3(0.66, 0.62, 0.54), hand_wear * 0.50 * dirt);
	base = mix(base, base * 1.09, hand_wear * 0.18 * (0.5 + 0.5 * fbm(wall * 8.0)));
	rough = mix(rough, 0.58, hand_wear * 0.45);
	// Years of it, worked into the whole.
	base = mix(base, base * vec3(0.82, 0.80, 0.74), dirt * 0.5 * smoothstep(0.35, 0.7, fbm(at * vec2(3.3, 1.1) + side_seed + 61.0)) * (1.0 - metal));
	rough = mix(rough, 0.8, max(grime, touched * 0.5) * dirt);

	if (wear > 0.0) {
		// Years of rain, soot and rust, read soft and broad: the stains are
		// wanted as tone, not as drawn-on veins or pores.
		vec3 mark = texture(stains, at * 0.30 + side_seed * 0.173, 4.0).rgb;
		float lum = dot(mark, vec3(0.3333)) / 0.085;
		float dark = clamp((1.08 - lum) * 1.15, 0.0, 1.0);
		float red = clamp((mark.r / max(mark.b, 0.001) - 1.85) * 1.1, 0.0, 1.0);
		float held = 0.45 + 0.70 * smoothstep(0.30, 0.70, mottle);
		base *= mix(vec3(1.0), vec3(0.58, 0.54, 0.46), clamp(dark * held * wear, 0.0, 1.0) * 0.48);
		base = mix(base, base * vec3(0.92, 0.68, 0.44), red * rust * wear * 0.18 * upright);
		// Polished where it is rubbed and wiped, dead flat where it is not:
		// slow, smooth changes of sheen instead of grainy roughness.
		rough = clamp(rough + (fbm(at * vec2(0.85, 1.25) + 70.0) - 0.48) * 0.52 + dark * 0.16, 0.12, 0.95);
		// Salt only as a soft, broad chalk veil: no white speckle or drops.
		float salt = 0.55 * smoothstep(0.48, 0.82, fbm(at * vec2(0.85, 1.55) + 90.0)) * (1.0 - 0.8 * metal);
		base = mix(base, base * 1.07 + vec3(0.014, 0.014, 0.012), clamp(salt, 0.0, 1.0) * 0.5 * wear);
		rough = mix(rough, 0.80, clamp(salt, 0.0, 1.0) * 0.28);
		// Scuffs and dulled patches from boxes and lines: soft, never strokes.
		float scuff = smoothstep(0.58, 0.84, fbm(at * vec2(3.2, 1.25) + side_seed + 136.0)) * smoothstep(0.38, 0.72, fbm(at * 1.15 + side_seed + 141.0));
		base = mix(base, base * vec3(0.86, 0.85, 0.80), scuff * wear * 0.40 * (1.0 - metal));
		rough = mix(rough, 0.68, scuff * wear * 0.26);
		// Only a few chipped spots, soft at the edges, scarce inside.
		float chip = smoothstep(0.90, 0.935, n2(at * 23.0 + side_seed) * 0.6 + n2(at * 61.0) * 0.4) * smoothstep(0.58, 0.72, fbm(at * 1.9 + 33.0)) * (1.0 - 0.65 * metal) * (1.0 - 0.85 * inside);
		base = mix(base, vec3(0.26, 0.22, 0.17), chip * 0.62);
		if (drips > 1.5) {
			// The sides are of sheets, their joints sealed and gone dark: a
			// shallow step with contact shadow and a small light lip.
			float joint_d = 0.61 - abs(fract(wall.x / 1.22 + 0.926) - 0.5) * 1.22;
			float seal = (1.0 - smoothstep(0.0035, 0.013, joint_d)) * upright;
			base = mix(base, vec3(0.050, 0.048, 0.042), seal * 0.72);
			float contact_j = (1.0 - smoothstep(0.0, 0.095, joint_d)) * upright;
			base *= 1.0 - 0.32 * contact_j * (0.45 + 0.55 * fbm(vec2(wall.y * 2.4, 7.0)));
			float lip = (1.0 - smoothstep(0.0, 0.014, abs(joint_d - 0.020))) * upright * step(0.0, fract(wall.x / 1.22 + 0.926) - 0.5);
			base = mix(base, base * 1.07 + vec3(0.008), lip * 0.45);
			contact = max(contact, contact_j * 0.45);
			// Black along the eave, green where the wall never dries.
			float eave = exp(-max(floor_y + edges.y - p.y, 0.0) * 9.0) * step(p.y, floor_y + edges.y) * upright;
			base *= mix(vec3(1.0), vec3(0.42, 0.40, 0.34), eave * (0.4 + 0.7 * fbm(vec2(wall.x * 5.0, 3.0))));
			contact = max(contact, eave * 0.55);
		}
	}

	if (rope > 0.0) {
		// Three strands laid up, each of its own yarns, the hollows dark.
		float lay = fract(UV.x * 3.0 + UV.y * 1.35);
		float ridge = 1.0 - pow(abs(lay * 2.0 - 1.0), 2.4);
		float yarn = 0.86 + 0.28 * n2(vec2(UV.x * 40.0 - UV.y * 26.0, UV.y * 3.0));
		base = paint * mix(0.24, 1.06, ridge) * yarn * (0.80 + 0.35 * fbm(vec2(UV.y * 0.8, 4.0)));
		rough = 0.92;
	}

	// Gelcoat keeps a changing sheen: where it is wiped or worn it is glossier,
	// where it has gone chalky the reflection flattens out.
	if (metal < 0.5 && rope < 0.5) {
		float sheen = fbm(at * vec2(0.28, 0.68) + side_seed + 120.0);
		base *= 0.955 + 0.085 * sheen;
		rough = clamp(rough + (sheen - 0.5) * 0.34, 0.08, 0.95);
	}
	// What lies under the waterline is dark, wet and colourless, so the water
	// does not read it as a bright teal blotch.
	float under = (1.0 - smoothstep(-0.28, 0.14, world_y)) * (1.0 - rope);
	base = mix(base, vec3(0.012, 0.017, 0.018), under * 0.82);
	float wet = max(rain_wet, hull * (1.0 - smoothstep(0.02, 0.10 + 0.22 * n2(vec2(wall.x * 1.7, TIME * 0.4)), p.y - load_line)));
	base *= mix(1.0, 0.74, wet * (1.0 - metal));
	rough = mix(rough, 0.16, wet * 0.8);
	// At night the boat's paint and metal sink with the hour instead of
	// shining on their own; the lamps are what light her then.
	base *= mix(clamp(day_light * 0.95, vec3(0.025), vec3(1.0)), vec3(1.0), night_keep);
	ALBEDO = base;
	METALLIC = metallic;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	// Under the water there is no sky for it to shine with.
	SPECULAR = (rope > 0.0 ? 0.2 : 0.5) * smoothstep(-0.12, 0.02, world_y);
	// Dirt also shuts out the sky down in the corner and beside every seam.
	AO = clamp(1.0 - 0.45 * splash - contact, 0.18, 1.0);
	AO_LIGHT_AFFECT = 0.2;
}
