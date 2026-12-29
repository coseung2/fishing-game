shader_type spatial;
// The harbour light's poured concrete (JejuRocks.light): old white paint gone
// grey and chalky over form lifts, scaled off to the cement on the weather
// side, rain and rust run down from the ironwork, and the sea's stain on the
// lowest metres. With `footing` it is the bare footing: grey, broken, wet,
// UV.x its height over the rock. With `door` it is the steel leaf, rusting.
// The rest is laid by height over `foot` and the bearing round the tower.
uniform vec3 paint : source_color = vec3(.73, .75, .76);
uniform vec3 cement : source_color = vec3(.47, .47, .46);
uniform sampler2D grain_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 foot = vec3(0.);
uniform float footing = 0.;
uniform vec3 footing_tone : source_color = vec3(.25, .25, .24);
uniform float door = 0.;
// The leaf's middle and the way across it.
uniform vec3 door_mid = vec3(0.);
uniform vec3 door_right = vec3(1., 0., 0.);
uniform vec3 door_paint : source_color = vec3(.46, .54, .55);
uniform float weather_side = -1.;
// Bearing, height it runs from, half width (m), how far down (m).
uniform vec4 rains[4];
uniform vec4 rusts[8];
varying vec3 wp;
varying vec3 wn;
float hash3(vec3 p) { p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = p - i;
	f = f * f * (3. - 2. * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return vnoise(p) * .54 + vnoise(p * 2.13 + 7.7) * .29 + vnoise(p * 4.41 + 3.1) * .17; }
float turned(float a, float b) { return atan(sin(a - b), cos(a - b)); }
// A run down from a source: `off` metres across it, `drop` metres under it.
float run_down(float off, float drop, float wide, float reach, float seed) {
	if (drop < 0. || drop > reach) return 0.;
	float wander = (vnoise(vec3(off * 17., drop * 2.3, seed)) - .5) * wide * .8;
	float across = 1. - smoothstep(wide * .45, wide, abs(off + wander));
	float streak = .55 + .45 * smoothstep(.3, .7, vnoise(vec3(off * 41., drop * .8, seed + 4.)));
	return across * streak * (1. - smoothstep(reach * .35, reach, drop));
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz);
}
void fragment() {
	vec3 r = wp - foot;
	float y = r.y;
	float ang = atan(r.z, r.x);
	float rad = length(r.xz);
	vec2 ring = vec2(cos(ang), sin(ang));
	float px = length(fwidth(wp));
	float close = 1. - smoothstep(.012, .04, px);
	float mid = 1. - smoothstep(.05, .2, px);
	float upright = 1. - smoothstep(.45, .75, abs(wn.y));
	// The grain lies round the tower on its sides and flat on its tops.
	vec2 uv = upright > .5 ? vec2(ang * 1.2, y) : wp.xz;
	float lum = dot(texture(grain_scan, uv * .55).rgb, vec3(.3, .59, .11));
	float grain = clamp(1. + (lum / .227 - 1.) * 2., .7, 1.3);
	float pits = step(.83, vnoise(wp * 38.));
	float rough = .9;
	vec3 col = mix(paint, footing_tone, footing);
	col *= .86 + .28 * fbm(wp * 1.1 + 3.);
	col *= mix(1., grain, .8);
	col *= 1. - .22 * pits * close;
	col *= .9 + .2 * vnoise(wp * 9.);
	if (door > .5) {
		// Dull paint, rust bloomed round the hinges and along the foot, run down thin.
		vec3 d = wp - door_mid;
		float u = dot(d, door_right);
		float v = d.y + .78;
		col = door_paint * (.88 + .24 * fbm(wp * 3.7)) * mix(1., grain, .2) * (.95 + .1 * vnoise(wp * 31.));
		float ragged = (fbm(wp * 27.) - .5) * .11 + (vnoise(wp * 90.) - .5) * .03;
		float rust = 0.;
		for (int k = 0; k < 2; k++) {
			float hinge = k == 0 ? .34 : 1.24;
			float from = length(vec2(u + .27, (v - hinge) * 1.7)) + ragged;
			rust = max(rust, (1. - smoothstep(.015, .12, from)) * .95);
			rust = max(rust, run_down(u + .295, hinge - v, .02, .46, float(k) * 5. + 2.) * .85);
			rust = max(rust, run_down(u + .215, hinge - v, .012, .27, float(k) * 5. + 4.) * .7);
		}
		float line = .075 + (fbm(vec3(u * 11., 3., 1.)) - .5) * .17;
		rust = max(rust, (1. - smoothstep(line - .045, line + .06, v + ragged)) * .9);
		rust = max(rust, smoothstep(.66, .78, fbm(wp * 9. + 4.)) * (1. - smoothstep(.1, .5, v)) * .55);
		rust = max(rust, run_down(u - .22, .72 - v, .012, .22, 9.) * .55);
		col = mix(col, mix(vec3(.055, .017, .01), vec3(.13, .05, .022), vnoise(wp * 34.)), rust);
		rough = mix(.7, .9, rust);
	} else if (footing < .5) {
		// Lifts: each its own shade, a dark joint between, two tie holes a panel.
		float lift = floor((y - .85) / 1.25);
		col *= .93 + .1 * hash3(vec3(lift, 3., 1.));
		float joint = 100.;
		for (int k = 0; k < 5; k++) joint = min(joint, abs(y - (2.1 + 1.25 * float(k))));
		col *= 1. - .34 * (1. - smoothstep(.012, .012 + max(px, .012), joint)) * upright;
		float panel = fract(ang / TAU * 8. + .5) - .5;
		float seam = abs(abs(panel) - .5) * TAU / 8. * rad;
		col *= 1. - .2 * (1. - smoothstep(.006, .006 + max(px, .008), seam)) * upright * step(y, 7.4);
		vec2 hole = vec2((abs(panel) - .26) * TAU / 8. * rad, y - (1.45 + floor((y - 1.45) / 1.25 + .5) * 1.25));
		col *= 1. - .6 * (1. - smoothstep(.022, .022 + max(px, .008), length(hole))) * upright * step(y, 7.3) * step(1.3, y);
		// Paint scaled off to the cement, mostly toward the weather and low down.
		float windward = smoothstep(2.0, .3, abs(turned(ang, weather_side)));
		float scale_ = fbm(vec3(ring * 2.3, y * 1.25) + 71.) + .34 * (fbm(wp * 6.3 + 4.) - .5) + .16 * (fbm(wp * 21.) - .5);
		float edge = mix(.74, .555, windward) - .09 * smoothstep(3.2, 1.4, y);
		float bare = smoothstep(edge, edge + .012, scale_) * upright;
		float lip = smoothstep(edge - .028, edge, scale_) * (1. - bare) * upright;
		col *= 1. + .12 * lip;
		col = mix(col, cement * grain * (.72 + .4 * fbm(wp * 5.1)), bare);
		col *= 1. - .3 * bare * (1. - smoothstep(edge + .012, edge + .05, scale_));
		// Rain off the gallery's edge in tongues of its own length.
		if (y < 7.55) {
			float where = smoothstep(.46, .68, vnoise(vec3(ring * 11., 2.)) * .7 + vnoise(vec3(ring * 29., 8.)) * .3);
			float reach = .7 + 4.2 * vnoise(vec3(ring * 7., 9.));
			float fine = .55 + .45 * smoothstep(.3, .7, vnoise(vec3(ring * 44., y * 1.4)));
			float tongue = where * fine * (1. - smoothstep(reach * .3, reach, 7.55 - y)) * upright;
			col = mix(col, vec3(.14, .145, .12), tongue * .72);
		}
		for (int k = 0; k < 4; k++) {
			float off = turned(ang, rains[k].x) * rad;
			float wet = run_down(off, rains[k].y - y, rains[k].z, rains[k].w, float(k) * 13.);
			col = mix(col, vec3(.12, .125, .1), wet * .8 * upright);
		}
		for (int k = 0; k < 8; k++) {
			float off = turned(ang, rusts[k].x) * rad;
			float wide = rusts[k].z * (.35 + 1.3 * vnoise(vec3((rusts[k].y - y) * 4.5, float(k), 2.)));
			float rust = run_down(off, rusts[k].y - y, wide, rusts[k].w, float(k) * 7. + 50.);
			// The first four run from the sills, fainter.
			col = mix(col, mix(vec3(.15, .055, .018), vec3(.29, .13, .045), vnoise(wp * 14.)), rust * (k < 4 ? .45 : .85) * upright);
		}
		// The sea's stain: damp up to a ragged tide of dried salt, weed below.
		float tide = 1.85 + (fbm(vec3(ring * 3.4, 1.)) - .5) * 1.3 + .35 * windward + (vnoise(wp * 13.) - .5) * .12;
		float damp = 1. - smoothstep(tide - .1, tide, y);
		col = mix(col, col * vec3(.47, .49, .39), damp);
		float crust = (1. - smoothstep(.012, .07, abs(y - tide))) * smoothstep(.3, .7, vnoise(wp * 19.));
		col = mix(col, vec3(.62, .6, .52), crust * .75);
		float weed = smoothstep(1.45, 1.0, y + (fbm(wp * 4.) - .5) * .9);
		col = mix(col, vec3(.035, .048, .022) * (.7 + .8 * vnoise(wp * 31.)), weed * .82);
		rough = mix(.9, .55, max(damp * .6, weed));
	} else {
		// Bare footing: water marks and a few shallow pools on top, runs down
		// the sides, and near the rock as wet and dark as the basalt.
		float top = smoothstep(.75, .92, wn.y);
		col *= 1. - .3 * smoothstep(.5, .6, fbm(wp * 2.1 + 31.)) * top;
		float run = smoothstep(.52, .74, vnoise(vec3(ang * 19., wp.y * 1.3, 4.)));
		col *= 1. - .28 * run * (1. - top);
		float pool = smoothstep(.66, .685, fbm(wp * vec3(1.25, 0., 1.25) + 57.)) * top;
		col *= 1. - .5 * pool;
		float soak = 1. - smoothstep(.07, .3, UV.x + (fbm(wp * 4.2) - .5) * .26);
		col = mix(col, vec3(.026, .029, .029), soak * .93);
		col = mix(col, vec3(.03, .042, .02), smoothstep(.56, .72, fbm(wp * 3.3 + 17.)) * soak * .7);
		rough = mix(mix(.92, .3, soak), .1, pool);
	}
	ALBEDO = col * COLOR.rgb;
	ROUGHNESS = rough;
	SPECULAR = .2;
	vec3 t = texture(grain_normal, uv * .55).rgb * 2. - 1.;
	vec3 t2 = texture(grain_normal, uv * 1.9 + .37).rgb * 2. - 1.;
	vec2 bump = (t.xy * 1.1 + t2.xy * .6) * max(close, mid * .5);
	vec3 along = upright > .5 ? vec3(-ring.y, 0., ring.x) : vec3(1., 0., 0.);
	vec3 up = upright > .5 ? vec3(0., 1., 0.) : vec3(0., 0., 1.);
	vec3 world_n = normalize(wn + along * bump.x + up * bump.y);
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.)).xyz) * (FRONT_FACING ? 1. : -1.);
}
