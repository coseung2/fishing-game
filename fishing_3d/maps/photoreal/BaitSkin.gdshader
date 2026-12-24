shader_type spatial;
render_mode cull_back;
// Skin of the soft baits (assets/HookBait.gd), worked out in the bait's own
// space so a small mesh still carries grains, cracks and wrinkles.
// kind 0: kneaded meal; 1: maggot, vertex alpha is how much gut shows
// through; 2: maize kernel, vertex alpha is the germ; 3: chum, breadcrumb
// and green laver kneaded with krill.
uniform int kind = 0;

varying vec3 at; // mm

vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i).x, hash3(i + vec3(1, 0, 0)).x, f.x), mix(hash3(i + vec3(0, 1, 0)).x, hash3(i + vec3(1, 1, 0)).x, f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)).x, hash3(i + vec3(1, 0, 1)).x, f.x), mix(hash3(i + vec3(0, 1, 1)).x, hash3(i + vec3(1)).x, f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return .5 * noise(p) + .27 * noise(p * 2.1 + 7.0) + .15 * noise(p * 4.3 + 3.0) + .08 * noise(p * 8.7);
}

// x: distance to the nearest grain's middle, y: to the edge between two, z: which grain.
vec3 grains(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	float near = 8.0;
	float next = 8.0;
	float who = 0.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 g = vec3(float(x), float(y), float(z));
		vec3 h = hash3(cell + g);
		float d = length(g + h - f);
		if (d < near) { next = near; near = d; who = fract(h.x * 7.3 + h.y * 3.1); }
		else if (d < next) next = d;
	}
	return vec3(near, next - near, who);
}

float crack_at(vec3 p) {
	return (1.0 - smoothstep(.0, .05, abs(fbm(p * .30 + 21.0) - .47))) * smoothstep(.45, .62, noise(p * .24 + 5.0));
}

// How far the skin stands out at a place (mm).
float height(vec3 p) {
	if (kind == 0) {
		return .055 * smoothstep(.55, .0, grains(p * 2.1 + 11.0).x) + .16 * fbm(p * 2.6) + .10 * fbm(p * 6.0)
			+ .40 * fbm(p * .34) - .05 * crack_at(p);
	}
	if (kind == 3) return .30 * smoothstep(.6, .0, grains(p * .85 + 5.0).x) + .30 * fbm(p * 1.1) + .10 * fbm(p * 4.0);
	if (kind == 1) return .05 * noise(p * 4.0) + .10 * fbm(p * 1.1);
	return .16 * fbm(p * .55) + .05 * fbm(p * vec3(1.5, 1.5, .8));
}

// The normal turned by that height, by its slope in the bait's own space.
vec3 raised(vec3 n, mat3 to_view) {
	float e = .035;
	float h = height(at);
	vec3 slope = vec3(height(at + vec3(e, 0, 0)), height(at + vec3(0, e, 0)), height(at + vec3(0, 0, e))) - h;
	slope = to_view * (slope / e);
	return normalize(n - (slope - n * dot(slope, n)));
}

void vertex() {
	at = VERTEX * 1000.0;
}

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	mat3 to_view = mat3(normalize((VIEW_MATRIX * MODEL_MATRIX)[0].xyz), normalize((VIEW_MATRIX * MODEL_MATRIX)[1].xyz), normalize((VIEW_MATRIX * MODEL_MATRIX)[2].xyz));
	if (kind == 0) {
		vec3 fine = grains(at * 2.1 + 11.0);
		float lump = fbm(at * .42);
		float crack = crack_at(at);
		vec3 meal = mix(vec3(.310, .165, .055), vec3(.420, .250, .095), smoothstep(.25, .7, lump));
		// Bran, husk and starch among the meal.
		vec3 grain = fine.z < .10 ? vec3(.120, .055, .018) : fine.z < .26 ? vec3(.500, .345, .170) : fine.z < .32 ? vec3(.610, .500, .310) : meal;
		vec3 c = mix(meal, grain, smoothstep(.62, .34, fine.x + .25 * (noise(at * 6.0) - .5)) * .8);
		c *= mix(.72, 1.12, fbm(at * 3.1 + 17.0)) * mix(1.0, .80, crack);
		float wet = smoothstep(.36, .58, fbm(at * .22 + 40.0));
		ALBEDO = c * mix(1.0, .66, wet);
		ROUGHNESS = mix(.88, .34, wet);
		SPECULAR = mix(.25, .5, wet);
	} else if (kind == 3) {
		vec3 bit = grains(at * .85 + 5.0);
		vec3 fine = grains(at * 2.6 + 31.0);
		vec3 crumb = mix(vec3(.400, .265, .130), vec3(.600, .455, .265), smoothstep(.25, .75, fbm(at * .5)));
		// Laver in green flakes, and the red of krill broken into it.
		vec3 c = mix(crumb, bit.z < .16 ? vec3(.090, .120, .030) : bit.z < .30 ? vec3(.520, .150, .085) : bit.z > .86 ? vec3(.700, .590, .400) : crumb, smoothstep(.60, .30, bit.x));
		c = mix(c, vec3(.070, .100, .028), step(fine.z, .14) * smoothstep(.55, .25, fine.x));
		c *= mix(.62, 1.10, fbm(at * 2.4 + 9.0)) * mix(.60, 1.0, smoothstep(.0, .22, bit.y));
		float wet = smoothstep(.40, .60, fbm(at * .30 + 12.0));
		ALBEDO = c * mix(1.0, .74, wet);
		ROUGHNESS = mix(.80, .30, wet);
		SPECULAR = mix(.25, .5, wet);
	} else if (kind == 1) {
		float blotch = fbm(at * 1.1);
		vec3 c = COLOR.rgb * mix(.80, 1.10, blotch);
		// Light goes in: the gut darkens the middle, the rim stays clear.
		c = mix(c, vec3(.20, .115, .055), COLOR.a * smoothstep(.55, .98, face) * mix(.35, .85, fbm(at * .8 + 9.0)));
		c = mix(c, vec3(.86, .72, .47), pow(1.0 - face, 2.5) * .5);
		ALBEDO = c;
		ROUGHNESS = mix(.22, .55, fbm(at * 2.3 + 2.0));
		SPECULAR = .45;
		SSS_STRENGTH = .35;
		BACKLIGHT = vec3(.30, .22, .12);
	} else {
		float cloud = fbm(at * .55 + 3.0);
		vec3 c = COLOR.rgb * mix(.82, 1.10, cloud);
		// Mealy pale germ, deeper gold where the hull is thick.
		c = mix(c, vec3(.70, .47, .13) * mix(.85, 1.1, cloud), COLOR.a * .55);
		c = mix(c, vec3(.80, .45, .01), pow(1.0 - face, 1.6) * .6);
		ALBEDO = c;
		ROUGHNESS = mix(.12, .34, smoothstep(.35, .65, fbm(at * .7 + 30.0)) * .7 + .3 * COLOR.a);
		SPECULAR = .5;
		SSS_STRENGTH = .30;
		BACKLIGHT = vec3(.40, .24, .03);
	}
	NORMAL = raised(NORMAL, to_view);
}
