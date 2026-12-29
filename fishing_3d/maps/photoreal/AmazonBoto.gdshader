shader_type spatial;
// The boto's wet skin and its roll (AmazonBoto.gd's mesh, head at z 0). The
// body follows one rising and falling path, the beak first and the flukes
// last, so it arches over the water instead of tipping as one piece. Grey
// along the back, a faded muddy pink down the flanks and belly, blotched and
// scratched: dark, as anything is over black water.
// How far along its run the beak's tip has come, in metres.
uniform float head = 0.0;
uniform vec3 back : source_color = vec3(.32, .30, .31);
uniform vec3 flank : source_color = vec3(.49, .37, .37);
uniform vec3 belly : source_color = vec3(.57, .47, .45);
varying vec3 body;
const float REACH = 5.0;
const float LIFT = .92;
// The middle of the body tops out just under the water: only the melon and
// the back come up, and the flippers never do.
const float DEEP = -.93;
float path(float d) {
	float k = LIFT * PI / REACH;
	if (d < 0.) return DEEP + k * d;
	if (d > REACH) return DEEP - k * (d - REACH);
	return DEEP + LIFT * sin(PI * d / REACH);
}
float slope(float d) {
	return LIFT * PI / REACH * cos(PI * clamp(d / REACH, 0., 1.));
}
float hash3(vec3 p) { p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = p - i;
	f = f * f * (3. - 2. * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return vnoise(p) * .54 + vnoise(p * 2.13 + 7.7) * .29 + vnoise(p * 4.41 + 3.1) * .17; }
void vertex() {
	body = VERTEX;
	float d = head - VERTEX.z;
	float lean = atan(slope(d));
	float c = cos(lean);
	float s = sin(lean);
	// The flukes beat once or twice on the way over.
	float rise = VERTEX.y + .05 * sin(head * 2.6 - VERTEX.z * 1.6) * smoothstep(1.55, 2.4, VERTEX.z);
	// The beak lifts clear for a moment as it first comes up to breathe.
	rise += .15 * (1. - smoothstep(.0, .62, VERTEX.z)) * smoothstep(1.1, 1.7, head) * (1. - smoothstep(2.1, 2.9, head));
	VERTEX = vec3(VERTEX.x, path(d) + rise * c, -d + rise * s);
	NORMAL = vec3(NORMAL.x, NORMAL.y * c - NORMAL.z * s, NORMAL.z * c + NORMAL.y * s);
}
void fragment() {
	float big = fbm(body * 4.2 + 4.);
	float fine = fbm(body * 17.);
	float up = COLOR.r + (big - .5) * .28 + (fine - .5) * .1;
	vec3 col = mix(belly, flank, smoothstep(.0, .55, up));
	col = mix(col, back, smoothstep(.4, .98, up));
	// Old clouding, grey on the pink and pink through the grey, soft-edged.
	col = mix(col, back * 1.1, smoothstep(.4, .84, fbm(body * 7.5 + 11.)) * .32 * (1. - smoothstep(.5, .95, up)));
	col = mix(col, flank * .92, smoothstep(.44, .86, fbm(body * 5.5 + 31.)) * .3 * smoothstep(.45, .95, up));
	// Scratches, faint fine lines lying along the body.
	float scratch = smoothstep(.77, .86, vnoise(vec3(body.x * 115., body.y * 115., body.z * 2.6) + vnoise(body * 7.) * .35))
		* smoothstep(.48, .66, vnoise(body * 3.4 + 2.));
	col = mix(col, col * 1.45 + .01, scratch * .3);
	col = mix(col, back * .85, COLOR.b * .55);
	col *= .9 + .2 * fine;
	float mouth = (1. - smoothstep(.0028, .0065, abs(body.y - (-.056 + body.z * .085)))) * step(body.z, .40) * step(.004, abs(body.x));
	col *= 1. - .72 * mouth;
	col *= 1. - .2 * exp(-pow((body.z - .755) / .016, 2.));
	float eye = 1. - smoothstep(.011, .017, length(vec3(abs(body.x) - .108, body.y + .012, body.z - .475)));
	col = mix(col, vec3(.006), eye);
	ALBEDO = col;
	// Wet, but skin and not plastic.
	ROUGHNESS = mix(mix(.29, .5, fbm(body * 11. + 5.)), .08, eye);
	SPECULAR = .34;
}
