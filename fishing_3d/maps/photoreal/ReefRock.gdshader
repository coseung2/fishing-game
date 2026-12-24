shader_type spatial;
// renderer: forward_plus
// The reef head (OffshoreRock.reef): scanned granite laid on it from three
// sides, a scan of jointed rock over that at the size of its beds, and what
// lives on it in belts from the water up: brown weed, green slime, barnacles,
// black lichen, bare rock, and yellow lichen where only spray reaches.
// COLOR: open to the sky, sound (0 in a crack), the bed's own tone.
uniform sampler2D grain_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D grain_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D joint_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D joint_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lichen_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec3 stone : source_color = vec3(0.585, 0.575, 0.55);
uniform float mirror_level = -10000.0;
// The beds' own frame, from the world's.
uniform mat3 beds = mat3(1.0);
#include "res://maps/Swell.gdshaderinc"
uniform float swell = 0.3;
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
float fbm3(vec3 p) { return n3(p) * 0.53 + n3(p * 2.1 + 5.0) * 0.27 + n3(p * 4.3 + 9.0) * 0.13 + n3(p * 8.9) * 0.07; }

vec3 three(sampler2D tex, vec3 q, vec3 w) { return texture(tex, q.zy).rgb * w.x + texture(tex, q.xz).rgb * w.y + texture(tex, q.xy).rgb * w.z; }
// The tilt a scan's relief gives a surface facing n, in the frame q is in.
vec3 lean(sampler2D tex, vec3 q, vec3 w) {
	vec2 x = texture(tex, q.zy).xy * 2.0 - 1.0, y = texture(tex, q.xz).xy * 2.0 - 1.0, z = texture(tex, q.xy).xy * 2.0 - 1.0;
	return vec3(0.0, x.y, x.x) * w.x + vec3(y.x, 0.0, y.y) * w.y + vec3(z.x, z.y, 0.0) * w.z;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (CAMERA_POSITION_WORLD.y < mirror_level && wp.y < mirror_level) discard;
	vec3 nn = normalize(wn);
	vec3 w = pow(abs(nn), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 bq = beds * wp;
	vec3 bn = beds * nn;
	vec3 bw = pow(abs(bn), vec3(5.0));
	bw /= bw.x + bw.y + bw.z;

	float sound = COLOR.g;
	float fine = dot(three(grain_colour, wp * 0.55, w), vec3(0.3333)) / 0.053;
	float coarse = dot(three(grain_colour, wp * 0.13 + 0.37, w), vec3(0.3333)) / 0.053;
	// The jointed scan is near black with pale seams: the seams are the cracks.
	float seams = smoothstep(0.014, 0.040, dot(three(joint_colour, bq * 0.21, bw), vec3(0.3333)));
	// Directional joints in the beds' own frame: two families of fracture
	// planes along the bedding, each block between them catching the light
	// with its own plane and tone. No polygonal wire net.
	float s1 = dot(bq.xz, vec2(0.82, 0.57)) * 0.56 + 0.30 * (n3(bq * vec3(0.55, 0.35, 0.55)) - 0.5);
	float s2 = dot(bq.xz, vec2(-0.42, 0.91)) * 0.46 + bq.y * 0.58 + 0.26 * (n3(bq * vec3(0.75, 0.50, 0.75) + 7.0) - 0.5);
	float k1 = floor(s1);
	float k2 = floor(s2);
	float f1 = fract(s1), f2 = fract(s2);
	float crack = (1.0 - smoothstep(0.030, 0.085, abs(f1 - 0.5))) * 0.78;
	float crack2 = (1.0 - smoothstep(0.024, 0.072, abs(f2 - 0.5)))
		* smoothstep(0.42, 0.66, n3(vec3(k1 * 1.7, k2 * 2.3, 9.0))) * 0.52;
	crack = max(crack, crack2);
	float facet = 0.62 + 0.68 * n3(vec3(k1 * 1.7, k2 * 2.3, 3.0));
	facet *= 0.86 + 0.28 * n3(vec3(k1 * 0.7 + 5.0, k2 * 1.1, 1.0));
	float broad = fbm3(wp * 0.42);
	vec3 col = stone * stone * mix(0.62, 1.12, COLOR.b);
	col = mix(col, col * vec3(1.10, 0.96, 0.80), smoothstep(0.45, 0.75, fbm3(wp * 0.27 + 30.0)) * 0.6);
	col *= clamp(0.35 + 0.65 * fine, 0.3, 2.2) * mix(0.75, 1.2, clamp(coarse - 0.4, 0.0, 1.0)) * (0.62 + 0.75 * broad);
	col *= mix(1.0, 0.44, seams) * mix(1.0, 0.48, crack) * facet;
	// Black lichen and old damp in every crack, spreading out of it.
	float damp = max(1.0 - smoothstep(0.25, 0.95, sound + 0.35 * (broad - 0.5)), crack * 0.38);
	col *= mix(1.0, 0.34, damp);

	// The intertidal belts ride up and down with an irregular, broken edge,
	// swelling to different widths all round the rock, not a tidy level line.
	float tide_w = fbm3(wp * vec3(0.24, 0.12, 0.24) + 60.0) - 0.5;
	float tide_big = n3(wp * vec3(0.075, 0.045, 0.075) + 33.0) - 0.5;
	float tide_m = n3(wp * vec3(1.15, 0.75, 1.15) + 23.0) - 0.5;
	float over = wp.y + 2.7 * tide_w + 1.5 * tide_big + 0.70 * tide_m - 0.40 * (1.0 - COLOR.r);
	float rough = 0.93;
	// Where only spray comes: lichen in grey-green and orange rosettes.
	vec3 crust = three(lichen_colour, wp * 0.36, w);
	float grows = smoothstep(0.42, 0.62, fbm3(wp * 0.8 + 17.0)) * smoothstep(2.8, 4.2, over) * smoothstep(-0.2, 0.5, nn.y);
	float rosette = smoothstep(0.10, 0.30, crust.g - crust.b);
	col = mix(col, crust * vec3(0.95, 0.62, 0.30), grows * rosette * 0.75);
	// What the birds leave: spots and splashes on the flats, none of it running.
	float spots = smoothstep(0.60, 0.70, n3(wp * 5.1 + 3.0)) * smoothstep(0.45, 0.62, fbm3(wp * 0.9 + 80.0));
	col = mix(col, vec3(0.50, 0.49, 0.45), spots * smoothstep(0.70, 0.92, nn.y) * smoothstep(3.4, 4.6, wp.y) * 0.55);

	// The black belt over the tide marks: wide in places, pinched to a thread in others.
	float black = smoothstep(1.25, 1.65, over) * (1.0 - smoothstep(2.55, 3.45, over));
	col = mix(col, col * vec3(0.30, 0.31, 0.30), black * 0.88);
	// Barnacles, a pale crust with gaps, each a small cone.
	float cone = n3(wp * 34.0);
	float shell = smoothstep(0.72, 1.05, over) * (1.0 - smoothstep(1.55, 2.0, over)) * smoothstep(0.42, 0.58, fbm3(wp * 2.6 + 12.0));
	col = mix(col, vec3(0.235, 0.225, 0.190) * (0.45 + 0.9 * cone), shell * 0.74);
	// Green slime, then bladder wrack and gulfweed in rounded tufts down into
	// the water; not drawn out in long vertical moss streaks.
	float slime = smoothstep(0.30, 0.64, over) * (1.0 - smoothstep(0.95, 1.45, over));
	col = mix(col, vec3(0.032, 0.046, 0.016) * (0.5 + 1.0 * n3(wp * 8.0)), slime * 0.66);
	float tuft = n3(wp * vec3(10.5, 7.0, 10.5)) * 0.6 + n3(wp * vec3(24.0, 16.0, 24.0)) * 0.4;
	float weed = 1.0 - smoothstep(0.38, 0.78, over + 0.38 * (tuft - 0.5));
	col = mix(col, mix(vec3(0.012, 0.010, 0.004), vec3(0.036, 0.028, 0.010), tuft * tuft), weed * 0.88);

	// Wet as far up as the last swell has reached, and dripping dry above it.
	float reach = 0.55 + swell * swell_shape(wp.xz, swell_time) + 0.9 * (n3(vec3(wp.xz * 0.45, floor(swell_time * 0.3))) - 0.5) + 0.45 * (n3(vec3(wp.xz * 1.7, floor(swell_time * 0.45) + 3.0)) - 0.5);
	float wet = max(rain_wet, 1.0 - smoothstep(reach, reach + 0.75, wp.y));
	col *= mix(1.0, 0.48, wet * (1.0 - 0.6 * weed));
	rough = mix(rough, 0.30, wet * 0.9);
	// Under the surface the rock is a dark, neutral mass: the water then reads
	// depth there, not a bright teal blotch or a stretched brown reflection.
	float under = 1.0 - smoothstep(-0.22, 0.38, wp.y);
	col = mix(col, vec3(0.010, 0.014, 0.014), under * 0.80);
	rough = mix(rough, 0.70, under);

	vec3 tilt = lean(grain_relief, wp * 0.55, w) * 0.85;
	tilt += transpose(beds) * lean(joint_relief, bq * 0.21, bw) * 1.15;
	// Fractured blocks tilt their own way: planar faces, not a net of lines.
	tilt += transpose(beds) * (vec3(n3(vec3(k1 * 1.7, 0.0, 1.0)) - 0.5, n3(vec3(0.0, k2 * 2.3, 5.0)) - 0.5, 0.0) * 0.52);
	tilt += transpose(beds) * (vec3(n3(vec3(k1 * 1.3, k2 * 1.9, 1.0)) - 0.5, n3(vec3(k2 * 2.1, k1 * 1.1, 5.0)) - 0.5, n3(vec3(k1 * 0.9, k2 * 1.5, 9.0)) - 0.5) * 0.95);
	float e = 0.02;
	tilt += (vec3(n3((wp + vec3(e, 0, 0)) * 34.0), n3((wp + vec3(0, e, 0)) * 34.0), n3((wp + vec3(0, 0, e)) * 34.0)) - cone) * shell * -0.9;
	tilt += (vec3(n3((wp + vec3(e, 0, 0)) * vec3(24, 16, 24)), 0.0, n3((wp + vec3(0, 0, e)) * vec3(24, 16, 24))) - n3(wp * vec3(24, 16, 24))) * weed * -1.1;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nn + tilt - nn * dot(tilt, nn)), 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.08, 0.45, max(weed * 0.7, wet)) * smoothstep(-0.15, 0.25, wp.y);
	AO = mix(0.28, 1.0, COLOR.r) * mix(0.55, 1.0, sound);
	AO_LIGHT_AFFECT = 0.25;
}
