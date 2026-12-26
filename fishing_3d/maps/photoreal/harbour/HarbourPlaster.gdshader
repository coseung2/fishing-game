shader_type spatial;
// Painted cement render on the village's houses: paint gone chalky, streaked
// down from sills and parapets, scaled off to the grey render in places. The
// scan's grain is only drawn near by; at the quay's distance it turned the
// walls to white static.
uniform vec3 paint : source_color = vec3(.75, .72, .64);
uniform vec3 render : source_color = vec3(.46, .45, .42);
uniform sampler2D grain_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float worn = 1.0;
uniform float mirror_level = 0.0;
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
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz);
}
void fragment() {
	if (CAMERA_POSITION_WORLD.y < mirror_level && wp.y < mirror_level) discard;
	float px = max(length(dFdx(wp)), length(dFdy(wp)));
	float close = 1. - smoothstep(.006, .022, px);
	float mid = 1. - smoothstep(.03, .12, px);
	vec3 a = abs(wn);
	vec2 uv = a.y > .7 ? wp.xz : (a.x > a.z ? wp.zy : wp.xy);
	float along = a.x > a.z ? wp.z : wp.x;
	float upright = 1. - smoothstep(.45, .75, a.y);
	vec3 scan = texture(grain_scan, uv * .45).rgb;
	float lum = clamp(dot(scan, vec3(.3, .59, .11)) * 2.2, .5, 1.5);
	// Each house a little its own shade, bleached by turns.
	vec3 col = paint * mix(.44, .66, fbm(wp * .23 + 3.));
	col = mix(col, vec3(dot(col, vec3(.3, .59, .11))), .22 * fbm(wp * .7 + 40.));
	// Rain has drawn the dirt down in tongues, longer than wide.
	float tongue = fbm(vec3(along * 2.4, wp.y * .24, 5.)) * .7 + fbm(vec3(along * 7.1, wp.y * .55, 19.)) * .3;
	float dirt = smoothstep(.47, .70, tongue) * upright;
	col *= mix(vec3(1.), vec3(.46, .44, .40), dirt * .85 * worn);
	// Paint lifts where the wet sits, down to the grey render under it.
	float scale_ = fbm(wp * vec3(.8, 1.1, .8) + 71.) + .16 * (fbm(wp * 6.3) - .5) * mid;
	float bare = smoothstep(.60, .645, scale_) * upright * worn;
	col = mix(col, render * mix(.50, .72, fbm(wp * 3.1)), bare * .85);
	// Flat tops hold soot and moss.
	col = mix(col, vec3(.13, .13, .11) * mix(.8, 1.3, fbm(wp * 1.7)), smoothstep(.6, .9, wn.y) * .62);
	// Soft trowel mottling and fine pores; long noise contours read as
	// hand-drawn loops on a wall, so the old crack ridge is removed.
	col *= mix(1.0, .86 + .28 * fbm(vec3(uv * 2.7, 5.)), close * upright * .35);
	col *= .94 + .12 * fbm(vec3(uv * 13., 9.));
	float bits = step(.86, vnoise(vec3(uv * 43., 3.)));
	col *= 1. - .10 * bits * close * upright;
	col *= mix(1., lum, .35 * close + .10 * mid);
	ALBEDO = col;
	ROUGHNESS = .93;
	SPECULAR = .18;
	vec3 t = texture(grain_normal, uv * .45).rgb * 2. - 1.;
	vec3 world_n = wn;
	if (a.y <= .7) world_n = normalize(wn + (a.x > a.z ? vec3(0., t.y, t.x) : vec3(t.x, t.y, 0.)) * .35 * close);
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.)).xyz) * (FRONT_FACING ? 1. : -1.);
}
