shader_type spatial;
uniform bool binding = false;
varying float axial_mm;
void vertex() { axial_mm = VERTEX.y * 1000.0; }
void fragment() {
    // The circumference closes on 24 full repeats. Filter before the weave aliases.
    float turn = UV.x * 24.0;
    float span = axial_mm / 4.5;
    float fade = 1.0 - smoothstep(0.15, 0.48, fwidth(turn) + fwidth(span));
    float weave = sin(TAU*(turn+span)) * sin(TAU*(turn-span)) * fade;
    float width = fwidth(axial_mm);
    if (binding) {
        float thread = cos(TAU*axial_mm/0.78) * (1.0-smoothstep(0.1,0.38,width));
        float edge = abs(abs(axial_mm)-8.6);
        float trim = 1.0-smoothstep(0.32,0.48+width,edge);
        trim *= 1.0-smoothstep(0.6,2.5,width);
        ALBEDO = mix(vec3(0.050,0.022,0.016)*(1.0+0.19*thread),vec3(0.51,0.27,0.085),trim);
        METALLIC = trim*0.77;
        ROUGHNESS = 0.31-0.04*thread;
    } else {
        ALBEDO = vec3(0.018,0.026,0.032)*(1.0+0.37*weave);
        ROUGHNESS = 0.32+0.055*weave;
        METALLIC = 0.23;
    }
}
