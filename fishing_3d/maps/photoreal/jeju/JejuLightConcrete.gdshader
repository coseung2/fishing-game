shader_type spatial;
// The harbour light's poured concrete (JejuRocks.light): old white paint gone
// grey and chalky over form lifts, scaled off to the cement on the weather
// side, rain and rust run down from the ironwork, and the sea's stain on the
// lowest metres. With `footing` it is the bare footing: grey, broken, wet.
// Everything is laid by height over `foot` and the bearing round the tower.
uniform vec3 paint : source_color = vec3(.73, .75, .76);
uniform vec3 cement : source_color = vec3(.47, .47, .46);
uniform sampler2D grain_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 foot = vec3(0.);
uniform float footing = 0.;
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
	vec3 col = mix(paint, cement, footing);
	col *= .86 + .28 * fbm(wp * 1.1 + 3.);
	col *= mix(1., grain, .8);
	col *= 1. - .22 * pits * close;
	col *= .9 + .2 * vnoise(wp * 9.);
	if (footing < .5) {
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
			float rust = run_down(off, rusts[k].y - y, rusts[k].z, rusts[k].w, float(k) * 7. + 50.);
			col = mix(col, mix(vec3(.21, .07, .015), vec3(.4, .2, .06), vnoise(wp * 14.)), rust * .9 * upright);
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
		// Bare footing: the spray keeps its sides and broken edge dark.
		float soak = smoothstep(.78, .36, y + (fbm(wp * 2.7) - .5) * .55);
		col = mix(col, col * vec3(.34, .36, .3), soak);
		col = mix(col, vec3(.03, .042, .02), smoothstep(.55, .72, fbm(wp * 3.3 + 17.)) * soak * .8);
		rough = mix(.92, .42, soak);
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
