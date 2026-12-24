shader_type spatial;
// Photoreal tier only: a real mountain from a baked elevation grid
// (tools/scenery/dem_bake.py, built by MapBase.dem_mountain()). It is far
// beyond the game's fog, so it carries its own air: the colour fades toward
// the haze with the depth of air in front of it, less near the summit where
// the air is thin. The surface is painted by real height and slope, the way
// the mountain reads from a lake shore on a clear autumn day: snow on the
// cap, lingering in gullies and on the shaded north face, bare volcanic
// scoria above the tree line, then larch gold and dark fir below. COLOR.r
// is the baked hollowness of the ground (gullies darker), COLOR.g the real
// height in km.
render_mode cull_back, fog_disabled;
// The hour's light: 1 on a clear day (photoreal/WeatherLook.gd).
global uniform vec3 day_light;
// Rain and fog between here and there: the air's colour, and in w how much of
// a far mountain it takes; a nearer ridge loses the share `hides`.
global uniform vec4 far_air;
uniform float hides = 1.0;
uniform vec3 haze : source_color = vec3(.71, .78, .86);
uniform float air_base = .42;
uniform float air_top = .22;
uniform float snow_line = 3.0;
uniform float tree_line = 2.45;
uniform float autumn = .3;
// Real metres per game unit, so the paint's patches keep their real size.
uniform float unit_m = 1.0;
// The thick low haze at the foot is for a mountain standing on the horizon;
// nearer hills that stand in the scene turn it off.
uniform bool ground_air = true;
// Near hills: the forest shows as crowns (light tops, dark gaps) rather than
// one smooth green.
uniform float canopy = 0.0;
// The place's hill colour, as a multiplier on the forest paint.
uniform vec3 forest_tint = vec3(1.0);
varying float km;
varying float hollow;
varying vec3 wpos;

float hash(vec2 p) { vec3 q = fract(p.xyx * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + 1.), f.x), f.y);
}
float fbm(vec2 p) { float s = 0., a = .5; for (int i = 0; i < 5; i++) { s += a * noise(p); p *= 2.07; a *= .5; } return s; }
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void vertex() {
	km = COLOR.g * 4.0;
	hollow = COLOR.r;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz);
	float slope = 1. - n.y;                       // 0 flat .. 1 cliff
	vec2 q = wpos.xz * unit_m;
	float grain = fbm(q / 1400.);
	float fine = fbm(q / 230. + 7.3);
	// Real high-resolution DEM geometry is retained. Subpixel detail fades
	// with projected footprint rather than crawling in the distant mirror.
	vec2 footprint = fwidth(q);
	float detail_share = 1. - smoothstep(24., 110., max(footprint.x, footprint.y));
	float lava = mix(.5, fbm(q / 53. + vec2(3.1,8.6)), detail_share);
	// Radial erosional runs narrow down to the summit, instead of
	// repeating horizontal elevation bands.
	float gullies = clamp(hollow * 0.72 + fine * .28, 0., 1.);
	// Snow: the cap, broken by ridges, kept in gullies and on north faces.
	float north = clamp(n.z * .5 + .5, 0., 1.);       // +z faces the lake
	// Early snow runs down the gullies in long fingers below the cap and
	// leaves the ribs between them bare.
	float line = snow_line - .75 * hollow - .25 * north + (grain - .5) * .45 + (fine - .5) * .23 + (lava - .5) * .11;
	float snow = smoothstep(line - .05, line + .12, km) * (1. - smoothstep(.62, .9, slope) * .5);
	// Ground below the snow.
	vec3 scoria = mix(lin(vec3(.40, .31, .28)), lin(vec3(.26, .24, .25)), clamp(fine * .36 + gullies * .62 + lava * .28, 0., 1.));
	vec3 fir = mix(lin(vec3(.10, .17, .11)), lin(vec3(.15, .21, .13)), fine);
	vec3 larch = lin(vec3(.40, .36, .18));
	vec3 broad = mix(lin(vec3(.34, .24, .13)), lin(vec3(.27, .27, .15)), grain);
	float above_trees = smoothstep(tree_line - .35, tree_line + .25, km + (grain - .5) * .6 + (fine - .5) * .23 + (lava - .5) * .115 - .3 * hollow);
	// Larch turns gold in a band just under the tree line; lower slopes mix
	// fir with broadleaf autumn colour.
	float larch_band = smoothstep(1.6, 1.9, km) * (1. - above_trees) * smoothstep(.45, .7, fine) * autumn;
	float broad_mix = (1. - smoothstep(1.3, 1.7, km)) * smoothstep(.35, .75, grain) * autumn;
	vec3 forest = mix(fir, larch, larch_band);
	forest = mix(forest, broad, broad_mix * .7);
	forest *= forest_tint;
	vec3 ground = mix(forest, scoria, above_trees);
	// Steep gully walls show bare rock even in the forest.
	ground = mix(ground, scoria * .85, smoothstep(.55, .8, slope) * (1. - above_trees));
	vec3 snow_c = lin(vec3(.93, .95, .98)) * mix(.83, 1.03, fine*.65+lava*.35);
	vec3 c = mix(ground, snow_c, snow);
	if (canopy > 0.) {
		float crowns = noise(q / 9.) * .6 + noise(q / 23.) * .4;
		float gaps = smoothstep(.25, .55, crowns);
		c *= mix(1., mix(.45, 1.15, gaps), canopy * (1. - above_trees) * (1. - snow));
		// A few broadleaf crowns turn in the fir.
		c = mix(c, broad * 1.2, canopy * autumn * smoothstep(.72, .86, noise(q / 14. + 3.1)) * (1. - above_trees));
	}
		// Gullies hold shadow and moisture.
	c *= mix(1., .72, hollow * (1. - snow * .5));
	ALBEDO = c;
	ROUGHNESS = mix(.92, .78, snow);
	SPECULAR = mix(.10, .19, snow);
	// Its own air: thicker at the foot, thinner at the summit.
	// Height above the lake in real metres: the foot sinks into the thick
	// low haze toward the horizon, as it does in every photograph.
	float above = clamp(wpos.y * unit_m / 2450., 0., 1.);
	float air = mix(air_base, air_top, above);
	if (ground_air) air = mix(.7, air, smoothstep(0., .25, above));
	vec3 hz = lin(haze);
	// Fade toward the haze after lighting: mix as emission, dim the lit
	// surface by the same share.
	ALBEDO *= 1. - air;
	EMISSION = hz * air * .9 * day_light;
	float lost = 1. - pow(1. - clamp(far_air.w, 0., .999), hides);
	ALBEDO *= 1. - lost;
	EMISSION = mix(EMISSION, far_air.rgb, lost);
	SPECULAR *= 1. - lost;
}
