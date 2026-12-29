shader_type spatial;
// renderer: forward_plus
// The forest floor and closed canopy of the hills round a place: scanned
// leaf litter near by, mottled crowns where the hill stands too far off for
// its planted trees (ScanHills.gd).
uniform sampler2D litter : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 pine : source_color = vec3(0.13, 0.17, 0.09);
uniform vec3 broad : source_color = vec3(0.18, 0.21, 0.09);
uniform vec3 turned : source_color = vec3(0.27, 0.19, 0.08);
uniform float trees_end = 480.0;
// How far apart in light and lean the far crowns are, and the ground's tint.
uniform float crisp = 1.0;
uniform vec3 ground = vec3(0.36, 0.38, 0.24);
varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// Distance to the nearest crown, its own number, and the way down its side.
vec4 crown(vec2 p) {
	vec2 i = floor(p);
	vec4 best = vec4(9.0, 0.0, 0.0, 0.0);
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 c = i + vec2(float(x), float(y));
		vec2 q = c + vec2(hash(c), hash(c + 17.0)) - p;
		float d = dot(q, q);
		if (d < best.x) best = vec4(d, hash(c + 5.0), -q);
	}
	return best;
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}
void fragment() {
	float d = distance(wp, CAMERA_POSITION_WORLD);
	float patchy = vnoise(wp.xz * 0.013) * 0.65 + vnoise(wp.xz * 0.05 + 9.0) * 0.35;
	// Past half a kilometre single crowns are finer than a pixel.
	float fine = 1.0 - smoothstep(500.0, 1300.0, d) * 0.8;
	fine *= crisp;
	float far = smoothstep(trees_end - 170.0, trees_end - 20.0, d);
	vec4 c = vec4(0.0);
	vec3 crowns = vec3(0.0);
	// Nearer than the trees' own end the slope is bare floor: the nine-cell
	// search for crowns and their colours would be multiplied by zero.
	if (far > 0.0) {
		c = crown(wp.xz / 5.0);
		float leafy = smoothstep(0.40, 0.68, patchy - (wp.y - 120.0) * 0.0009 + (vnoise(wp.xz * 0.21) - 0.5) * 0.22);
		crowns = mix(pine, mix(broad, turned, smoothstep(0.55, 0.8, vnoise(wp.xz * 0.09 + 31.0))), leafy);
		crowns *= 0.62 + 0.5 * vnoise(wp.xz * 0.034 + 4.0);
		crowns *= mix(1.0, (0.78 + 0.42 * c.y) * mix(1.12, 0.4, smoothstep(0.08, 0.6, c.x)), fine);
	}
	vec3 floor_ = mix(vec3(dot(texture(litter, wp.xz * 0.21).rgb, vec3(0.3, 0.59, 0.11))), texture(litter, wp.xz * 0.21).rgb, 0.3) * ground * (0.6 + 0.6 * patchy);
	ALBEDO = mix(floor_, crowns, far);
	vec3 n = normalize(wn + vec3(c.z, 0.0, c.w) * 0.7 * far * fine);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
}
