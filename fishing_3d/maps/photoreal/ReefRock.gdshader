shader_type spatial;
// renderer: forward_plus
// Granite of the reef head: a scanned block grown to its real size, with its
// own cracks and faces, and over that the grain of a stone as big as it now
// is. From the water up it is weed, barnacles, bare washed rock, and on top
// what the birds have left.
uniform sampler2D block_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D block_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D grain_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 stone : source_color = vec3(0.56, 0.545, 0.51);
uniform float mirror_level = -10000.0;
global uniform float rain_wet;
varying vec3 wp;
varying vec3 wn;

float h1(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h1(i), h1(i + vec3(1, 0, 0)), f.x), mix(h1(i + vec3(0, 1, 0)), h1(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h1(i + vec3(0, 0, 1)), h1(i + vec3(1, 0, 1)), f.x), mix(h1(i + vec3(0, 1, 1)), h1(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return n3(p) * 0.53 + n3(p * 2.1 + 5.0) * 0.27 + n3(p * 4.3 + 9.0) * 0.13 + n3(p * 8.9) * 0.07; }

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (CAMERA_POSITION_WORLD.y < mirror_level && wp.y < mirror_level) discard;
	vec3 n = normalize(wn);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 q = wp * 0.42;
	vec3 grain = texture(grain_colour, q.zy).rgb * w.x + texture(grain_colour, q.xz).rgb * w.y + texture(grain_colour, q.xy).rgb * w.z;
	float own = dot(texture(block_colour, UV).rgb, vec3(0.3, 0.6, 0.1));
	float fine = dot(grain, vec3(0.3, 0.6, 0.1));
	float broad = fbm(wp * 0.45);
	vec3 col = stone * clamp(0.30 + 1.9 * own, 0.35, 1.5) * (0.55 + 2.2 * fine) * (0.72 + 0.5 * broad);
	// Joints: dark cracks along the way the block was split, stained below.
	float bent = 0.6 * fbm(wp * 0.8 + 20.0);
	float c1 = abs(fract((wp.x * 0.82 + wp.z * 0.57 + bent) * 0.47) - 0.5);
	float c2 = abs(fract((wp.y + 0.18 * wp.x + bent) * 0.62) - 0.5);
	float c3 = abs(fract((-wp.x * 0.5 + wp.z * 0.87 + bent) * 0.36) - 0.5);
	float crack = max(max(1.0 - smoothstep(0.002, 0.014, c1), 0.8 * (1.0 - smoothstep(0.002, 0.012, c2))), 1.0 - smoothstep(0.002, 0.012, c3));
	crack *= smoothstep(0.35, 0.6, fbm(wp * 0.9 + 3.0));
	col *= 1.0 - 0.72 * crack;
	// Long rust-brown and black stains where water comes down.
	float run = smoothstep(0.50, 0.78, n3(vec3(wp.x * 1.7, wp.y * 0.16, wp.z * 1.7)) * 0.6 + n3(vec3(wp.x * 5.1, wp.y * 0.3, wp.z * 5.1)) * 0.4) * (1.0 - smoothstep(0.3, 0.8, n.y));
	col *= mix(vec3(1.0), vec3(0.50, 0.44, 0.37), run * 0.8);
	// Birds sit on the tops and it runs down from there.
	float white = smoothstep(0.45, 0.8, n.y) * smoothstep(3.6, 6.0, wp.y) * smoothstep(0.46, 0.66, fbm(wp * 1.3 + 40.0));
	white = max(white, 0.7 * smoothstep(3.0, 5.5, wp.y) * smoothstep(0.64, 0.80, n3(vec3(wp.x * 2.9, wp.y * 0.22, wp.z * 2.9))));
	col = mix(col, vec3(0.62, 0.61, 0.57), white * 0.65);

	float rough = 0.93;
	float line = wp.y + 0.7 * (fbm(wp * vec3(0.7, 0.3, 0.7) + 60.0) - 0.5);
	// Barnacles, pale, over the weed, brown-black and always wet.
	float shell = smoothstep(0.75, 1.0, line) * (1.0 - smoothstep(1.35, 1.9, line));
	col = mix(col, vec3(0.33, 0.32, 0.28) * (0.6 + 0.8 * n3(wp * 17.0)), shell * 0.55);
	float weed = 1.0 - smoothstep(0.65, 1.0, line);
	col = mix(col, vec3(0.017, 0.015, 0.008) * (0.5 + 1.2 * n3(wp * 6.0)), weed * 0.9);
	rough = mix(rough, 0.42, weed * 0.8);
	float wet = max(rain_wet, 1.0 - smoothstep(0.9, 1.7, line));
	col *= mix(1.0, 0.62, wet * (1.0 - weed));
	rough = mix(rough, 0.38, wet * 0.6);

	vec3 g = (texture(grain_relief, q.zy).xyz * w.x + texture(grain_relief, q.xz).xyz * w.y + texture(grain_relief, q.xy).xyz * w.z) * 2.0 - 1.0;
	vec3 b = texture(block_relief, UV).xyz;
	NORMAL_MAP = clamp(b + vec3(g.xy * 0.35, 0.0), 0.0, 1.0);
	NORMAL_MAP_DEPTH = 1.7;
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.10, 0.45, max(weed, wet)) * smoothstep(-0.3, 0.0, wp.y);
	AO = 1.0 - 0.6 * crack;
}
