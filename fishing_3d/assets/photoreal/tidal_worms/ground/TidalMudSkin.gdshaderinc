// Shared TidalMud scan skin for turned/filled soil props.
// World-space triplanar mud_albedo / mud_normal at the near-ground scale (0.62*3),
// plus a 3.2x finer second scale mixed at 0.4. Ground colour is the same palette
// and scan-grit formula TidalMud uses, so a single scalar (0.56 inner cut,
// 0.85 outer skin) is the only colour tint applied to the soil.
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 wet_mud : source_color = vec3(0.315, 0.305, 0.290);
uniform vec3 dry_mud : source_color = vec3(0.575, 0.555, 0.520);
uniform vec3 diatoms : source_color = vec3(0.400, 0.345, 0.245);
uniform vec3 sky_fill = vec3(0.0);
uniform float night_wet = 0.0;
uniform float scan_scale = 1.86;
uniform float scan_detail_mix = 0.4;
uniform float scan_detail_scale = 3.2;

float skin_h(vec2 p) {
	vec2 hsh = vec2(0.1031, 33.33);
	vec3 q = fract(p.xyx * hsh.x);
	q += dot(q, q.yzx + hsh.y);
	q = fract(q);
	return fract((q.x + q.y) * q.z);
}

float skin_n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(skin_h(i), skin_h(i + vec2(1.0, 0.0)), f.x),
		mix(skin_h(i + vec2(0.0, 1.0)), skin_h(i + 1.0), f.x), f.y);
}

vec3 skin_weights(vec3 wn) {
	vec3 w = pow(abs(normalize(wn)), vec3(4.0));
	return w / max(w.x + w.y + w.z, 1e-4);
}

vec3 skin_tri_albedo(vec3 wp, vec3 wn, float s) {
	vec3 w = skin_weights(wn);
	return texture(mud_albedo, wp.zy * s).rgb * w.x
		+ texture(mud_albedo, wp.xz * s).rgb * w.y
		+ texture(mud_albedo, wp.xy * s).rgb * w.z;
}

vec3 skin_tri_normal(vec3 wp, vec3 wn, float s) {
	vec3 w = skin_weights(wn);
	vec2 nx = texture(mud_normal, wp.zy * s).rg * 2.0 - 1.0;
	vec2 ny = texture(mud_normal, wp.xz * s).rg * 2.0 - 1.0;
	vec2 nz = texture(mud_normal, wp.xy * s).rg * 2.0 - 1.0;
	vec3 px = vec3(0.0, -nx.y, nx.x);
	vec3 py = vec3(ny.x, 0.0, -ny.y);
	vec3 pz = vec3(nz.x, -nz.y, 0.0);
	return px * w.x + py * w.y + pz * w.z;
}

// Local mud colour from TidalMud's own dry-shore formula (scan grit, palette,
// diatoms, dampness) and its wet-normal tilt. `steep` follows TidalMud.
vec3 skin_ground_mud(vec3 wp, vec3 wn, out vec3 normal_perturb, out float steep) {
	vec3 sc = mix(skin_tri_albedo(wp, wn, scan_scale),
		skin_tri_albedo(wp, wn, scan_scale * scan_detail_scale), scan_detail_mix);
	normal_perturb = mix(skin_tri_normal(wp, wn, scan_scale),
		skin_tri_normal(wp, wn, scan_scale * scan_detail_scale), scan_detail_mix);
	float grit = dot(sc, vec3(0.3, 0.59, 0.11)) / 0.10;
	vec2 p = wp.xz;
	float n_up = clamp(wn.y, 0.0, 1.0);
	steep = smoothstep(0.03, 0.18, 1.0 - n_up);
	float patchy = skin_n(p * 0.31 + vec2(4.0)) * 0.65 + skin_n(p * 1.23) * 0.35;
	float pan = skin_n(p * 0.11 + vec2(21.0));
	float drained = smoothstep(0.60, 1.45, wp.y + (pan - 0.5) * 0.24) * (0.60 + 0.40 * smoothstep(-20.0, 12.0, wp.z));
	float soaked = clamp(1.05 - drained, 0.0, 1.0);
	float dry_skin = smoothstep(0.42, 0.84, skin_n(p * 0.42 + vec2(91.0)) * 0.65 + skin_n(p * 1.7 + vec2(17.0)) * 0.35 + 0.08 * drained);
	float damp = clamp(soaked + 0.26 * (patchy - 0.5), 0.0, 1.0);
	damp = mix(damp, damp * 0.52, dry_skin * smoothstep(0.18, 0.65, wp.y));
	vec3 mud = mix(dry_mud * 1.08, wet_mud * 0.96, clamp(0.05 + 0.95 * damp, 0.0, 1.0));
	float crumb = mix(0.28, 0.82, smoothstep(0.32, 0.74, skin_n(p * 1.5 + vec2(33.0)) + 0.30 * steep));
	mud *= (0.88 + 0.26 * patchy) * mix(1.0, clamp(grit, 0.42, 1.75), 0.45 + 0.30 * crumb);
	mud = mix(mud, diatoms * (0.75 + 0.4 * patchy), 0.14 * smoothstep(0.52, 0.72, skin_n(p * 0.17 + vec2(80.0))));
	float wetg = smoothstep(0.55, 0.90, damp);
	mud *= mix(1.0, clamp(0.56 + 0.66 * clamp(grit, 0.45, 1.65), 0.70, 1.80), wetg);
	float px = max(length(fwidth(p)), 0.0004);
	float fine = 1.0;
	if (px < 0.038) fine += 0.22 * (skin_n(p * 17.0 + vec2(31.0)) - 0.5) * (1.0 - smoothstep(0.014, 0.038, px));
	if (px < 0.018) fine += 0.14 * (skin_n(p * 43.0 + vec2(7.0)) - 0.5) * (1.0 - smoothstep(0.007, 0.018, px));
	mud *= fine;
	// Faint damp-sheet darkening like the wet flats, never a uniform pour.
	float wet_sheet = smoothstep(0.39, 0.81, skin_n(p * 0.075 + vec2(13.0)) * 0.62 + skin_n(p * 0.22 + vec2(5.0)) * 0.38);
	mud = mix(mud, mud * 0.78, wet_sheet * 0.50);
	// The damp flat also carries a slight sky sheen; the rendered ground reads
	// a little cooler than the raw wet_mud palette. Normalise the local ground
	// colour to that measured R:G:B (no pigment or per-part tint is added; the
	// soil colour is still this ground colour times one scalar below).
	mud *= vec3(1.0, 1.045, 1.14);
	return mud;
}

// TidalMud line 754 for dry shore mud (hole=0, wband=0, nwet=0, land=0).
vec3 skin_sky_emission(vec3 color, float steep) {
	vec3 e = color * sky_fill * (0.35 + 0.65 * steep) * (1.0 + 2.2 * night_wet) * (1.0 - night_wet);
	e += vec3(0.0029, 0.0035, 0.0045) * night_wet;
	return e;
}

// The one colour scalar is a visible (sRGB) multiplier on the local ground
// colour: inner cut 0.56, outer skin 0.85, ground 1.0. Convert it to linear
// light for ALBEDO so the rendered ratio matches the requested value.
vec3 skin_tint(vec3 ground_color, float visible_factor) {
	return ground_color * pow(clamp(visible_factor, 0.0, 1.0), 2.2);
}

vec3 skin_world_normal(vec3 wp, vec3 wn, out float steep) {
	vec3 pert;
	skin_ground_mud(wp, wn, pert, steep);
	return normalize(wn + pert * 0.85);
}
