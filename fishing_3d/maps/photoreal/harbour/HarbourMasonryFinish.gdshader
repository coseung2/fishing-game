shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// r59: weathered harbour masonry. The near/mid/far meshes already carry the
// real stone shapes (chamfered, bowed faces, recessed mortar beds, worn stair
// treads); this finish keeps each stone's own colour, adds mineral variation,
// damp/moss/drain staining, mortar weathering and micro relief via normals.
// Walls and stairs are different materials: mas_wall / mas_stairs.
global uniform vec3 day_light;
global uniform float rain_wet;
uniform float mas_wall : hint_range(0., 1.) = 0.0;
uniform float mas_stairs : hint_range(0., 1.) = 0.0;
uniform vec2 mas_drain = vec2(0.0, 0.48);

varying vec3 wp;
varying vec3 wn;
varying vec3 lp;
varying vec3 ln;

float h3(vec3 p) {
	p = fract(p * vec3(.1031, .1030, .0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float h2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float vn2(vec2 p) {
	vec2 c = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(c), h2(c + vec2(1, 0)), f.x), mix(h2(c + vec2(0, 1)), h2(c + vec2(1, 1)), f.x), f.y);
}
float vn3(vec3 p) {
	vec3 c = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(c), h3(c + vec3(1, 0, 0)), f.x),
			mix(h3(c + vec3(0, 1, 0)), h3(c + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(c + vec3(0, 0, 1)), h3(c + vec3(1, 0, 1)), f.x),
			mix(h3(c + vec3(0, 1, 1)), h3(c + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm2(vec2 p) {
	return vn2(p) * .55 + vn2(p * 2.07 + vec2(4.3, 1.7)) * .28 + vn2(p * 4.31 + vec2(9.1, 3.4)) * .17;
}
float fbm3(vec3 p) {
	return vn3(p) * .55 + vn3(p * 2.03 + vec3(4.3, 1.7, 8.2)) * .28 + vn3(p * 4.19 + vec3(9.1, 3.4, 2.7)) * .17;
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	// The kit's vertex colours are linear stone albedo at sun strength; the
	// village finish scales mineral colours to the harbour's strong sun.
	vec3 base = max(COLOR.rgb, vec3(.006)) * .13;
	float fp = max(length(dFdx(wp)), length(dFdy(wp)));
	float near_k = 1.0 - smoothstep(.006, .050, fp);
	float mid_k = 1.0 - smoothstep(.030, .220, fp);
	float wet = clamp(rain_wet, 0.0, 1.0);
	vec3 col = base;
	float rough = .82;
	float spec = .28;

	if (mas_wall > .5) {
		// Wall module local frame: X along the wall (-2..2), Y up (0..1.35),
		// Z out of the face. The exposed stone faces sit at Z≈.24.. .34; the
		// uncovered mortar bed and the drain sleeve are recessed below .236.
		bool mortar = lp.z < .236 && ln.z > .25;
		float v = lp.y;
		float x = lp.x;
		vec2 wq = vec2(wp.x * .8 + wp.z * .6, wp.y);
		float broad = vn3(wp * 1.15 + vec3(2.7, 5.3, 1.9));
		float mid = vn2(wq * 4.7 + vec2(8.1, 1.2));
		float fine = vn2(wq * 31.0 + vec2(3.1, 7.7));
		// Drain stain is local to the module, so every retaining panel carries
		// the same run beneath its own outlet (as the geometry does).
		float dx = x - mas_drain.x;
		float dy = mas_drain.y - v;
		float wob = sin(x * 23.0 + v * 4.7) * .055 + sin(x * 51.0 - v * 3.1) * .025;
		float w = .052 + .105 * smoothstep(.0, .62, dy) + .025 * (mid - .5);
		float run_mask = smoothstep(-.04, .06, dy) * (1.0 - smoothstep(.45, 1.0, dy) * .55);
		float run = exp(-pow((dx + wob) / max(w, .012), 2.0)) * run_mask;
		float wet_n = vn2(vec2(x * 6.4 + 2.1, v * .22 + 8.5));
		float fall = vn2(vec2(x * 17.0 + 1.3, v * .42 + 2.3));
		float drip = smoothstep(.60, .77, fall) * smoothstep(.0, .10, dy) * (1.0 - smoothstep(.35, .85, v)) * .75;
		// Rain draws dirt down from the coping and picks out the joints.
		float rain_run = smoothstep(.50, .78, wet_n);
		float top_dirt = smoothstep(.55, 1.32, v) * (.30 + .45 * rain_run);
		float foot = 1.0 - smoothstep(.04, .36 + .10 * mid, v);
		float moss_field = smoothstep(.48, .72, vn2(vec2(x * 3.4 + 4.0, v * 2.2 + 1.0)));
		float moss = clamp(foot * .85 + moss_field * (.16 + .34 * (1.0 - v / 1.35)) + run * .30, 0.0, 1.0);
		float damp = clamp(foot * .85 + run * .85 + drip * .35 + top_dirt * .4, 0.0, 1.0);
		if (mortar) {
			// Damp, sandy lime mortar with trowel ridges, dark runs and moss.
			vec3 cement = mix(base * 1.20, vec3(.092, .087, .075), .58);
			cement *= .80 + .38 * mid + .15 * (fine - .5);
			cement = mix(cement, cement * vec3(.38, .42, .30), moss * (.50 + .35 * broad));
			cement = mix(cement, cement * vec3(.20, .21, .18), clamp(damp * .85 + run * .7, 0.0, 1.0));
			cement = mix(cement, cement * vec3(.48, .46, .42), top_dirt * .5);
			col = cement;
			rough = .94 - .12 * damp;
			spec = .18;
		} else {
			// Per-stone colour survives from the authored palette; add warm and
			// cool mineral shifts, pale veins, pitting and weathered edges.
			float lum = dot(base, vec3(.333));
			vec3 stone = mix(vec3(lum), base, 1.35) * (.90 + .26 * broad + .10 * (mid - .5));
			vec3 warm = vec3(1.07, 1.005, .89);
			vec3 cool = vec3(.91, .98, 1.07);
			stone *= mix(cool, warm, smoothstep(.32, .68, mid * .7 + broad * .3));
			float vein = smoothstep(.52, .68, mid * .68 + fine * .32);
			stone += vec3(.011, .010, .008) * vein * (.45 + .55 * broad);
			float pit = smoothstep(.68, .86, fine);
			stone *= 1.0 - .11 * pit * (.35 + .65 * mid_k);
			// Weathered grains and damp mottling near the base.
			stone *= .93 + .14 * (fine - .5) * (.30 + .70 * near_k);
			// Damp foot, streaked joints and rain wash down the upright face.
			float wash = smoothstep(.50, .76, vn2(vec2(x * 5.6 + 3.0, v * .19 + 4.0))) * smoothstep(.05, .55, v);
			float drip2 = wet_n * smoothstep(.12, .5, v);
			stone = mix(stone, stone * vec3(.34, .37, .32), clamp(damp * .70 + top_dirt * .42 + wash * .58 + drip2 * .35, 0.0, 1.0));
			// Moss and lichen settle low, in the shade and around wet joints.
			float green = clamp(moss * (.60 + .40 * mid), 0.0, 1.0);
			stone = mix(stone, mix(vec3(.020, .036, .012), vec3(.060, .086, .028), broad), green * .72);
			// Black-green water trail under the outlet, with darker drip fingers.
			stone = mix(stone, stone * vec3(.14, .16, .13), clamp(run * 1.0 + drip * .65, 0.0, 1.0));
			col = stone;
			rough = clamp(.78 + .16 * (broad - .5) + .09 * (fine - .5) - .22 * damp, .46, .96);
			spec = .26 + .10 * damp;
		}
		// Top of the coping catches soil, moss and rain dirt; exposed tops pale.
		float topface = smoothstep(.35, .80, wn.y);
		col = mix(col, col * vec3(.76, .80, .68), topface * (.35 + .35 * broad));
		col = mix(col, col * .80, topface * .35 * (1.0 - near_k));
	} else {
		// Stair module local frame: X across the flight (-.70..+.70), Y up
		// (0..~2.67), Z along the slope (front step is +Z, top step -Z).
		float f = (2.04 - lp.z) / .34;
		float si = floor(f + .0005);
		float u = clamp(fract(f + .0005), 0.0, 1.0);
		float tread = smoothstep(.30, .72, ln.y);
		float riser = smoothstep(.35, .75, abs(ln.z));
		float side = 1.0 - smoothstep(.25, .65, abs(ln.x));
		vec2 pq = vec2(lp.x + lp.z * .35, lp.z * .8 + lp.x * .2);
		float broad = vn3(wp * 1.3 + vec3(1.7, 6.4, 3.2));
		float mid = vn2(pq * 5.7 + vec2(8.2, 1.1));
		float fine = vn2(pq * 31.0 + vec2(2.8, 5.1));
		float flag_gate = h2(vec2(si, 3.1));
		// Each flag keeps its authored tuff/granite colour, with quarry mottle.
		float sl = dot(base, vec3(.333));
		vec3 stone = mix(vec3(sl), base, 1.30) * (.90 + .24 * broad + .10 * (mid - .5));
		stone *= mix(vec3(1.04, .99, .92), vec3(.94, .985, 1.05), flag_gate);
		stone *= .93 + .14 * (fine - .5) * (.38 + .62 * near_k);
		// Worn nosing: pale, polished by boots; darker chipped lip below it.
		float nose = tread * (1.0 - smoothstep(.02, .19, u));
		stone = mix(stone, stone * 1.15 + vec3(.003, .0025, .0015), nose * .42);
		stone *= 1.0 - .22 * tread * (1.0 - smoothstep(.0, .062, u)) * (1.0 - near_k * .30);
		// Grit, heel dirt and damp collect at the back of each tread.
		float heel = tread * smoothstep(.68, 1.0, u);
		float dirt = heel * (.55 + .45 * mid);
		stone = mix(stone, stone * vec3(.38, .36, .31), dirt * .72);
		// Puddled trough: the geometry's central wear trough holds water.
		float midx = -.11 + .07 * sin(si * 1.39);
		float trough = exp(-pow((lp.x - midx) / .245, 2.0));
		float puddle_n = vn2(vec2(lp.x * 7.2 + si * 2.3, lp.z * 4.1 + 6.3));
		float puddle = tread * trough * smoothstep(.38, .63, puddle_n) * (.45 + .55 * smoothstep(.18, .55, u));
		puddle = max(puddle, wet * tread * trough * .35);
		// Cracks: a few broken transverse lines or one down-slope split, never
		// a closed loop around a patch. Each gate limits it to part of a flag.
		float lay = si * 3.71;
		float c1 = vn2(vec2(lp.x * 2.8 + lay, lp.z * 13.0 + lay * .7));
		float c2 = vn2(vec2(lp.x * 12.5 + lay * 1.3, lp.z * 2.6 + 2.1));
		float g1 = smoothstep(.46, .62, vn2(vec2(lp.x * 2.4 + lay * .7, lp.z * 5.1 + 3.7)));
		float g2 = smoothstep(.60, .78, vn2(vec2(si * 2.3 + 7.1, 1.9)));
		float crack = (1.0 - smoothstep(.0, .040, abs(c1 - .50))) * g1;
		crack = max(crack, (1.0 - smoothstep(.0, .032, abs(c2 - .48))) * g2 * .72);
		crack *= (tread + riser * .65);
		stone = mix(stone, stone * vec3(.16, .16, .14), crack * .92);
		// Rust weeping from the rail feet and the side rill; algae in shade.
		float rail_edge = smoothstep(.44, .60, lp.x) + smoothstep(.54, .67, -lp.x);
		float rust_run = smoothstep(.52, .78, vn2(vec2(lp.z * 5.3 + 1.7, lp.x * 9.4 + 4.2)));
		float rust = rail_edge * rust_run * (riser * .55 + tread * .40 + side * .45);
		rust = clamp(rust * (0.65 + .35 * smoothstep(.0, .5, ln.y + .4)), 0.0, 1.0);
		stone = mix(stone, vec3(.085, .032, .012) * (.7 + .5 * mid), rust * .88);
		float low_step = 1.0 - smoothstep(.38, .95, lp.y);
		float algae = smoothstep(.48, .72, mid * .55 + fine * .45) * (low_step * .55 + side * .45) * (riser * .7 + .35);
		algae += smoothstep(.50, .72, puddle_n) * heel * .35;
		stone = mix(stone, mix(vec3(.030, .050, .018), vec3(.075, .105, .038), broad), clamp(algae, 0.0, 1.0) * .62);
		// Water darkens and pools; the wet film is much smoother than dry tuff.
		stone = mix(stone, stone * vec3(.24, .27, .29), clamp(puddle * .95 + wet * .20, 0.0, 1.0));
		col = stone;
		rough = clamp(.80 + .16 * (broad - .5) + .10 * (fine - .5) - puddle * .60 - rust * .13, .12, .96);
		spec = .24 + .42 * puddle + .08 * rust;
		// Horizontal rill/rail strips stay their metal vertex colours.
		if (abs(ln.x) > .80) {
			rough = .58 + .14 * mid;
			spec = .35;
		}
	}
	col *= mix(1.0, .86, wet * .55);
	col = max(col, vec3(.008));
	ALBEDO = col;
	ROUGHNESS = clamp(rough, .08, .97);
	SPECULAR = spec;
	METALLIC = 0.0;
	// World-space micro normal from a smooth three-axis grain: near pieces get
	// fine stone surface, far chunks a broad gentle variation (no grid pattern).
	vec3 pn = wp;
	vec3 g = vec3(
			cos(dot(pn, vec3(23.0, 7.0, 13.0))),
			cos(dot(pn, vec3(11.0, 29.0, 17.0))),
			cos(dot(pn, vec3(13.0, 17.0, 37.0))));
	vec3 gt = g - wn * dot(wn, g);
	float strength = mix(.022, .085, near_k) + .040 * mid_k;
	vec3 nw = normalize(wn - gt * strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
