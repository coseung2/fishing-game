// renderer: forward_plus
shader_type spatial;
// An old school-green chalkboard: worn slate paint, the dust of many wipings,
// and the day's writing (a picture of it, clear where nothing is written)
// laid on by a chalk that skips over the board's tooth.
uniform sampler2D writing : source_color, filter_linear, repeat_disable;
uniform vec2 size = vec2(2.5, 1.2);
uniform float written = 0.0;
varying vec3 at;
varying float face;

float h21(vec2 p) {
	uvec2 q = uvec2(ivec2(p) + 32768) * uvec2(1597334673u, 3812015801u);
	return float((q.x ^ q.y) * 1597334673u) / 4294967295.0;
}
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vn(p) * .5 + vn(p * 2.1 + 3.7) * .28 + vn(p * 4.3 + 9.1) * .15 + vn(p * 8.7 + 1.3) * .07; }

void vertex() {
	at = VERTEX;
	face = NORMAL.z;
}

void fragment() {
	vec2 p = at.xy;
	// Close up the grain is resolved; far off it averages out instead of sparkling.
	float px = max(length(dFdx(p)), length(dFdy(p)));
	float near = 1.0 - smoothstep(.0016, .0060, px);
	float mottle = fbm(p * 2.3 + 11.0);
	vec3 slate = mix(vec3(.010, .026, .020), vec3(.019, .040, .031), mottle);
	// Wiped with a dry cloth, a sweep at a time, each a little off the last.
	float turn = -.30 + .55 * (fbm(p * .8 + 5.0) - .5);
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p;
	float sweep = fbm(q * vec2(1.6, 11.0) + 3.0) * .65 + fbm(q * vec2(5.0, 60.0) + 17.0) * .35;
	float dust = smoothstep(.34, .78, sweep) * smoothstep(.25, .75, fbm(p * 1.3 + 30.0));
	// Most of it gathers low down and in the corners the cloth misses.
	dust += .45 * smoothstep(.22, .0, p.y + size.y * .5) * fbm(p * vec2(9.0, 2.0) + 71.0);
	dust += .30 * smoothstep(.16, .0, size.x * .5 - abs(p.x)) * fbm(p * vec2(3.0, 9.0) + 90.0);
	vec3 chalk = vec3(.72, .73, .69);
	vec3 col = mix(slate, chalk, dust * .115);
	float rough = mix(.62, .92, clamp(dust, 0.0, 1.0));
	if (written > .5 && face > .5) {
		// A hand's small waver, then five looks at the picture across this pixel.
		vec2 w = p + (vec2(vn(p * 17.0), vn(p * 17.0 + 40.0)) - .5) * .0060;
		vec2 uv = vec2(w.x / size.x + .5, .5 - w.y / size.y);
		vec2 dx = dFdx(p) / size * vec2(.33, -.33), dy = dFdy(p) / size * vec2(.33, -.33);
		vec4 ink = texture(writing, uv) * .28;
		ink += texture(writing, uv + dx) * .18;
		ink += texture(writing, uv - dx) * .18;
		ink += texture(writing, uv + dy) * .18;
		ink += texture(writing, uv - dy) * .18;
		float tooth = vn(p * 560.0) * .45 + vn(p * vec2(230.0, 310.0) + 7.0) * .55;
		float worn = .62 + .62 * fbm(p * 11.0 + 60.0);
		float laid = clamp(ink.a * worn * mix(.72, smoothstep(.22, .62, tooth + (ink.a - .55) * .30), near), 0.0, 1.0);
		vec3 tone = ink.rgb / max(ink.a, .001);
		col = mix(col, tone, laid * .92);
		rough = mix(rough, .97, laid);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = .22;
}
