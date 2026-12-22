shader_type spatial;
uniform float water_height = 0.0;
varying float height_above_water;
void vertex() {
    height_above_water = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - water_height;
}
void fragment() {
    // The planar reflection shares this world-space cut with the main view.
    if (height_above_water < 0.0) discard;
    vec3 paint = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
    float dry = smoothstep(0.0, 0.016, height_above_water);
    ALBEDO = paint * mix(0.72, 1.0, dry);
    ROUGHNESS = mix(0.14, 0.42, dry);
    // Lacquered: the light runs down it in one clean line.
    CLEARCOAT = 1.0;
    CLEARCOAT_ROUGHNESS = 0.05;
    EMISSION = paint * smoothstep(0.72, 0.98, COLOR.r) * 0.20;
}
