shader_type spatial;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
// The kites' dead pine and their nest (KiteSnag.gd): silver weathered wood,
// split along the grain, bark hanging on only low down, pale torn wood at the
// breaks, woodpeckers' holes, and brown sticks. COLOR: r bark left, g stick,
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
void fragment() {
	vec3 w = texture(wood, UV).rgb;
	float l = dot(w, vec3(.3, .59, .11));
	vec3 silver = mix(w, l * vec3(1.05, 1.03, .99), .65) * 1.5 + .025;
	// Broad weather staining, so that a long trunk is not one grey.
	silver *= .82 + .36 * vnoise(grown * vec3(2.1, .45, 2.1));
	// Long dry checks running with the grain.
	float check = smoothstep(.76, .84, vnoise(grown * vec3(11., .55, 11.) + vnoise(grown * 2.) * .6))
		* smoothstep(.35, .55, vnoise(grown * vec3(1.3, .8, 1.3) + 5.));
	silver *= 1. - .7 * check;
	// Bark in upright strips, ragged where it has come away.
	float left = 0.;
	if (COLOR.r > .01) left = smoothstep(.47, .53, COLOR.r + (vnoise(grown * vec3(3.4, .75, 3.4) + 9.) - .5) * 1.3 + (vnoise(grown * 13.) - .5) * .18);
	vec3 rind = texture(bark, UV).rgb;
	vec3 col = mix(silver, rind * vec3(1.05, .9, .76), left);
	col *= 1. - .35 * (1. - smoothstep(.0, .5, abs(left - .5))) * step(.01, COLOR.r);
	// Torn wood at a break: warmer, streaked.
	col = mix(col, silver * vec3(1.12, .96, .72) * (.65 + .7 * vnoise(grown * vec3(38., 9., 38.))), COLOR.b);
	// Sticks.
	col = mix(col, rind * vec3(1.35, 1.05, .78) * (.55 + 1.1 * COLOR.a), COLOR.g);
	for (int i = 0; i < 6; i++) {
		vec3 d = grown - holes[i].xyz;
		d.y *= .62;
		float r = length(d) / holes[i].w + (vnoise(grown * 24.) - .5) * .3;
		float rim = smoothstep(.85, 1.05, r) * (1. - smoothstep(1.15, 1.6, r));
		col = mix(col, silver * vec3(1.2, 1.05, .82), rim * .8 * (1. - COLOR.g));
		col = mix(col, vec3(.010, .007, .005), (1. - smoothstep(.75, 1., r)) * (1. - COLOR.g));
	}
	ALBEDO = col * mix(1., .62, rain_wet);
	NORMAL_MAP = mix(texture(wood_relief, UV).rgb, texture(bark_relief, UV).rgb, max(left, COLOR.g));
	NORMAL_MAP_DEPTH = 1.5;
	ROUGHNESS = mix(.86, .55, rain_wet);
	SPECULAR = .15;
}
