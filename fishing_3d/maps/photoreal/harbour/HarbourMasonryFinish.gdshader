shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// r59: harbour retaining walls. One granite/andesite family, neutral grey to
// pale yellow-grey (per-stone tone within ~±12%). The scan maps provide the
// grain and chisel relief: every stone picks one of four scanned rocks with
// its own triplanar offset, rotation and scale (COLOR.a carries the stone id;
// 0 marks mortar). Weathering is limited to damp, an outlet run, moss only
// at the foot / north face / under the outlet, and dirty lime mortar.
global uniform float rain_wet;
uniform sampler2D rock0_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock0_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock0_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock1_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock1_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock1_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock2_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock2_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock2_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 mas_drain = vec2(0.551401, 0.469200);

varying vec3 wp;
varying vec3 wn;
varying vec3 lp;
varying vec3 ln;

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
float hsh(float n) { return fract(sin(n * 127.1 + 311.7) * 43758.5453); }
float lum(vec3 c) { return dot(c, vec3(.2126, .7152, .0722)); }

vec3 tri_rgb(sampler2D s, vec3 p, vec3 w) {
	return texture(s, p.zy).rgb * w.x + texture(s, p.xz).rgb * w.y + texture(s, p.xy).rgb * w.z;
}
vec2 dom_uv(vec3 p, vec3 w) {
	if (w.x >= w.y && w.x >= w.z) return p.zy;
	return (w.y >= w.z) ? p.xz : p.xy;
}
// Whiteout-blended triplanar normal in rotated sample space.
vec3 tri_nrm(sampler2D s, vec3 p, vec3 n, vec3 w, float depth) {
	vec3 tx = texture(s, p.zy).rgb * 2.0 - 1.0;
	vec3 ty = texture(s, p.xz).rgb * 2.0 - 1.0;
	vec3 tz = texture(s, p.xy).rgb * 2.0 - 1.0;
	tx = vec3(tx.xy * depth + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy * depth + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy * depth + n.xy, abs(tz.z) * n.z);
	return normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	// Wall module local frame: X along the wall (-2..2), Y up (0..1.35).
	// Z (recess) and COLOR.a distinguish the lime mortar bed from stones.
	float v = lp.y;
	float x = lp.x;
	// COLOR.a is an interpolated attribute: snap it back to the exact 8-bit
	// stone id code (0 = mortar) before hashing. The raw fraction drifts by
	// ~1e-7 per pixel, which hsh() would amplify into salt-and-pepper.
	float sidn = floor(clamp(COLOR.a, 0.0, 1.0) * 255.0 + .5);
	bool mortar = sidn < 1.0;
	float stone_salt = hsh(sidn * 13.37 + 2.7);
	float fp = max(length(dFdx(wp)), length(dFdy(wp)));
	float near_k = 1.0 - smoothstep(.006, .055, fp);
	float wet = clamp(rain_wet, 0.0, 1.0);
	vec3 col = vec3(.09);
	float rough = .85;
	float spec = .27;
	float ao = 1.0;
	vec3 nw = wn;

	// Shared wall weather (local XY): drain run, foot damp, north face.
	float dx = x - mas_drain.x;
	float dy = mas_drain.y - v;
	float wob = sin(x * 23.0 + v * 4.7) * .055 + sin(x * 51.0 - v * 3.1) * .025;
	float run_w = .050 + .100 * smoothstep(.0, .62, dy) + .020 * (vn2(vec2(x * 8.0, v * 3.0)) - .5);
	float run_mask = smoothstep(-.04, .06, dy) * (1.0 - smoothstep(.45, 1.0, dy) * .55);
	float run = exp(-pow((dx + wob) / max(run_w, .012), 2.0)) * run_mask;
	// Broken, wavering drips that start and stop stone by stone instead of
	// ruling a vertical line down every course below the drain.
	float wx = x + .055 * sin(v * 4.3 + stone_salt * 6.2831853) + .022 * sin(v * 13.0 + x * 19.0);
	float fall = vn2(vec2(wx * 7.5 + 1.3 + stone_salt * 17.0, v * .58 + 2.3));
	float spans = vn2(vec2(wx * 3.1 + 4.7, v * 3.6 + 9.1 + stone_salt * 3.0));
	float drip = smoothstep(.64, .82, fall) * smoothstep(.40, .64, spans)
		* smoothstep(.0, .10, dy) * (1.0 - smoothstep(.32, .82, v)) * mix(.32, .78, stone_salt);
	float foot_edge = .25 + .055 * (vn2(vec2(x * 7.0 + 2.1, 4.7)) - .5);
	float foot = 1.0 - smoothstep(.015, foot_edge, v);
	float wash_n = vn2(vec2(x * 5.6 + 3.0, v * .19 + 4.0));
	float wash = smoothstep(.54, .78, wash_n) * smoothstep(.08, .55, v);
	float moss_n = vn2(vec2(x * 4.3 + 4.0, v * 2.1 + 1.0));
	float moss_foot = foot * smoothstep(.68, .84, moss_n) * .58;
	float moss_drain = run * (.55 + .45 * vn2(vec2(x * 24.0, v * 9.0))) * .62;
	float north = smoothstep(.30, .82, wn.z);
	float moss_north = north * smoothstep(.79, .92, vn2(vec2(wp.x * 3.1 + wp.z * 2.4, wp.y * 4.4) + 7.3)) * .28;
	float moss = clamp(moss_foot + moss_drain + moss_north, 0.0, 1.0);
	float damp = clamp(foot * .70 + run * .95 + drip * .55 + wash * .48, 0.0, 1.0);
	float topface = smoothstep(.35, .80, wn.y);

	if (mortar) {
		// Damp lime mortar: coarse sand/aggregate grain, never a smooth grey
		// plate. Albedo stays below the stone so it does not glow at night.
		float mn = vn2(vec2(x * 13.0, v * 15.0) + 8.1);
		float sand1 = vn2(vec2(x * 89.0, v * 103.0) + 3.7);
		float sand2 = vn2(vec2(x * 211.0, v * 187.0) + 9.1);
		float sand3 = vn2(vec2(x * 47.0, v * 53.0) + 1.9);
		float sand = clamp(.56 + .28 * (sand1 - .5) + .34 * (sand2 - .5) + .18 * (sand3 - .5) + .14 * (mn - .5), .40, 1.25);
		vec3 cement = vec3(.053, .051, .047) * sand;
		cement = mix(cement, cement * vec3(.42, .46, .36), moss * .90);
		cement = mix(cement, cement * vec3(.46, .47, .44), clamp(damp * .85 + run * .5, 0.0, 1.0));
		cement = mix(cement, cement * .82, topface * .35);
		col = cement;
		rough = clamp(.96 - .06 * damp, .78, .99);
		spec = .11;
		ao = mix(.66, 1.0, sand);
		// Coarse aggregate relief from two scales, plus a fine pitted grain.
		vec3 g = vec3(sand2 * 2.0 - 1.0, sand1 * 2.0 - 1.0, sand3 * 2.0 - 1.0) +
			vec3(sin(x * 173.0 + v * 71.0), cos(v * 199.0 + x * 53.0), 0.0) * .45;
		vec3 gt = g - wn * dot(wn, g);
		nw = normalize(wn - gt * (.16 * near_k + .05));
	} else {
		// Per-stone triplanar rock scan: different offset, rotation and scale.
		float h1 = hsh(sidn * 91.7 + 3.1);
		float h2v = hsh(sidn * 173.3 + 7.7);
		float h3 = hsh(sidn * 233.9 + 1.3);
		float ang_y = h1 * 6.2831853;
		float ang_x = (h2v - .5) * 1.5;
		float ang_z = (h3 - .5) * 1.1;
		float cy = cos(ang_y), sy = sin(ang_y), cx = cos(ang_x), sx = sin(ang_x), cz = cos(ang_z), sz = sin(ang_z);
		mat3 Ry = mat3(vec3(cy, 0.0, -sy), vec3(0.0, 1.0, 0.0), vec3(sy, 0.0, cy));
		mat3 Rx = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cx, -sx), vec3(0.0, sx, cx));
		mat3 Rz = mat3(vec3(cz, -sz, 0.0), vec3(sz, cz, 0.0), vec3(0.0, 0.0, 1.0));
		mat3 R = Ry * Rx * Rz;
		float scl = mix(.52, 1.22, hsh(sidn * 67.1 + 4.4));
		vec3 off = vec3(hsh(sidn * 31.1), hsh(sidn * 57.7), hsh(sidn * 87.3)) * 13.0;
		vec3 q = R * (wp * scl) + off;
		vec3 nq = normalize(R * wn);
		vec3 tw = pow(abs(nq), vec3(4.0));
		tw /= max(tw.x + tw.y + tw.z, .0001);
		// Only tileable rock scans: stone_0/1 and boulder_0..5 are prop atlases
		// with black cut-out backgrounds, so tiling them made black patches.
		int pick = int(min(floor(hsh(sidn * 3.17 + 9.2) * 3.0), 2.0));
		float n_depth = mix(.76, 1.42, near_k) + .30 * (1.0 - smoothstep(.028, .18, fp));
		vec3 scan;
		vec3 arm;
		vec3 n_q;
		float ref_l;
		if (pick == 0) {
			scan = tri_rgb(rock0_diff, q, tw); arm = texture(rock0_arm, dom_uv(q, tw)).rgb;
			n_q = tri_nrm(rock0_nor, q, nq, tw, n_depth); ref_l = .056;
		} else if (pick == 1) {
			scan = tri_rgb(rock1_diff, q, tw); arm = texture(rock1_arm, dom_uv(q, tw)).rgb;
			n_q = tri_nrm(rock1_nor, q, nq, tw, n_depth); ref_l = .014;
		} else if (pick == 2) {
			scan = tri_rgb(rock2_diff, q, tw); arm = texture(rock2_arm, dom_uv(q, tw)).rgb;
			n_q = tri_nrm(rock2_nor, q, nq, tw, n_depth); ref_l = .026;
		} else if (pick == 2) {
			scan = tri_rgb(rock2_diff, q, tw); arm = texture(rock2_arm, dom_uv(q, tw)).rgb;
			n_q = tri_nrm(rock2_nor, q, nq, tw, n_depth); ref_l = .158;
		} else {
			scan = tri_rgb(rock0_diff, q, tw); arm = texture(rock0_arm, dom_uv(q, tw)).rgb;
			n_q = tri_nrm(rock0_nor, q, nq, tw, n_depth); ref_l = .056;
		}
		nw = normalize(transpose(R) * n_q);
		// Neutral granite/andesite palette; the scan adds grain and chisel marks.
		vec3 base = max(COLOR.rgb, vec3(.006)) * .145;
		float gl = max(lum(scan), .004);
		float grain = clamp(gl / ref_l, .30, 2.20);
		vec3 stone = base * mix(1.0, grain, .64);
		vec3 chroma = scan / gl;
		chroma /= max(dot(chroma, vec3(.333333)), .001);
		stone *= mix(vec3(1.0), chroma, pick == 2 ? .07 : .18);
		stone *= .94 + .12 * vn2(vec2(wp.x * .9 + wp.z * .7, wp.y) * 1.1 + vec2(2.7, 5.3));
		// Damp foot and rain wash stay neutral/grey; green is only the moss mask.
		stone = mix(stone, stone * vec3(.56, .57, .55), clamp(damp * .62 + topface * .22, 0.0, 1.0));
		stone = mix(stone, stone * vec3(.20, .21, .19), clamp(run * .95 + drip * .45, 0.0, 1.0));
		vec3 moss_col = mix(vec3(.028, .040, .022), vec3(.055, .068, .034), vn2(vec2(x * 11.0, v * 9.0) + 3.1));
		stone = mix(stone, moss_col * (.78 + .35 * vn2(vec2(x * 29.0, v * 27.0))), moss * .70);
		stone *= mix(1.0, .82, wet * .55);
		col = stone;
		// Scan ARM: green roughness, red cavity/AO; grain stays visible far away.
		vec3 arm_m = arm;
		float arm_avg = dot(arm_m, vec3(.2126, .7152, .0722));
		rough = clamp(mix(.55, .96, clamp(arm_m.g * .6 + arm_avg * .4, 0.0, 1.0)) + .10 * (grain - 1.0) - .20 * damp, .46, .97);
		spec = .27 + .08 * damp - .06 * (1.0 - arm_m.r);
		ao = mix(.58, 1.0, clamp(arm_m.r, 0.0, 1.0));
	}
	col = max(col, vec3(.008));
	ALBEDO = col;
	ROUGHNESS = clamp(rough, .08, .97);
	SPECULAR = clamp(spec, .05, .8);
	METALLIC = 0.0;
	AO = clamp(ao, 0.0, 1.0);
	AO_LIGHT_AFFECT = .35;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nw), 0.0)).xyz);
}
