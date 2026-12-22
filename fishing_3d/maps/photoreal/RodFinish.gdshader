shader_type spatial;
// A rod's blank and the bindings on it, both under a coat of clear lacquer:
// the colour lies deep and the light runs over the top as one sharp line.
// UV.x goes round, VERTEX.y along (each length in its own frame).
uniform bool binding = false;
uniform bool along_z = false;
uniform vec3 deep : source_color = vec3(0.050, 0.120, 0.140);
uniform vec3 thread : source_color = vec3(0.21, 0.040, 0.032);
varying float axial_mm;
varying float turn_at;
void vertex() {
    axial_mm = (along_z ? VERTEX.z : VERTEX.y) * 1000.0;
    turn_at = along_z ? atan(VERTEX.x, VERTEX.y) / TAU : atan(VERTEX.x, VERTEX.z) / TAU;
}
void fragment() {
    float width = fwidth(axial_mm);
    if (binding) {
        float yarn = cos(TAU * axial_mm / 0.42) * (1.0 - smoothstep(0.1, 0.38, width));
        ALBEDO = thread * (0.86 + 0.24 * yarn);
        ROUGHNESS = 0.55;
    } else {
        // Carbon cloth under the lacquer, felt more than seen.
        float round_ = turn_at * 14.0;
        float span = axial_mm / 3.4;
        float fade = 1.0 - smoothstep(0.12, 0.42, width / 3.4 + fwidth(UV.x) * 14.0);
        float weave = step(0.0, sin(TAU * (round_ + span)) * sin(TAU * (round_ - span)));
        ALBEDO = deep * mix(1.0, 0.66 + 0.68 * weave, fade);
        METALLIC = 0.55;
        ROUGHNESS = 0.42 - 0.10 * weave * fade;
    }
    CLEARCOAT = 1.0;
    CLEARCOAT_ROUGHNESS = 0.035;
    SPECULAR = 0.55;
}
