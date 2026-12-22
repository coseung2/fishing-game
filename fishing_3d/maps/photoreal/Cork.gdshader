shader_type spatial;
// Pressed cork: warm grain, darker lenticels and small filled pits, sanded
// smooth and a little polished by the hand.
varying vec3 at_mm;
varying vec3 out_n;
float h(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vn(vec3 p) {
    vec3 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(h(i), h(i + vec3(1,0,0)), f.x), mix(h(i + vec3(0,1,0)), h(i + vec3(1,1,0)), f.x), f.y),
        mix(mix(h(i + vec3(0,0,1)), h(i + vec3(1,0,1)), f.x), mix(h(i + vec3(0,1,1)), h(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { at_mm = VERTEX * 1000.0; out_n = NORMAL; }
void fragment() {
    float px = max(fwidth(at_mm.x), max(fwidth(at_mm.y), fwidth(at_mm.z)));
    float fine = 1.0 - smoothstep(0.35, 1.3, px);
    // Rings glued end to end, about half an inch each.
    float ring = at_mm.z / 12.7;
    vec3 p = at_mm + vec3(0.0, floor(ring) * 37.0, 0.0);
    float cloud = vn(p * vec3(0.16, 0.16, 0.11));
    float grain = vn(p * vec3(0.75, 0.75, 0.42));
    float speck = vn(p * vec3(1.9, 1.9, 1.3));
    float pit = smoothstep(0.70, 0.86, vn(p * vec3(0.62, 0.62, 0.95) + 9.0)) * (0.35 + 0.65 * fine);
    float seam = (0.45 + 0.55 * vn(at_mm * 0.35)) * (1.0 - smoothstep(0.0, 0.035 + px / 12.7, abs(fract(ring + 0.5) - 0.5))) * 0.62;
    vec3 tone = mix(vec3(0.27, 0.150, 0.070), vec3(0.43, 0.27, 0.140), smoothstep(0.2, 0.8, cloud) * 0.65 + grain * 0.35);
    tone *= 0.90 + 0.20 * speck * fine;
    tone = mix(tone, vec3(0.135, 0.066, 0.030), clamp(pit * 0.85 + seam, 0.0, 0.92));
    ALBEDO = tone;
    ROUGHNESS = 0.60 - 0.10 * cloud + 0.22 * pit;
    CLEARCOAT = 0.22;
    CLEARCOAT_ROUGHNESS = 0.38;
    AO = 1.0 - 0.5 * pit;
}
