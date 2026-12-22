shader_type spatial;
varying float depth_mm;
void vertex() { depth_mm = VERTEX.z * 1000.0; }
void fragment() {
    // Two passes of a shallow helix. Fade the fine windings before Nyquist.
    vec2 cycle = depth_mm / 1.55 + vec2(3.0, -3.0) * UV.x;
    vec2 coverage = vec2(1.0) - smoothstep(vec2(0.18),vec2(0.5),fwidth(cycle));
    vec2 yarn = cos(TAU * cycle) * coverage;
    float ridge = max(yarn.x,yarn.y);
    float dye = 0.5 + 0.5 * cos(depth_mm*0.67 + sin(TAU*UV.x));
    ALBEDO = mix(vec3(0.115,0.158,0.092),vec3(0.17,0.213,0.118),dye) * (1.0 + 0.16*ridge);
    ROUGHNESS = 0.64 - 0.08*ridge;
}
