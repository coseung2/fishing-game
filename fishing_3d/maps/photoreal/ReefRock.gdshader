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
	float broad = fbm3(wp * 0.42);
	vec3 col = stone * stone * mix(0.72, 1.10, COLOR.b);
	col = mix(col, col * vec3(1.08, 0.96, 0.82), smoothstep(0.45, 0.75, fbm3(wp * 0.27 + 30.0)) * 0.55);
	col *= clamp(0.40 + 0.60 * fine, 0.32, 2.0) * mix(0.78, 1.16, clamp(coarse - 0.4, 0.0, 1.0)) * (0.68 + 0.62 * broad);
	// Crevices only shade the rock inside the mesh's own joints; no painted
	// crack bands or stripes across the rounded surface.
	col *= mix(0.55, 1.0, smoothstep(0.12, 0.80, sound));
	col *= mix(0.88, 1.06, clamp(COLOR.b * 1.4, 0.0, 1.0));
	// Bedding runs straight through every block: the same slightly tilted
	// beds cross the flat fracture faces, each stratum its own tone and the
	// bedding plane a thin dark seam wherever it passes.
	float bed_phase = bq.y / 0.82 + 0.52 * (fbm3(vec3(bq.x * 0.27, 0.0, bq.z * 0.27)) - 0.5);
	float bed_frac = fract(bed_phase);
	float bed_seam = 1.0 - smoothstep(0.0, 0.085, min(bed_frac, 1.0 - bed_frac));
	col *= 0.90 + 0.16 * h1(vec3(floor(bed_phase), 0.0, 13.0));
	col *= mix(1.0, 0.56, bed_seam * smoothstep(-0.4, 0.25, sound));

	// The intertidal belts ride up and down in broken patches of different
	// widths all round the rock, never as level dark rings.
	float tide_w = fbm3(wp * vec3(0.24, 0.12, 0.24) + 60.0) - 0.5;
	float tide_big = n3(wp * vec3(0.075, 0.045, 0.075) + 33.0) - 0.5;
	float tide_m = n3(wp * vec3(1.15, 0.75, 1.15) + 23.0) - 0.5;
	float over = wp.y + 2.7 * tide_w + 1.5 * tide_big + 0.70 * tide_m - 0.40 * (1.0 - COLOR.r);
	float rough = 0.93;
	// Where only spray comes: lichen in grey-green and orange rosettes.
	vec3 crust = three(lichen_colour, wp * 0.36, w);
	float grows = smoothstep(0.42, 0.62, fbm3(wp * 0.8 + 17.0)) * smoothstep(2.6, 4.2, over) * smoothstep(-0.2, 0.5, nn.y);
	float rosette = smoothstep(0.10, 0.30, crust.g - crust.b);
	col = mix(col, crust * vec3(0.95, 0.62, 0.30), grows * rosette * 0.68);
	// What the birds leave: spots and splashes on the flats, none of it running.
	float spots = smoothstep(0.60, 0.70, n3(wp * 5.1 + 3.0)) * smoothstep(0.45, 0.62, fbm3(wp * 0.9 + 80.0));
	col = mix(col, vec3(0.50, 0.49, 0.45), spots * smoothstep(0.70, 0.92, nn.y) * smoothstep(3.4, 4.6, wp.y) * 0.50);

	// Dark lichen, barnacles, slime and weed in separate broken patches, so
	// their widths change all round the rock instead of forming rings.
	float p1 = smoothstep(0.34, 0.64, fbm3(wp * 0.62 + 41.0));
	float p2 = smoothstep(0.30, 0.64, fbm3(wp * 0.78 + 53.0));
	float p3 = smoothstep(0.36, 0.66, fbm3(wp * 0.58 + 67.0));
	float p4 = smoothstep(0.34, 0.68, fbm3(wp * 0.50 + 79.0));
	float black = smoothstep(0.85, 1.35, over) * (1.0 - smoothstep(2.9, 4.0, over)) * p1;
	col = mix(col, col * vec3(0.28, 0.29, 0.28), black * 0.86);
	float cone = n3(wp * 34.0);
	float shell = smoothstep(0.45, 0.85, over) * (1.0 - smoothstep(1.8, 2.5, over)) * p2;
	col = mix(col, vec3(0.235, 0.225, 0.190) * (0.45 + 0.9 * cone), shell * 0.70);
	float slime = smoothstep(0.15, 0.55, over) * (1.0 - smoothstep(1.1, 1.7, over)) * p3;
	col = mix(col, vec3(0.034, 0.048, 0.018) * (0.5 + 1.0 * n3(wp * 8.0)), slime * 0.46);
	float tuft = n3(wp * vec3(10.5, 7.0, 10.5)) * 0.6 + n3(wp * vec3(24.0, 16.0, 24.0)) * 0.4;
	float weed = (1.0 - smoothstep(0.20, 0.80, over + 0.50 * (tuft - 0.5))) * mix(0.58, 1.0, p4);
	col = mix(col, mix(vec3(0.012, 0.010, 0.004), vec3(0.036, 0.028, 0.010), tuft * tuft), weed * 0.86);

	// The intertidal skirt: dark, wet, green-brown where swell and spray keep it
	// soaked, with a broken upper edge rising against the rock joints.
	float reach = 0.55 + swell * swell_shape(wp.xz, swell_time) + 0.9 * (n3(vec3(wp.xz * 0.45, floor(swell_time * 0.3))) - 0.5) + 0.45 * (n3(vec3(wp.xz * 1.7, floor(swell_time * 0.45) + 3.0)) - 0.5);
	float wet = max(rain_wet, 1.0 - smoothstep(reach, reach + 1.15, wp.y + .35 * (tide_m + .5 * tide_big)));
	float wet_break = smoothstep(.28, .72, fbm3(wp * vec3(.85, .6, .85) + 91.0));
	col = mix(col, mix(col * vec3(.24, .27, .22), vec3(.012, .019, .011), wet_break * .50), wet * 0.92);
	// Soaked rock is dark and damp, not polished foil: rough enough that the sky
	// and lamps spread as a soft sheen over the barnacles, never a mirror plate.
	rough = mix(rough, 0.40, wet * 0.96);
	rough = max(rough, 0.36 * wet + 0.93 * (1.0 - wet));
	// Under the surface the rock is a dark, neutral mass: the water then reads
	// depth there, not a bright teal blotch or a stretched brown reflection.
	float under = 1.0 - smoothstep(-0.22, 0.38, wp.y);
	col = mix(col, vec3(0.010, 0.014, 0.014), under * 0.80);
	rough = mix(rough, 0.70, under);

	// Scan relief and the small life on a face only; the big plane changes and
	// the block tilts are in the mesh's flat normals now.
	vec3 tilt = lean(grain_relief, wp * 0.55, w) * 0.80;
	tilt += transpose(beds) * lean(joint_relief, bq * 0.21, bw) * 0.55;
	float e = 0.02;
	tilt += (vec3(n3((wp + vec3(e, 0, 0)) * 34.0), n3((wp + vec3(0, e, 0)) * 34.0), n3((wp + vec3(0, 0, e)) * 34.0)) - cone) * shell * -0.9;
	tilt += (vec3(n3((wp + vec3(e, 0, 0)) * vec3(24, 16, 24)), 0.0, n3((wp + vec3(0, 0, e)) * vec3(24, 16, 24))) - n3(wp * vec3(24, 16, 24))) * weed * -1.1;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nn + tilt - nn * dot(tilt, nn)), 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.08, mix(0.26, 0.42, clamp(wet, 0.0, 1.0)), max(weed * 0.6, wet * 0.8)) * smoothstep(-0.15, 0.25, wp.y);
	AO = mix(0.28, 1.0, COLOR.r) * mix(0.55, 1.0, sound);
	AO_LIGHT_AFFECT = 0.25;
}
