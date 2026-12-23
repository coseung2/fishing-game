shader_type spatial;
// renderer: forward_plus
// A working fishing boat's painted plastic (FRP under gelcoat), its plated
// steel and its ropes, worn as salt, sun and diesel wear them: chalk where the
// sun stands, grey runs under every edge that drips, rust weeping from the
// fittings, dirt where the deck is hosed against a wall, scuffs at hand and
// knee. All of it is worked out in the boat's own metres (CharterBoat.gd).
global uniform float rain_wet;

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
	vec2 lean = vec2(fbm((at + e.xy) * 3.1) - fbm((at - e.xy) * 3.1), fbm((at + e.yx) * 3.1) - fbm((at - e.yx) * 3.1)) * 0.26;
	vec2 q2 = at * 260.0;
	lean += vec2(n2(q2 + vec2(0.5, 0.0)) - n2(q2 - vec2(0.5, 0.0)), n2(q2 + vec2(0.0, 0.5)) - n2(q2 - vec2(0.0, 0.5))) * 0.05 * (1.0 - smoothstep(0.0012, 0.005, px)) * (1.0 + inside);
	if (rope < 0.5) NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(nn - (along_wall * lean.x + up_wall * lean.y) * (1.0 - 0.7 * metal)), 0.0)).xyz);
	// Rubs and knocks: short, level more often than not, few.
	float rub = smoothstep(0.76, 0.86, n2(vec2(at.x * 5.0 + at.y * 1.7, at.y * 61.0 + side_seed))) * smoothstep(0.62, 0.74, n2(at * 2.3 + side_seed + 11.0));
	base = mix(base, base * vec3(0.62, 0.60, 0.56), rub * 0.30 * dirt * (1.0 - metal));

	float from_edge = COLOR.r * 2.5;
	float below = from_edge - 0.52 * hull - 0.03;
	if (drips > 1.5) below = floor_y + (p.y < floor_y + edges.x ? edges.x : edges.y) - p.y;
	if (drips > 0.5) {
		float strong = drip(wall.x, below, 0.13, 0.26 * runs, side_seed) + 0.8 * drip(wall.x, below, 0.31, 0.45 * runs, side_seed + 31.0) + 0.7 * drip(wall.x + 0.07, below, 0.19, 0.22 * runs, side_seed + 57.0);
		strong = clamp(strong, 0.0, 1.0) * upright;
		base = mix(base, base * vec3(0.60, 0.56, 0.47), strong * 0.55);
		rough = mix(rough, 0.72, strong * 0.5);
		// Broad, faint washes under them.
		float wash = smoothstep(0.45, 0.8, fbm(vec2(wall.x * 2.6 + side_seed, wall.y * 0.45))) * upright;
		base = mix(base, base * vec3(0.86, 0.84, 0.78), wash * runs * 0.5);
	}
	if (inside > 0.5) {
		// A joint where two mouldings meet, now and then, filled and painted over.
		float seam = abs(fract((wall.x + 0.6) / 2.44) - 0.5) * 2.44;
		float joint = (1.0 - smoothstep(0.0015, 0.0045, 1.22 - seam)) * upright;
		base *= 1.0 - 0.32 * joint;
		base *= 0.965 + 0.07 * h1(vec2(floor((wall.x + 1.82) / 2.44), side_seed));
		// Dried tide of deck water along the foot, thick by the scuppers.
		float up_ = p.y - floor_y;
		float gate = exp(-pow(abs(fract((p.z - drain_at) / drain_every + 0.5) - 0.5) * drain_every / 0.24, 2.0)) * facing_x;
		float tide = 0.05 + 0.13 * n2(vec2(wall.x * 1.9, side_seed)) + 0.05 * n2(vec2(wall.x * 9.0, 4.0)) + 0.07 * gate;
		float foot = (1.0 - smoothstep(tide * 0.15, tide * 1.15, up_)) * (0.45 + 0.75 * fbm(wall * vec2(11.0, 17.0)));
		float line = (1.0 - smoothstep(0.0, 0.022, abs(up_ - tide * 0.9))) * 0.16 * n2(wall * vec2(8.0, 3.0));
		base = mix(base, base * vec3(0.44, 0.38, 0.28), clamp(foot * (0.70 + 0.5 * gate) + line, 0.0, 1.0) * upright);
		rough = mix(rough, 0.85, foot);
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
	}
	// Rust weeps from the fittings along the edge.
	if (rust > 0.0 && drips > 0.5) {
		float weep = (drip(wall.x, below, 0.57, 0.34 * rust, side_seed + 71.0) + 0.6 * drip(wall.x + 0.006, below, 0.57, 0.34 * rust, side_seed + 71.0)) * upright;
		base = mix(base, base * vec3(0.78, 0.46, 0.22), clamp(weep, 0.0, 1.0) * 0.85);
		rough = mix(rough, 0.8, clamp(weep, 0.0, 1.0));
	}
	if (metal > 0.0) {
		// Stainless: drawn fine, a little tea-stained, dulled by hands and salt.
		float grain = n2(vec2(dot(p, vec3(310.0, 290.0, 330.0)), 2.0)) * (1.0 - smoothstep(0.0003, 0.0011, px));
		float dull = fbm(vec2(p.x + p.z, p.y) * 7.0);
		base *= 0.94 + 0.05 * grain + 0.05 * dull;
		rough = mix(rough, 0.46, smoothstep(0.4, 0.75, dull) * 0.6) + 0.05 * grain;
		float tea = smoothstep(0.66, 0.82, fbm(vec2(p.x - p.z, p.y * 1.3) * 19.0 + 5.0)) * rust;
		base = mix(base, base * vec3(0.72, 0.52, 0.34), tea * 0.6);
	}
	// Hosed dirt where wall meets deck, hands and knees above it.
	float up = p.y - floor_y;
	float splash = exp(-max(up, 0.0) * 11.0) * smoothstep(-0.05, 0.02, up) * upright * (1.0 - hull);
	float grime = clamp(splash * (0.35 + 1.0 * fbm(wall * vec2(7.0, 4.0) + side_seed)), 0.0, 1.0);
	float touched = smoothstep(0.60, 0.78, fbm(wall * vec2(2.1, 1.7) + side_seed + 40.0)) * upright;
	base = mix(base, base * vec3(0.38, 0.34, 0.27), grime * dirt);
	base = mix(base, base * vec3(0.74, 0.70, 0.62), touched * dirt * 0.62);
	// Years of it, worked into the whole.
	base = mix(base, base * vec3(0.82, 0.80, 0.74), dirt * 0.5 * smoothstep(0.35, 0.7, fbm(at * vec2(3.3, 1.1) + side_seed + 61.0)) * (1.0 - metal));
	rough = mix(rough, 0.8, max(grime, touched * 0.5) * dirt);

	if (rope > 0.0) {
		// Three strands laid up, each of its own yarns, the hollows dark.
		float lay = fract(UV.x * 3.0 + UV.y * 1.35);
		float ridge = 1.0 - pow(abs(lay * 2.0 - 1.0), 2.4);
		float yarn = 0.86 + 0.28 * n2(vec2(UV.x * 40.0 - UV.y * 26.0, UV.y * 3.0));
		base = paint * mix(0.24, 1.06, ridge) * yarn * (0.80 + 0.35 * fbm(vec2(UV.y * 0.8, 4.0)));
		rough = 0.92;
	}

	float wet = max(rain_wet, hull * (1.0 - smoothstep(0.02, 0.10 + 0.22 * n2(vec2(wall.x * 1.7, TIME * 0.4)), p.y - load_line)));
	base *= mix(1.0, 0.74, wet * (1.0 - metal));
	rough = mix(rough, 0.16, wet * 0.8);
	ALBEDO = base;
	METALLIC = metallic;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	// Under the water there is no sky for it to shine with.
	SPECULAR = (rope > 0.0 ? 0.2 : 0.5) * smoothstep(-0.12, 0.02, world_y);
	// Dirt also shuts out the sky down in the corner.
	AO = 1.0 - 0.45 * splash;
	AO_LIGHT_AFFECT = 0.2;
}
