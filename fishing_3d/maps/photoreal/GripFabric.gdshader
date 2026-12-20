shader_type spatial;
// Local millimetres keep stitches fixed to the glove through casting and recoil.
varying vec3 cloth;
void vertex() {
    cloth = VERTEX * 1000.0;
}
void fragment() {
    vec3 axis = normalize(vec3(0.7, -0.53, 0.68));
    vec3 offset = cloth - vec3(82.0, -43.0, 57.0);
    float along = dot(offset, axis);
    float across = dot(offset, normalize(vec3(0.68, 0.0, -0.7)));
    float sleeve = smoothstep(9.0, 18.0, along);
    float cuff = 1.0 - smoothstep(12.0, 16.0, abs(along));
    vec2 uv = mix(vec2(cloth.z, cloth.x + cloth.y), vec2(along, across), sleeve);
    vec2 thread = uv / vec2(1.2, 1.6);
    vec2 visibility = vec2(1.0) - smoothstep(vec2(0.2), vec2(0.52), fwidth(thread));
    vec2 weave = cos(thread * 6.2831853) * visibility;
    float rib = cos(across * 1.85) * (1.0 - smoothstep(0.7, 1.7, fwidth(across)));
    float seam = 1.0 - smoothstep(0.5, 1.2 + fwidth(along), abs(abs(along) - 9.0));
    float stitch = smoothstep(-0.6, 0.1, cos(across * 1.55)) * seam;
    float grain = mix(weave.x * weave.y, rib, cuff);
    ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (1.0 + 0.14 * grain - 0.32 * seam) + vec3(0.105,0.083,0.051) * stitch;
    ROUGHNESS = clamp(0.75 + sleeve * 0.13 + grain * 0.08, 0.55, 0.98);
    RIM = 0.09 + sleeve * 0.08;
    RIM_TINT = 0.75;
}
