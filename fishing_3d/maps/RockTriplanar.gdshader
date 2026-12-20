shader_type spatial;

// Stationary, world-meter projections shared by both renderers. Only Jeju
// instantiates this material. Neither mesh UVs nor baked vertex tint are used.
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_aor : filter_linear_mipmap_anisotropic, repeat_enable; // linear R=AO, G=roughness, B=0
uniform float grain_metres : hint_range(0.05, 4.0) = 0.54;
uniform float relief_strength : hint_range(0.0, 1.5) = 0.78;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
uniform float large_metres : hint_range(0.5, 8.0) = 3.7;
uniform float large_mix : hint_range(0.0, 0.6) = 0.29;
instance uniform float water_level = -1000.0;
instance uniform float wet_reach = 0.25;
#else
// Compatibility does not support per-instance shader uniforms. Bind the
// actual sea level on this place's material (other users default to dry).
uniform float water_level = -1000.0;
uniform float wet_reach = 0.25;
#endif

varying vec3 rock_world_position;
varying vec3 rock_world_normal;

void vertex() {
	rock_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rock_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec2 tangent_slope(vec2 uv) {
	// Imported normal maps may be compressed as RG/BC5. Do not sample B.
	vec2 xy = texture(rock_normal, uv).rg * 2.0 - 1.0;
	float z = sqrt(max(0.0, 1.0 - dot(xy, xy)));
	return xy / max(0.35, z);
}

void project_rock(vec3 pos, vec3 n, out vec3 albedo, out vec2 aor, out vec3 slope) {
	vec3 w = n*n;
	w *= w;
	w /= dot(w, vec3(1.0));
	vec3 s = step(vec3(0.0), n)*2.0 - 1.0;
	// On each signed face T cross B points out. Increasing image row goes
	// down: sample at -B but interpret a positive OpenGL green as +B.
	vec2 uv_x = vec2(-s.x*pos.z, -pos.y);
	vec2 uv_y = vec2(pos.x, s.y*pos.z);
	vec2 uv_z = vec2(s.z*pos.x, -pos.y);
	albedo = texture(rock_albedo, uv_x).rgb*w.x + texture(rock_albedo, uv_y).rgb*w.y + texture(rock_albedo, uv_z).rgb*w.z;
	aor = texture(rock_aor, uv_x).rg*w.x + texture(rock_aor, uv_y).rg*w.y + texture(rock_aor, uv_z).rg*w.z;
	vec2 x = tangent_slope(uv_x);
	vec2 y = tangent_slope(uv_y);
	vec2 z = tangent_slope(uv_z);
	slope = vec3(0.0, x.y, -s.x*x.x)*w.x + vec3(y.x, 0.0, -s.y*y.y)*w.y + vec3(s.z*z.x, z.y, 0.0)*w.z;
}

void fragment() {
	vec3 n = normalize(rock_world_normal);
	vec3 albedo, slope; vec2 aor;
	project_rock(rock_world_position / grain_metres, n, albedo, aor, slope);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// A second, oblique frame gives metre-scale variation without repeating
	// the same seam/grain direction. Columns form an orthonormal world basis.
	mat3 frame = mat3(vec3(2.0,14.0,-5.0)/15.0, vec3(-10.0,5.0,10.0)/15.0, vec3(11.0,2.0,10.0)/15.0);
	vec3 broad_albedo, broad_slope; vec2 broad_aor;
	project_rock(transpose(frame)*rock_world_position / large_metres + vec3(0.19,0.41,0.73), transpose(frame)*n, broad_albedo, broad_aor, broad_slope);
	albedo = mix(albedo, broad_albedo, large_mix);
	aor = mix(aor, broad_aor, large_mix);
	slope = mix(slope, frame*broad_slope, large_mix);
#endif
	// A flat normal map returns the original geometric normal exactly. Dry
	// cliff faces never read a height ramp. Only genuine water contact wets
	// the pores; the upper limit is the instance's physical splash reach.
	slope -= n*dot(n, slope);
	float pore = clamp((1.0 - aor.r)*4.0, 0.0, 1.0);
	float fringe = max(0.001, wet_reach*mix(0.32, 1.0, pore));
	float water = 1.0 - smoothstep(0.0, fringe, rock_world_position.y - water_level);
	// Compatibility lights in sRGB; preserve comparable wet attenuation.
	float wet_tint = OUTPUT_IS_SRGB ? 0.839 : 0.68;
	ALBEDO = albedo*mix(1.0, wet_tint, water);
	AO = aor.r;
	AO_LIGHT_AFFECT = 0.22;
	float dry = clamp(mix(0.80, aor.g, 0.85), 0.52, 1.0);
	ROUGHNESS = mix(dry, clamp(dry*0.53, 0.28, 0.48), water);
	METALLIC = 0.0;
	SPECULAR = mix(0.30, 0.46, water);
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(n + slope*relief_strength*mix(1.0,0.82,water)));
}
