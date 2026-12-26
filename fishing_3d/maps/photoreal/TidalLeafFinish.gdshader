shader_type spatial;
// renderer: forward_plus
// TidalFlat's 5.50 x 2.36 m steel gate only. Masks use its as-built coordinates.
// No new texture: the existing CC0 scan breaks up a deposit; it never seeds rust on bare enamel.
render_mode cull_back;
global uniform float rain_wet;
uniform sampler2D scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 coat : source_color = vec4(0.250, 0.287, 0.269, 1.0);
uniform vec4 exposed_primer : source_color = vec4(0.292, 0.228, 0.175, 1.0);
uniform vec4 oxide : source_color = vec4(0.346, 0.213, 0.135, 1.0);
uniform vec4 oxide_deep : source_color = vec4(0.200, 0.149, 0.116, 1.0);
uniform vec4 rail : source_color = vec4(0.392, 0.416, 0.403, 1.0);
uniform vec4 polished : source_color = vec4(0.438, 0.459, 0.456, 1.0);
uniform vec4 epdm : source_color = vec4(0.105, 0.124, 0.127, 1.0);
uniform int finish = 0; // 0 enamel/sections, 1 galvanized keeper and machined hardware, 2 rubber.
varying vec3 plate_position;
varying vec3 fabrication;

float inside_width(float distance_m, float full_m, float end_m) {
	return 1.0 - smoothstep(full_m, end_m, distance_m);
}

// The guide bolts' mounting surfaces are not coplanar with the main plate.
// z gating is important: don't paint a rusty ghost on unrelated steel behind a fixing.
float fastener_run(vec3 q, vec3 centre, float length_m, float wander) {
	vec3 d = q - centre;
	float down_m = -d.y;
	float t = clamp(down_m / length_m, 0.0, 1.0);
	float drift_m = wander * (0.006 * t + 0.004 * t * sin(4.4 * t));
	float line = inside_width(abs(d.x - drift_m), mix(0.011, 0.002, t), mix(0.026, 0.009, t));
	float wash = smoothstep(0.006, 0.033, down_m) * inside_width(t, 0.66, 1.0) * line;
	float halo = inside_width(length(d.xy * vec2(1.0, 0.88)), 0.025, 0.053);
	return max(halo * 0.92, wash * 0.76) * inside_width(abs(d.z), 0.021, 0.043);
}

// Old, broken shell attachment scars in the splash zone. Spatially sparse, with no
// regularly spaced visible grid. Filter the tiny rims out when a pixel is wider than a scar.
float shell_scars(vec2 face_m, float footprint_m) {
	vec2 grid = face_m * 15.5;
	vec2 cell = floor(grid);
	vec3 key = fract(vec3(cell.x, cell.y, cell.x) * vec3(0.1031, 0.1030, 0.0973));
	key += dot(key, key.yzx + 33.33);
	vec3 rnd = fract((key.xxy + key.yzz) * key.zyx);
	vec2 offset = (fract(grid) - mix(vec2(0.26), vec2(0.74), rnd.xy)) / 15.5;
	float r = mix(0.006, 0.0125, rnd.z);
	float radial = length(offset * vec2(0.93, 1.16));
	float aa = min(0.006, 0.0008 + 0.45 * footprint_m);
	float rim = inside_width(abs(radial - r), 0.0014, 0.0028 + aa);
	return rim * smoothstep(0.51, 0.81, rnd.z) * inside_width(footprint_m, 0.008, 0.023);
}

void vertex() {
	plate_position = VERTEX - vec3(0.0, 1.10, 25.62); // authored vertices, same frame on all three LODs
	fabrication = COLOR.rgb; // imported fabrication tags; not albedo
}

