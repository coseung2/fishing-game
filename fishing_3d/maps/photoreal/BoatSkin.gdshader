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
uniform sampler2D scuffs : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D scuff_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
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
		base = mix(base, band_paint, 1.0 - smoothstep(0.330, 0.335, p.y + edge));
		base = mix(base, bottom_paint, 1.0 - smoothstep(0.120, 0.126, p.y + edge));
	}

	// Sun-chalked: paler and duller, most on what faces up.
	float chalk = smoothstep(0.35, 0.75, mottle) * (0.35 + 0.65 * clamp(nn.y, 0.0, 1.0));
	base = mix(base, mix(vec3(dot(base, vec3(0.3, 0.6, 0.1))), vec3(0.72), 0.35), chalk * 0.20 * (1.0 - metal));
	rough = mix(rough, 0.72, chalk * 0.5 * (1.0 - metal));
	base *= 0.95 + 0.09 * fine;

	// Scratches and rubs, from the boat's own maps.
	vec3 marks = texture(scuffs, at * vec2(0.55, 0.55) + side_seed * 0.13).rgb;
	float mark = 1.0 - clamp(dot(marks, vec3(0.3333)) / 0.80, 0.0, 1.0);
	base = mix(base, base * vec3(0.60, 0.57, 0.52), clamp(mark * 1.8, 0.0, 0.6) * (1.0 - metal));
	NORMAL_MAP = texture(scuff_relief, at * 0.55 + side_seed * 0.13).rgb;
	NORMAL_MAP_DEPTH = 0.16;

	// Grey runs: water dries on its way down and leaves what it carried.
	if (runs > 0.0) {
		float sway = 0.03 * n2(wall * vec2(2.0, 5.0));
		float run = n2(vec2((wall.x + sway) * 31.0, wall.y * 1.1 + side_seed)) * 0.45 + n2(vec2((wall.x + sway) * 83.0, wall.y * 1.9 + 5.0)) * 0.35 + n2(vec2(wall.x * 9.0, wall.y * 1.3 + 9.0)) * 0.20;
		run = smoothstep(0.42, 0.90, run) * (0.35 + 0.65 * n2(vec2(wall.x * 1.7, wall.y * 0.5 + side_seed)));
		float strong = run * upright * runs;
		base = mix(base, base * vec3(0.66, 0.63, 0.55), strong * 0.62);
		rough = mix(rough, 0.7, strong * 0.6);
	}
	// Under each scupper a broad brown fan, and slime at the waterline.
	if (hull > 0.5) {
		float off = abs(fract((p.z - drain_at) / drain_every + 0.5) - 0.5) * drain_every;
		float below = 1.05 - p.y;
		float fan = (1.0 - smoothstep(0.0, 0.10 + 0.05 * max(below, 0.0), off + 0.02 * (n2(vec2(p.z * 22.0, p.y * 2.0)) - 0.5))) * smoothstep(0.0, 0.05, below) * (1.0 - smoothstep(0.35, 1.05, below)) * step(-6.6, p.z);
		fan *= 0.45 + 0.75 * n2(vec2(p.z * 34.0, p.y * 1.4)) * step(0.5, facing_x);
		base = mix(base, base * vec3(0.56, 0.45, 0.31), clamp(fan, 0.0, 1.0) * 0.70);
		float slime = (1.0 - smoothstep(0.16, 0.55 + 0.25 * n2(vec2(wall.x * 2.3, 1.0)), p.y)) * (0.45 + 0.55 * fbm(vec2(wall.x * 6.0, p.y * 9.0)));
		base = mix(base, base * vec3(0.55, 0.60, 0.42) + vec3(0.004, 0.008, 0.0), slime * 0.62);
		rough = mix(rough, 0.62, slime);
	}
	// Rust weeping from a bolt here and there.
	if (rust > 0.0 && upright > 0.1) {
		for (int k = 0; k < 2; k++) {
			float wide = k == 0 ? 0.83 : 0.47;
			float cell = floor(wall.x / wide + side_seed * 1.7);
			float own = h1(vec2(cell, 3.0 + side_seed + float(k) * 11.0));
			if (own > 0.34 + 0.4 * rust) continue;
			float x0 = (0.2 + 0.6 * h1(vec2(cell, 8.0 + float(k)))) * wide;
			float y0 = floor_y - 0.55 + 2.1 * h1(vec2(cell, 21.0 + float(k)));
			float long = 0.10 + 0.55 * own * own * 3.0;
			float down = y0 - wall.y;
			float across = abs(fract(wall.x / wide + side_seed * 1.7) * wide - x0 + 0.010 * (n2(vec2(wall.y * 9.0, cell)) - 0.5));
			float weep = (1.0 - smoothstep(0.001, 0.010 + 0.012 * n2(vec2(wall.y * 14.0, cell)), across)) * smoothstep(-0.006, 0.004, down) * (1.0 - smoothstep(long * 0.2, long, down));
			float bolt = 1.0 - smoothstep(0.004, 0.008, length(vec2(across, down)));
			base = mix(base, vec3(0.30, 0.125, 0.035), weep * (0.35 + 0.65 * rust) * upright);
			base = mix(base, vec3(0.12, 0.055, 0.03), bolt * upright);
			rough = mix(rough, 0.85, max(weep, bolt));
		}
	}
	if (metal > 0.0) {
		// Stainless: tea-coloured freckles and dried salt.
		float freckle = smoothstep(0.64, 0.80, fbm(p.xz * 67.0 + p.y * 53.0)) * smoothstep(0.42, 0.7, fbm(p.zy * 4.0 + p.x * 5.0));
		base = mix(base, vec3(0.27, 0.13, 0.06), freckle * rust);
		metallic *= 1.0 - 0.8 * freckle * rust;
		float salt = smoothstep(0.44, 0.80, fbm(p.xy * 57.0 + p.z * 71.0)) * smoothstep(0.35, 0.65, n2(p.zx * 3.1 + p.y));
		base = mix(base, vec3(0.62), salt * 0.16);
		metallic *= 1.0 - 0.18 * salt;
		rough = mix(rough, 0.55, max(salt * 0.55, freckle));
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

	float wet = max(rain_wet, hull * (1.0 - smoothstep(0.10, 0.34 + 0.12 * n2(vec2(wall.x * 3.0, TIME * 0.4)), p.y)));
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
