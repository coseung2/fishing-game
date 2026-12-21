shader_type spatial;
// renderer: forward_plus
// Photoreal tier: the spinning reel's turned metal (alloy, brass) and graphite
// (SpinningReel._finish). Base colour, metallic and roughness are the finish's
// StandardMaterial3D values; this lays one common satin finish over all three
// so they read by the light angle instead of as flat plastic or a mirror:
//   - shallow lathe-turning marks about the part's axle and fine micro-grain;
//     each fine term fades out by fwidth before it reaches a pixel, so the
//     marks stay quiet at a distance instead of sparkling or crawling;
//   - slow and fine roughness variation, and a roughness floor above the old
//     mirror-clean values, which spreads the highlight into a satin band and
//     suppresses pinpoint sun glints;
//   - the normal tilts a few degrees across the turning marks, so the bright
//     band travels with the light and camera rather than sitting still.
// The web never loads it: maps/photoreal is excluded from the web presets and
// SpinningReel keeps StandardMaterial3D off Forward+.

render_mode specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.72, 0.76, 0.78, 1.0);
uniform float metallic : hint_range(0.0, 1.0) = 0.8;
uniform float roughness : hint_range(0.0, 1.0) = 0.28;
// Axle in part-local millimetres (SpinningReel builds in millimetres before
// the 0.001 scale) and its direction in that space.
uniform vec3 axis_point = vec3(0.0);
uniform vec3 axis_dir = vec3(0.0, 0.0, 1.0);
// Turning passes per millimetre along the axle (about 0.6 mm pitch).
uniform float turning = 1.6;

varying vec3 local_mm;
varying vec3 local_normal;

float h3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x),
		mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x),
		mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Fades a detail coordinate out before one repeat reaches a pixel (Nyquist),
// so fine grooves and grain dissolve into the roughness instead of aliasing.
float resolve(float cycles_per_pixel) {
	return 1.0 - smoothstep(0.16, 0.46, cycles_per_pixel);
}

void vertex() {
	local_mm = VERTEX * 1000.0;
	local_normal = NORMAL;
}

void fragment() {
	vec3 n = normalize(local_normal);
	vec3 axis = normalize(axis_dir);
	vec3 rel = local_mm - axis_point;
	float axial = dot(rel, axis);
	vec3 radial_vec = rel - axis * axial;
	float radius = length(radial_vec);
	vec3 radial_dir = radial_vec / max(radius, 0.001);
	// Cylinder walls turn as rings along the axle; end faces as rings about
	// it. On bevels the two projections blend.
	float facing = smoothstep(0.35, 0.8, abs(dot(n, axis)));
	float along = mix(axial, radius, facing);
	vec3 grow = normalize(mix(axis, radial_dir, facing) + vec3(1e-4));
	grow = normalize(grow - n * dot(grow, n));

	// Lathe-turning: fine pitch with deeper and shallower passes, faded out
	// before Nyquist. The analytic slope tilts the normal so the groove
	// highlights follow the light rather than only tinting the metal.
	float cycles = along * turning;
	float turn = resolve(fwidth(cycles));
	float passes = 0.72 + 0.28 * sin(along * 0.83 + radius * 0.37 + axial * 0.19);
	float groove = sin(TAU * cycles) * turn * passes;
	float slope = -cos(TAU * cycles) * turn * passes * 0.085;

	// Micro-grain from the tool and blast marks: two sizes, each faded by its
	// own footprint, so a close look shows grain and a distant one satin.
	vec3 grain_coord = local_mm / 1.35 + vec3(1.3, 4.7, 2.1);
	vec3 fine_coord = local_mm / 0.52 + vec3(8.2, 3.1, 6.4);
	float grain_on = resolve(max(fwidth(grain_coord.x), max(fwidth(grain_coord.y), fwidth(grain_coord.z))));
	float fine_on = resolve(max(fwidth(fine_coord.x), max(fwidth(fine_coord.y), fwidth(fine_coord.z))));
	float grain = (vn(grain_coord) - 0.5) * 2.0 * grain_on;
	float fine = (vn(fine_coord) - 0.5) * 2.0 * fine_on;

	// Slow banding: heat-treat and handling variation across the part.
	float band = 0.5 * sin(axial * 0.21 + radius * 0.33 + local_mm.x * 0.17)
		+ 0.5 * sin(local_mm.y * 0.27 - local_mm.z * 0.13 + 1.7);

	float metal = clamp(metallic, 0.0, 1.0);
	// Both metal and graphite take the same satin rule; the band and the
	// normal tilt lean a little further toward metal, so graphite stays matte.
	float tone = 1.0 + 0.085 * groove + 0.038 * grain + 0.020 * fine + 0.022 * band;
	ALBEDO = base_color.rgb * tone;

	// Roughness only moves up from the finish value and never below its satin
	// floor, so no micro-facet returns to pinch-sharp glints. The dielectric
	// share (the less metallic graphite carries more of it) drops a little too.
	float lift = 0.045 + 0.030 * groove + 0.026 * grain + 0.016 * fine
		+ 0.038 * band * (0.45 + 0.55 * metal);
	ROUGHNESS = clamp(max(roughness + lift, roughness + 0.035), 0.0, 0.94);
	SPECULAR = mix(0.42, 0.50, metal);

	vec3 bumped = normalize(n - grow * slope * (0.55 + 0.45 * metal));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(bumped, 0.0)).xyz);
}
