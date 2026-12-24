shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Brushes run along the member, as do the scanned wood fibres. UVs are in
// metres, with a different scan origin for each plank / shingle / strake.
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 pigment : source_color = vec4(1.0);
uniform float coverage : hint_range(0.0,1.0) = 0.0;
uniform vec2 repeats_per_metre = vec2(0.75);
uniform float normal_depth : hint_range(0.0,1.5) = 0.7;
uniform float rough_floor : hint_range(0.0,1.0) = 0.4;
uniform float metal : hint_range(0.0,1.0) = 0.0;
uniform float ember : hint_range(0.0,4.0) = 0.0;

varying float height_over_lake;
void vertex() {
    height_over_lake = (MODEL_MATRIX * vec4(VERTEX,1.0)).y;
}

void fragment() {
    // Lake camera mirror: submerged pile fragments cannot occlude dry
    // reflected bridge/jetty; above-water wet grain stays visible.
    if (CAMERA_POSITION_WORLD.y < -0.015 && height_over_lake < -0.001) discard;
    vec2 uv = UV * repeats_per_metre;
    vec3 scan = texture(grain, uv).rgb;
    vec3 detail = texture(arm, uv).rgb;
    float lightness = dot(scan, vec3(0.2126, 0.7152, 0.0722));
    // Paint colour survives, but the grain's pores and raised wear break its surface.
    float weathering = clamp((1.0-detail.r)*0.19 + (detail.g-0.5)*0.09, 0.0, 0.2);
    float coat = clamp(coverage - weathering*coverage, 0.0, 1.0);
    vec3 bare = mix(vec3(lightness), scan, 0.93);
    vec3 painted = pigment.rgb * clamp(0.68 + 0.60*sqrt(max(0.0,lightness)), 0.66, 1.17);
    // The published Fuji waterline is y=0. A broken, narrow wicking band on
    // piles, gate feet and hulls; no global tint of the shrine or bridge.
    float damp = 1.0 - smoothstep(-0.035, 0.075 + detail.r*0.065, height_over_lake);
    ALBEDO = mix(bare, painted, coat) * (1.0 - 0.26*damp);
    NORMAL_MAP = texture(relief, uv).rgb;
    NORMAL_MAP_DEPTH = normal_depth;
    AO = mix(1.0, detail.r, 0.82);
    ROUGHNESS = clamp(rough_floor + (1.0-rough_floor)*detail.g, 0.20, 0.97) * (1.0 - 0.04*damp);
    METALLIC = metal * (0.65 + 0.35*detail.b);
    SPECULAR = mix(mix(0.18, 0.36, metal), 0.09, damp);
    EMISSION = pigment.rgb * ember * (0.87+0.13*detail.r);
}
