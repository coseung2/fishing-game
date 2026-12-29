shader_type spatial;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
// The kites' dead pine and their nest (KiteSnag.gd): weathered grey wood stained
// brown and green and split along the grain, a pine's great red-brown plates of
// bark hanging on only low down, torn wood at the breaks, woodpeckers' holes,
// and brown sticks. COLOR: r bark left, g stick,
// b broken, a the stick's tone.
uniform sampler2D wood : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Middle and size of each hole, in the tree's own metres.
uniform vec4 holes[6];
varying vec3 grown;
float hash3(vec3 p) { p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = p - i;
	f = f * f * (3. - 2. * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() { grown = VERTEX; }
// The bark's plates, taller than wide: x how far this point is from the nearest
// crack between them, y the plate's own number.
vec2 plates(vec3 p) {
	p = p * vec3(4.4, 1.7, 4.4) + (vec3(vnoise(p * 5.), vnoise(p * 5. + 7.), vnoise(p * 5. + 13.)) - .5) * .7;
	vec3 i = floor(p), f = p - i;
	float near = 9., next = 9., own = 0.;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 c = vec3(float(x), float(y), float(z));
		vec3 id = i + c;
		vec3 d = c + vec3(hash3(id), hash3(id + 19.3), hash3(id + 41.7)) * .9 - f;
		float l = dot(d, d);
		if (l < near) { next = near; near = l; own = hash3(id + 5.1); } else if (l < next) next = l;
	}
	return vec2(sqrt(next) - sqrt(near), own);
}
void fragment() {
	vec3 w = texture(wood, UV).rgb;
	float l = dot(w, vec3(.3, .59, .11));
	vec3 silver = mix(w, l * vec3(1.04, 1.02, .98), .5) * 1.05 + .012;
	// Broad weather staining, so that a long trunk is not one grey: brown where
	// the rot has got in, green where moss has.
	silver *= .8 + .36 * vnoise(grown * vec3(2.1, .45, 2.1));
	float brown = smoothstep(.45, .75, vnoise(grown * vec3(2.6, .6, 2.6) + 21.));
	silver *= mix(vec3(1.), vec3(1.02, .76, .54), brown * .8);
	float moss = smoothstep(.55, .78, vnoise(grown * vec3(3.1, .9, 3.1) + 37.) + (vnoise(grown * 17.) - .5) * .3);
	silver *= mix(vec3(1.), vec3(.66, .80, .44), moss * .75);
	// Deep dry checks running with the grain, and finer ones between.
	float check = smoothstep(.70, .80, vnoise(grown * vec3(10., .48, 10.) + vnoise(grown * 2.) * .6))
		* smoothstep(.30, .52, vnoise(grown * vec3(1.3, .8, 1.3) + 5.));
	float fine = smoothstep(.76, .86, vnoise(grown * vec3(27., 1.5, 27.) + 3.));
	silver *= (1. - .86 * check) * (1. - .45 * fine);
	vec3 rind = texture(bark, UV).rgb;
	float rind_l = dot(rind, vec3(.3, .59, .11));
	// Bark comes away a whole plate at a time, so its edge is ragged.
	float left = 0.;
	float crack = 0.;
	vec2 plate = vec2(0.);
	if (COLOR.r > .01) {
		plate = plates(grown);
		left = smoothstep(.485, .515, COLOR.r + (plate.y - .5) * .85 + (vnoise(grown * vec3(9., 4., 9.) + 9.) - .5) * .28);
		crack = 1. - smoothstep(.04, .17, plate.x);
	}
	vec3 red = vec3(.175, .074, .042) * mix(vec3(.72, .78, .82), vec3(1.3, 1.18, 1.), plate.y) * (.45 + rind_l * 8.5);
	vec3 rough_bark = mix(red, vec3(.016, .010, .007), crack * .92);
	vec3 col = mix(silver, rough_bark, left);
	// The shade the loose edge throws on the bare wood.
	col *= 1. - .4 * (1. - smoothstep(.0, .5, abs(left - .5))) * step(.01, COLOR.r);
	// Torn wood at a break: warmer, streaked.
	col = mix(col, silver * vec3(1.3, 1.05, .75) * (.65 + .7 * vnoise(grown * vec3(38., 9., 38.))), COLOR.b);
	// Sticks.
	col = mix(col, rind * vec3(1.35, 1.05, .78) * (.55 + 1.1 * COLOR.a), COLOR.g);
	for (int i = 0; i < 6; i++) {
		vec3 d = grown - holes[i].xyz;
		d.y *= .62;
		float r = length(d) / holes[i].w + (vnoise(grown * 24.) - .5) * .3;
		float rim = smoothstep(.85, 1.05, r) * (1. - smoothstep(1.15, 1.6, r));
		col = mix(col, silver * vec3(1.35, 1.1, .8), rim * .8 * (1. - COLOR.g));
		col = mix(col, vec3(.010, .007, .005), (1. - smoothstep(.75, 1., r)) * (1. - COLOR.g));
	}
	ALBEDO = col * mix(1., .62, rain_wet);
	// The plates stand proud of their cracks; near at hand only, where the
	// screen can hold the slope.
	float height = mix(-.028 * check, .035 * smoothstep(.0, .3, plate.x), left) * (1. - smoothstep(14., 30., length(VERTEX)));
	vec3 across = dFdx(VERTEX), down = dFdy(VERTEX);
	vec3 r1 = cross(down, NORMAL), r2 = cross(NORMAL, across);
	float det = dot(across, r1);
	NORMAL = normalize(abs(det) * NORMAL - sign(det) * (dFdx(height) * r1 + dFdy(height) * r2));
	NORMAL_MAP = mix(texture(wood_relief, UV).rgb, texture(bark_relief, UV).rgb, max(left, COLOR.g));
	NORMAL_MAP_DEPTH = 1.6;
	ROUGHNESS = mix(.88, .55, rain_wet);
	SPECULAR = .12;
}