void fragment() {
	vec3 p = plate_position;
	float h = p.y;
	vec2 uv_scan = UV * 0.63 + vec2(0.217, 0.381);
	vec3 arm_sample = texture(scan_arm, uv_scan).rgb;
	float coarse = dot(texture(scan, uv_scan).rgb, vec3(0.25, 0.53, 0.22));
	float grit = texture(scan_arm, UV * 2.17 + vec2(0.163, 0.43)).g;
	float breakup = clamp((coarse - 0.16) * 0.9 + (grit - 0.48) * 0.47, -0.29, 0.38);
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float rub = clamp(fabrication.g, 0.0, 1.0);
	float rain_k = clamp(rain_wet, 0.0, 1.0);
	if (finish == 2) {
		// Keep the existing compression seal separate from corroded steel.
		float old_breakup = clamp((coarse - 0.16) * 0.95 + (grit - 0.48) * 0.51, -0.32, 0.42);
		float seal_wet = max(0.48 * inside_width(h, 0.017, 0.115 + 0.045 * old_breakup), 0.72 * rain_k);
		ALBEDO = epdm.rgb * (0.84 + 0.25 * grit + 0.09 * coarse) * (1.0 - seal_wet * 0.12);
		METALLIC = 0.0; SPECULAR = 0.31; ROUGHNESS = clamp(0.78 + 0.11 * (grit - 0.5) - seal_wet * 0.15, 0.48, 0.95);
		NORMAL_MAP = texture(scan_normal, UV * 2.4).rgb; NORMAL_MAP_DEPTH = 0.115;
	} else {
		float abs_x = abs(p.x);
		// Splash/retained debris, NOT the live tide level: the apron is above mean water.
		// The irregular stain feathers out 0.30–0.56 m above the sill. No straight painted stripe.
		float pooling = 0.5 + 0.5 * sin(1.87 * p.x + 0.61 * sin(3.13 * p.x - 0.4));
		float damp_top = 0.332 + 0.12 * pooling + 0.048 * sin(2.85 * p.x + 0.45) + 0.037 * breakup;
		float splash = inside_width(h, max(0.04, damp_top - 0.18), damp_top + 0.052);
		float low_grip = clamp(0.40 + 0.35 * pooling + 0.63 * breakup, 0.05, 0.95);
		float trim = 0.0;
		float weld_heat = 0.0;
		if (finish == 0) {
			// Perimeter of the rolled plate (60 mm deep); no bounding-box contours on other pieces.
			float edge_dist = min(2.75 - abs_x, min(h, 2.36 - h));
			float skin = inside_width(abs(p.z), 0.034, 0.049);
			float hem = inside_width(max(0.0, edge_dist), 0.005, 0.056 + 0.044 * pooling + 0.035 * breakup);
			float rim_var = 0.60 + 0.26 * sin(3.1 * p.x + 4.9 * h + 0.7 * sin(5.4 * h)) + 0.26 * breakup;
			trim = skin * hem * clamp(rim_var, 0.27, 1.0);

			// H sections are 4.49 m long. The *ends*, not the full lengths of all four
			// bright flange lips, hold oxide. The real intermittent fillets retain their relief.
			float row_c = 0.215; float row_i = 0.0; float half_y = 0.0785;
			if (abs(h - 0.845) < abs(h - row_c)) {row_c = 0.845; row_i = 1.0; half_y = 0.0665;}
			if (abs(h - 1.50) < abs(h - row_c)) {row_c = 1.50; row_i = 2.0; half_y = 0.0665;}
			if (abs(h - 2.18) < abs(h - row_c)) {row_c = 2.18; row_i = 3.0; half_y = 0.0785;}
			float tip_dist = abs(abs_x - 2.245);
			float hs = inside_width(abs(h - row_c), half_y + 0.004, half_y + 0.064);
			float front = smoothstep(0.024, 0.045, -p.z);
			float tip = inside_width(tip_dist, 0.015, 0.112 + 0.033 * pooling) * hs * front;
			trim = max(trim, tip * (0.89 + 0.16 * breakup));
			float row_off = 0.025 * mod(row_i, 2.0);
			float column = clamp(floor((p.x + 2.025 - row_off) / 0.645 + 0.28), 0.0, 6.0);
			float along = p.x - (-2.025 + row_off + 0.645 * column);
			float bead_len = 0.175 + 0.025 * mod(row_i + column, 3.0);
			float bead = smoothstep(-0.014, 0.005, along) * inside_width(along, bead_len - 0.004, bead_len + 0.016);
			float toe = abs(abs(h - row_c) - (half_y - 0.002));
			float joint = bead * inside_width(toe, 0.004, 0.018) * inside_width(abs(p.z + 0.044), 0.012, 0.030);
			weld_heat = max(joint * 0.44, joint * smoothstep(0.55, 0.82, fabrication.r) * 0.78);
		}

		// Only these three real fasteners bleed. Other bolts/rollers retain their factory finish.
		float drips = max(fastener_run(p, vec3(-2.433, 1.03, -0.215), 0.18, -1.0),
			fastener_run(p, vec3(2.433, 1.89, -0.215), 0.27, 1.0));
		drips = max(drips, fastener_run(p, vec3(2.342, 0.65, -0.094), 0.13, -0.7));
		float bottom_edge = inside_width(h, 0.018, 0.135) * low_grip;
		float weathering = max(max(trim, weld_heat), max(drips, max(bottom_edge * 0.76, splash * low_grip * 0.71)));
		if (finish == 1) { weathering *= 1.0 - 0.89 * rub; }
		float primer_k = smoothstep(0.18, 0.56, weathering * (1.0 + 0.48 * breakup));
		float oxide_k = smoothstep(0.39, 0.86, weathering * (1.0 + 0.55 * breakup));
		float film = splash * (0.72 + 0.24 * low_grip) * (1.0 - 0.77 * rub);
		float shell = 0.0;
		if (h < 0.53) {
			float colony = smoothstep(0.36, 0.78, pooling + 0.68 * breakup);
			float shelf = inside_width(abs(h - (damp_top - 0.16)), 0.06, 0.17);
			shell = shell_scars(p.xy, footprint) * colony * shelf * (1.0 - rub) * inside_width(abs(p.z + 0.03), 0.035, 0.13);
		}
		// Slow variation of the intact coating, below the contrast of a chip; no freckles.
		float coat_age = sin(1.87 * p.x + 1.33 * h + 0.66 * sin(2.05 * h));
		vec3 enamel = coat.rgb * (0.978 + 0.055 * coat_age + 0.042 * (arm_sample.g - 0.5) + 0.060 * (coarse - 0.16));
		vec3 metal_base = mix(rail.rgb, polished.rgb, rub) * (0.90 + 0.09 * (arm_sample.g - 0.5) + 0.13 * coarse);
		vec3 substrate = mix(finish == 0 ? enamel : metal_base, exposed_primer.rgb, 0.82 * primer_k);
		vec3 rust_tone = mix(oxide_deep.rgb, oxide.rgb, clamp(0.48 + 0.83 * (grit - 0.43) + 0.34 * coarse, 0.08, 0.94));
		vec3 surface_rgb = mix(substrate, rust_tone, oxide_k);
		surface_rgb *= mix(vec3(1.0), vec3(0.56, 0.62, 0.54), film);
		// Dull mineral rims, not white chalk/salt noise. Sun and shadow supply the brightness.
		surface_rgb = mix(surface_rgb, vec3(0.121, 0.117, 0.093), shell * 0.57);
		ALBEDO = surface_rgb * (1.0 - 0.11 * rain_k);
		METALLIC = mix(finish == 0 ? 0.035 : mix(0.55, 0.84, rub), 0.035, max(oxide_k, shell));
		float dry_rough = finish == 0 ? (0.71 + 0.024 * coat_age) : mix(0.59, 0.38, rub);
		ROUGHNESS = clamp(mix(dry_rough, 0.91, oxide_k) + mix(0.035, 0.14, oxide_k) * (arm_sample.g - 0.5) - 0.13 * film - 0.14 * rain_k + 0.11 * shell, 0.29, 0.98);
		SPECULAR = finish == 0 ? 0.29 : 0.39;
		NORMAL_MAP = texture(scan_normal, uv_scan).rgb;
		NORMAL_MAP_DEPTH = mix(finish == 0 ? 0.085 : 0.17, 0.56, max(oxide_k, max(weld_heat * 0.62, shell)));
	}
	AO = mix(1.0, arm_sample.r, finish == 0 ? 0.13 : 0.33);
}
