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
	float w = 0.003 + 0.011 * h1(vec2(cell, seed + 13.0));
	float at = (0.2 + 0.6 * h1(vec2(cell, seed + 3.0))) * wide + 0.014 * (n2(vec2(d * 5.0, cell + seed)) - 0.5);
	float off = abs(x - cell * wide - at);
	return (1.0 - smoothstep(w * 0.2, w * (1.0 + 1.2 * d / long), off)) * (1.0 - smoothstep(long * 0.2, long, d)) * smoothstep(0.0, 0.012, d) * (0.35 + 0.65 * k);
}

// Scratches: short straight strokes, each cell of the wall holding one or none,
// lying mostly along it. x: the bared line, y: its bright lip.
vec2 scratch(vec2 q, float size, float chance, float seed, float px) {
	vec2 hit = vec2(0.0);
	vec2 cell = floor(q / size);
	for (int i = 0; i < 4; i++) {
		vec2 c = cell + vec2(float(i & 1), float(i >> 1)) - step(fract(q / size), vec2(0.5));
		if (h1(c + seed) > chance) continue;
		vec2 at = (c + 0.25 + 0.5 * vec2(h1(c + seed + 3.1), h1(c + seed + 5.7))) * size;
		float turn = (h1(c + seed + 9.3) - 0.5) * (h1(c + seed + 1.9) < 0.75 ? 0.7 : 3.0);
		vec2 way = vec2(cos(turn), sin(turn));
		vec2 d = q - at;
		float along = dot(d, way);
		float long = size * (0.10 + 0.34 * h1(c + seed + 7.7));
		float off = dot(d, vec2(-way.y, way.x)) + 0.004 * sin(along * 31.0 + c.x);
		float thin = (0.0007 + 0.0016 * h1(c + seed + 2.2)) * (1.0 - pow(abs(along) / long, 2.0));
		if (thin <= 0.0) continue;
		float soft = max(px * 0.7, 0.0004);
		float seen = min(thin / soft, 1.0);
		hit = max(hit, vec2(1.0 - smoothstep(thin, thin + soft, abs(off)), 1.0 - smoothstep(thin, thin + soft, abs(off - thin * 1.8))) * seen);
	}
	return hit;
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
		float strong = drip(wall.x, below, 0.13, 0.26 * runs, side_seed) + 0.8 * drip(wall.x, below, 0.31, 0.45 * runs, side_seed + 31.0) + 0.7 * drip(wall.x + 0.07, below, 0.19, 0.22 * runs, side_seed + 57.0);
		strong = clamp(strong, 0.0, 1.0) * upright;
		base = mix(base, base * vec3(0.58, 0.54, 0.45), strong * 0.86);
		rough = mix(rough, 0.74, strong * 0.55);
		// Salt runs beside the dirty water, pale and dry where the edge dries.
		float salt_run = clamp((drip(wall.x + 0.11, below, 0.23, 0.44 * runs, side_seed + 113.0) + 0.7 * drip(wall.x + 0.03, below, 0.41, 0.30 * runs, side_seed + 127.0)) * upright, 0.0, 1.0);
		base = mix(base, vec3(0.70, 0.71, 0.69), salt_run * 0.30);
		rough = mix(rough, 0.92, salt_run * 0.65);
		// Broad, faint washes under them.
		float wash = smoothstep(0.42, 0.78, fbm(vec2(wall.x * 2.6 + side_seed, wall.y * 0.45))) * upright;
		base = mix(base, base * vec3(0.84, 0.82, 0.75), wash * runs * 0.62);
		// Darker creep at the very foot of the wall.
		float foot_shadow = exp(-max(p.y - floor_y, 0.0) * 14.0) * upright;
		base *= 1.0 - 0.30 * foot_shadow * (0.5 + 0.5 * fbm(wall * vec2(6.0, 2.0)));
	}
	if (inside > 0.5) {
		// A joint where two mouldings meet, now and then, filled and painted over.
		float seam = abs(fract((wall.x + 0.6) / 2.44) - 0.5) * 2.44;
		float joint = (1.0 - smoothstep(0.0035, 0.011, 1.22 - seam)) * upright;
		base *= 1.0 - 0.48 * joint;
		base *= 1.0 - 0.30 * (1.0 - smoothstep(0.0, 0.085, 1.22 - seam)) * upright * (0.45 + 0.55 * fbm(vec2(wall.x * 2.3, wall.y * 0.8) + side_seed));
		base *= 0.90 + 0.18 * h1(vec2(floor((wall.x + 1.82) / 2.44), side_seed));
		// Dried tide of deck water along the foot, thick by the scuppers.
		float up_ = p.y - floor_y;
		float gate = exp(-pow(abs(fract((p.z - drain_at) / drain_every + 0.5) - 0.5) * drain_every / 0.24, 2.0)) * facing_x;
		float tide = 0.05 + 0.13 * n2(vec2(wall.x * 1.9, side_seed)) + 0.05 * n2(vec2(wall.x * 9.0, 4.0)) + 0.07 * gate;
		float foot = (1.0 - smoothstep(tide * 0.15, tide * 1.15, up_)) * (0.45 + 0.75 * fbm(wall * vec2(11.0, 17.0)));
		float line = (1.0 - smoothstep(0.0, 0.022, abs(up_ - tide * 0.9))) * 0.16 * n2(wall * vec2(8.0, 3.0));
		base = mix(base, base * vec3(0.42, 0.36, 0.26), clamp(foot * (0.85 + 0.55 * gate) + line, 0.0, 1.0) * upright);
		// A pale salt tide just over the dirty one, and the dark deck seam.
		float salt_tide = (1.0 - smoothstep(0.0, 0.045, abs(up_ - tide * 1.15 - 0.025))) * (0.45 + 0.55 * n2(wall * vec2(5.0, 6.0)));
		base = mix(base, vec3(0.68, 0.69, 0.67), clamp(salt_tide, 0.0, 1.0) * 0.44 * upright);
		rough = mix(rough, 0.9, salt_tide * 0.6);
		float deck_seam = (1.0 - smoothstep(0.0, 0.05, up_)) * upright;
		base *= 1.0 - 0.34 * deck_seam * (0.5 + 0.5 * n2(wall * vec2(7.0, 3.0)));
		// Where hands and lines lean on the inside of the bulwark.
		float hb = p.y - floor_y;
		float hand_in = exp(-pow((hb - 0.74) / 0.18, 2.0)) * upright * smoothstep(0.22, 0.70, fbm(wall * vec2(5.5, 3.2) + side_seed + 17.0));
		base = mix(base, base * vec3(0.66, 0.62, 0.54), hand_in * 0.58 * dirt);
		rough = mix(rough, 0.64, hand_in * 0.45);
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
		// The wet strip the swell keeps lapping at her side: uneven height,
		// dark and glossy, with dried salt just above it.
		float slosh = 0.5 + 0.5 * sin(p.z * 1.45 + TIME * 1.15 + 2.6 * n2(vec2(wall.x * 0.8 + TIME * 0.12, 2.0)));
		float wet_up = 0.10 + 0.30 * slosh * (0.55 + 0.45 * n2(vec2(wall.x * 1.6, 4.0)));
		float hull_wet = (1.0 - smoothstep(wet_up, wet_up + 0.18, world_y)) * upright;
		base = mix(base, base * vec3(0.50, 0.58, 0.58), hull_wet * 0.92);
		rough = mix(rough, 0.06, hull_wet * 0.95);
		float salt_rim = (1.0 - smoothstep(0.0, 0.065, abs(world_y - (wet_up + 0.19)))) * upright * (0.45 + 0.55 * n2(vec2(wall.x * 6.0, 5.0)));
		base = mix(base, vec3(0.74, 0.75, 0.73), clamp(salt_rim, 0.0, 1.0) * 0.55);
		rough = mix(rough, 0.92, salt_rim * 0.7);
	}
	// Rust weeps from the fittings along the edge.
	if (rust > 0.0 && drips > 0.5) {
		float weep = (drip(wall.x, below, 0.57, 0.34 * rust, side_seed + 71.0) + 0.6 * drip(wall.x + 0.006, below, 0.57, 0.34 * rust, side_seed + 71.0)) * upright;
		base = mix(base, base * vec3(0.78, 0.46, 0.22), clamp(weep, 0.0, 1.0) * 0.85);
		rough = mix(rough, 0.8, clamp(weep, 0.0, 1.0));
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
		// Years of rain, soot and rust, as they have marked a real wall.
		// Read soft: the stains are wanted, not the pores of the concrete.
		vec3 mark = texture(stains, at * 0.36 + side_seed * 0.173, 3.0).rgb;
		vec3 close = texture(stains, at * 1.9 + side_seed * 0.31).rgb;
		float lum = dot(mark, vec3(0.3333)) / 0.085;
		float dark = clamp((1.10 - lum) * 1.5, 0.0, 1.0);
		float red = clamp((mark.r / max(mark.b, 0.001) - 1.75) * 1.4, 0.0, 1.0);
		float speck = clamp((0.95 - dot(close, vec3(0.3333)) / 0.085) * 1.6, 0.0, 1.0);
		float held = 0.45 + 0.75 * smoothstep(0.35, 0.65, mottle);
		base *= mix(vec3(1.0), vec3(0.54, 0.50, 0.42), clamp(dark * held * wear, 0.0, 1.0) * 0.62);
		base *= mix(vec3(1.0), vec3(0.70, 0.67, 0.60), speck * wear * 0.05);
		base = mix(base, base * vec3(0.92, 0.66, 0.42), red * rust * wear * 0.30 * upright);
		// Polished where it is rubbed and wiped, dead flat where it is not.
		rough = clamp(rough + (fbm(at * 2.1 + 70.0) - 0.48) * 1.0 + dark * 0.24 + (fbm(at * 5.7 + 14.0) - 0.5) * 0.26, 0.12, 0.95);
		// Salt dried on it in clouds and in drops.
		float salt = 0.45 * smoothstep(0.50, 0.78, fbm(at * vec2(1.3, 2.4) + 90.0)) + smoothstep(0.60, 0.78, n2(at * 150.0)) * smoothstep(0.42, 0.62, fbm(at * 3.7 + 21.0)) * (1.0 - smoothstep(0.001, 0.005, px)) * (1.0 - 0.75 * metal);
		base = mix(base, vec3(0.66, 0.67, 0.66), clamp(salt, 0.0, 1.0) * 0.42 * wear);
		rough = mix(rough, 0.9, clamp(salt, 0.0, 1.0) * 0.75);
		// Scratched by boxes, buckles and hooks, some down to the grey under it.
		vec2 cut = max(scratch(at, 0.21, 0.42 * wear, side_seed, px), scratch(at + 0.37, 0.47, 0.55 * wear, side_seed + 40.0, px));
		base = mix(base, vec3(0.105, 0.10, 0.09), cut.x * 0.72);
		base = mix(base, base * 1.25, cut.y * (1.0 - cut.x) * 0.5);
		rough = mix(rough, 0.8, cut.x);
		// Chips along the edges, rust-lipped.
		float chip = smoothstep(0.76, 0.785, n2(at * 41.0 + side_seed) * 0.6 + n2(at * 117.0) * 0.4) * smoothstep(0.60, 0.70, fbm(at * 1.9 + 33.0)) * (1.0 - 0.65 * metal);
		base = mix(base, vec3(0.22, 0.17, 0.12), chip * 0.75);
		if (drips > 1.5) {
			// The sides are of sheets, their joints sealed and gone black.
			float joint = abs(fract(wall.x / 1.22 + 0.37) - 0.5) * 1.22;
			float seal = (1.0 - smoothstep(0.0035, 0.0105, 0.61 - joint)) * upright;
			base = mix(base, vec3(0.050, 0.048, 0.042), seal * 0.78);
			base *= 1.0 - 0.34 * (1.0 - smoothstep(0.0, 0.075, 0.61 - joint)) * upright * (0.45 + fbm(vec2(wall.y * 3.0, 7.0)));
			// Black along the eave, green where the wall never dries.
			float eave = exp(-max(floor_y + edges.y - p.y, 0.0) * 9.0) * step(p.y, floor_y + edges.y) * upright;
			base *= mix(vec3(1.0), vec3(0.42, 0.40, 0.34), eave * (0.4 + 0.7 * fbm(vec2(wall.x * 5.0, 3.0))));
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
		float sheen = fbm(at * vec2(0.85, 2.2) + side_seed + 120.0);
		base *= 0.965 + 0.075 * sheen;
		rough = clamp(rough + (sheen - 0.5) * 0.24, 0.08, 0.95);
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
	base *= mix(clamp(day_light * 2.4, vec3(0.20), vec3(1.0)), vec3(1.0), night_keep);
	ALBEDO = base;
	METALLIC = metallic;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	// Under the water there is no sky for it to shine with.
	SPECULAR = (rope > 0.0 ? 0.2 : 0.5) * smoothstep(-0.12, 0.02, world_y);
	// Dirt also shuts out the sky down in the corner.
	AO = 1.0 - 0.45 * splash;
	AO_LIGHT_AFFECT = 0.2;
}
