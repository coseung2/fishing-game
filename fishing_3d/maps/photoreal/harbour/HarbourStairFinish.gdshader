shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// r59: worn concrete/tuff stair flight. Three existing concrete scans supply
// grain, pores and tool marks with per-step triplanar offset/rotation/scale:
// floor scan on treads, wall scans on risers and side returns. Foot dust,
// puddled hollows, cracks and small rust blooms at the rail-post feet stay
// neutral grey (no green stripes).
global uniform float rain_wet;
uniform sampler2D flr_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flr_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flr_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall6_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall6_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall6_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall7_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall7_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall7_arm : filter_linear_mipmap_anisotropic, repeat_enable;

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
	// Flight local frame: X across (-.70..+.48), Y up, Z along (+2.04 front).
	// COLOR.a carries the step number in sixteenths; snap it to the exact
	// integer before hashing instead of deriving a noisy id from lp.z/lp.x.
	float step_code = floor(clamp(COLOR.a, 0.0, 1.0) * 16.0 + .5);
	float si = step_code - 1.0;
	float f = (2.04 - lp.z) / .34;
	float u = clamp(fract(f + .0005), 0.0, 1.0);
	float up = smoothstep(.42, .76, wn.y);
	bool is_tread = up > .5;
	float tread = smoothstep(.30, .72, ln.y);
	float riser = smoothstep(.35, .75, abs(ln.z));
	float side = 1.0 - smoothstep(.25, .65, abs(ln.x));
	float fp = max(length(dFdx(wp)), length(dFdy(wp)));
	float near_k = 1.0 - smoothstep(.006, .060, fp);
	float wet = clamp(rain_wet, 0.0, 1.0);

	// Per-step triplanar: every flag/step gets its own scan orientation.
	float h1 = hsh(si * 53.3 + 1.7);
	float h2v = hsh(si * 97.1 + 4.2);
	float h3 = hsh(si * 149.9 + 8.6);
	float ang_y = h1 * 6.2831853;
	float ang_x = (h2v - .5) * 1.1;
	float ang_z = (h3 - .5) * .8;
	float cy = cos(ang_y), sy = sin(ang_y), cx = cos(ang_x), sx = sin(ang_x), cz = cos(ang_z), sz = sin(ang_z);
	mat3 Ry = mat3(vec3(cy, 0.0, -sy), vec3(0.0, 1.0, 0.0), vec3(sy, 0.0, cy));
	mat3 Rx = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cx, -sx), vec3(0.0, sx, cx));
	mat3 Rz = mat3(vec3(cz, -sz, 0.0), vec3(sz, cz, 0.0), vec3(0.0, 0.0, 1.0));
	mat3 R = Ry * Rx * Rz;
	int wpick = int(mod(si, 2.0));
	float scl = is_tread ? mix(.58, 1.05, hsh(si * 23.7 + 2.5)) : mix(.42, .82, hsh(si * 71.3 + 5.1));
	vec3 off = vec3(hsh(si * 33.1 + 2.0), hsh(si * 61.7 + 3.0), hsh(si * 89.3 + 6.0)) * 11.0;
	vec3 q = R * (wp * scl) + off;
	vec3 nq = normalize(R * wn);
	vec3 tw = pow(abs(nq), vec3(4.0));
	tw /= max(tw.x + tw.y + tw.z, .0001);
	float nd = mix(.82, 1.36, near_k);
	vec3 scan;
	vec3 arm;
	vec3 n_q;
	float ref_l;
	if (is_tread) {
		scan = tri_rgb(flr_diff, q, tw); arm = texture(flr_arm, dom_uv(q, tw)).rgb;
		n_q = tri_nrm(flr_nor, q, nq, tw, nd); ref_l = .177;
	} else if (wpick == 0) {
		scan = tri_rgb(wall6_diff, q, tw); arm = texture(wall6_arm, dom_uv(q, tw)).rgb;
		n_q = tri_nrm(wall6_nor, q, nq, tw, nd); ref_l = .088;
	} else {
		scan = tri_rgb(wall7_diff, q, tw); arm = texture(wall7_arm, dom_uv(q, tw)).rgb;
		n_q = tri_nrm(wall7_nor, q, nq, tw, nd); ref_l = .228;
	}
	vec3 nw = normalize(transpose(R) * n_q);

	// Neutral concrete/tuff, scan grain and pore marks.
	vec3 base = max(COLOR.rgb, vec3(.006)) * .205;
	float gl = max(lum(scan), .004);
	float grain = clamp(gl / ref_l, .30, 2.10);
	vec3 stone = base * mix(1.0, grain, .66);
	vec3 chroma = scan / gl;
	chroma /= max(dot(chroma, vec3(.333333)), .001);
	stone *= mix(vec3(1.0), chroma, .26);
	stone *= .95 + .10 * vn2(vec2(lp.x * 3.1 + si * 2.3, lp.z * 2.7 + 1.4));

	// Worn nosing: pale, smooth where boots land; darker broken lip under it.
	float nose = tread * (1.0 - smoothstep(.02, .21, u));
	stone = mix(stone, stone * 1.12 + vec3(.002, .002, .0015), nose * .50);
	stone *= 1.0 - .20 * tread * (1.0 - smoothstep(.0, .065, u)) * (1.0 - near_k * .30);
	stone = mix(stone, stone * 1.04, (1.0 - tread) * .25);
	// Heel accumulation: grey dust and dark damp, stronger at the back.
	float heel = tread * smoothstep(.68, 1.0, u);
	float dirt = heel * (.55 + .45 * vn2(vec2(lp.x * 8.0 + si, lp.z * 6.0)));
	stone = mix(stone, stone * vec3(.60, .59, .56), dirt * .64);
	// Puddled trough: the geometry's central wear hollow keeps water.
	float midx = -.11 + .07 * sin(si * 1.39);
	float trough = exp(-pow((lp.x - midx) / .245, 2.0));
	float puddle_n = vn2(vec2(lp.x * 7.2 + si * 2.3, lp.z * 4.1 + 6.3));
	float puddle = tread * trough * smoothstep(.38, .63, puddle_n) * (.45 + .55 * smoothstep(.18, .55, u));
	puddle = max(puddle, wet * tread * trough * .35);
	stone = mix(stone, stone * vec3(.42, .44, .45), clamp(puddle * .92 + wet * .15, 0.0, 1.0));
	// Broken cracks: short transverse or one down-slope split.
	float lay = si * 3.71;
	float c1 = vn2(vec2(lp.x * 2.8 + lay, lp.z * 13.0 + lay * .7));
	float c2 = vn2(vec2(lp.x * 12.5 + lay * 1.3, lp.z * 2.6 + 2.1));
	float g1 = smoothstep(.50, .66, vn2(vec2(lp.x * 2.4 + lay * .7, lp.z * 5.1 + 3.7)));
	float g2 = smoothstep(.68, .84, vn2(vec2(si * 2.3 + 7.1, 1.9)));
	float crack = (1.0 - smoothstep(.0, .036, abs(c1 - .50))) * g1;
	crack = max(crack, (1.0 - smoothstep(.0, .028, abs(c2 - .48))) * g2 * .66);
	crack *= (tread + riser * .60);
	stone = mix(stone, stone * vec3(.24, .24, .23), crack * .88);
	// Small rust blooms only at the five left rail-post feet (local centres).
	float rust = 0.0;
	for (int k = 0; k < 5; k++) {
		float kf = float(k);
		vec2 pc = vec2(-.636, 1.92 - .9625 * kf);
		float py = .15 + .4125 * kf;
		float d2 = dot(lp.xz - pc, lp.xz - pc);
		float dy = lp.y - py;
		float spot = exp(-d2 / .0042) * exp(-dy * dy / .0075);
		spot *= smoothstep(.35, .72, vn2(vec2(lp.x * 31.0 + kf * 3.1, lp.z * 29.0 + kf)));
		rust = max(rust, spot);
	}
	stone = mix(stone, vec3(.115, .062, .030) * (.82 + .25 * grain), clamp(rust, 0.0, 1.0) * .62);

	vec3 arm_m = arm;
	float ar = clamp(arm_m.r, 0.0, 1.0);
	float rough = clamp(mix(.52, .95, clamp(arm_m.g * .55 + .45 * dot(arm_m, vec3(.25, .55, .20)), 0.0, 1.0))
			+ .10 * (grain - 1.0) - puddle * .52 - nose * .10 + dirt * .08, .20, .96);
	float spec = .25 + .38 * puddle + .05 * nose - .04 * dirt;
	float ao = mix(.60, 1.0, ar);
	stone *= mix(1.0, .88, wet * .45);
	stone = mix(stone, vec3(.05) + stone * .55, ao * .25);

	ALBEDO = max(stone, vec3(.008));
	ROUGHNESS = rough;
	SPECULAR = clamp(spec, .05, .72);
	METALLIC = 0.0;
	AO = clamp(ao, 0.0, 1.0);
	AO_LIGHT_AFFECT = .35;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
