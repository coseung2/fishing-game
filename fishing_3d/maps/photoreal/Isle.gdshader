shader_type spatial;
// renderer: forward_plus
// An island a kilometre and more away (OffshoreRock.island): a dark evergreen
// crown over pale rock that stands out as a band at the waterline. COLOR.r is
// how wooded the spot is, COLOR.g how light its rock. Haze only lowers the
// contrast with distance: no transparency, no white flecks.
render_mode specular_schlick_ggx, cull_back, fog_disabled;
global uniform vec4 far_air;
varying vec3 wp;

float h1(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h1(i), h1(i + vec3(1, 0, 0)), f.x), mix(h1(i + vec3(0, 1, 0)), h1(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h1(i + vec3(0, 0, 1)), h1(i + vec3(1, 0, 1)), f.x), mix(h1(i + vec3(0, 1, 1)), h1(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float px = max(length(fwidth(wp)), 0.05);
	float dist = distance(CAMERA_POSITION_WORLD, wp);
	float far = 1.0 - smoothstep(3.0, 14.0, px);
	// Bedded rock, its blocks fading into broad tone with distance.
	float bed = n3(vec3(wp.x * 0.012, wp.y * 0.16 + wp.x * 0.028 + wp.z * 0.017, wp.z * 0.012));
	float block = n3(wp * vec3(0.060, 0.075, 0.060)) * 0.6 + n3(wp * vec3(0.17, 0.20, 0.17)) * 0.4;
	vec3 rock = vec3(0.024, 0.023, 0.021) * mix(0.78, 1.12, COLOR.g) * mix(0.82, 1.12, bed) * mix(1.0, 0.66 + 0.62 * block, far);
	// Pale bare rock at the water's edge, darkening up the cliff.
	float band = 1.0 - smoothstep(1.2, 9.5, wp.y + 3.2 * (bed - 0.5));
	rock *= mix(0.84, 1.35, band);
	// Dark grey-green evergreen forest, mottled by crown and shadow.
	float crown = n3(wp * vec3(0.11, 0.065, 0.11)) * 0.55 + n3(wp * vec3(0.34, 0.22, 0.34)) * 0.45;
	vec3 forest = mix(vec3(0.022, 0.033, 0.023), vec3(0.050, 0.066, 0.048), crown);
	forest = mix(forest, vec3(0.068, 0.078, 0.062), smoothstep(0.58, 0.82, crown) * 0.48);
	float wood = smoothstep(0.26, 0.68, COLOR.r + 0.22 * (crown - 0.5));
	// A few rock ribs break through the wood high up and on the steep faces.
	float ribs = smoothstep(0.66, 0.80, block) * smoothstep(0.30, 0.70, n3(wp * vec3(0.045, 0.020, 0.045) + 4.0));
	wood *= 1.0 - ribs * 0.10;
	vec3 col = mix(rock, forest, wood);
	// Continuous pale wet line where the swell meets the foot, not speckled foam.
	float wash = (1.0 - smoothstep(0.0, 1.6, wp.y + 0.8 * (n3(vec3(wp.xz * 0.11, 3.0)) - 0.5)));
	col = mix(col, vec3(0.27, 0.27, 0.25), wash * 0.22);
	// The scene's fog would wash every island to one pale lump. Its own haze
	// lowers contrast with distance instead: a near island keeps its dark wood
	// and pale shore band, a far one sinks toward the haze colour.
	vec3 hz = far_air.rgb;
	if (dot(hz, vec3(1.0)) < 0.002) hz = vec3(0.26, 0.32, 0.38);
	float haze = clamp((dist - 350.0) / 5600.0, 0.0, 1.0);
	col = mix(col, hz, clamp(0.05 + haze * 0.46 + far_air.w * 0.05, 0.0, 0.42));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.03;
}
