// renderer: forward_plus
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
void fragment() {
    // A fine blackened insect screen, not a black plank in the door. At a
    // distance integrate each weave cell instead of producing a moiré screen.
    vec2 p=UV*vec2(164.,164.);
    vec2 grid=abs(fract(p+.5)-.5);
    vec2 pixel=max(fwidth(p),vec2(.0001));
    vec2 wire=1.-smoothstep(vec2(.065)-pixel*.52,vec2(.065)+pixel*.52,grid);
    float coverage=1.-(1.-wire.x)*(1.-wire.y);
    float unresolved=smoothstep(.2,1.,max(pixel.x,pixel.y));
    ALBEDO=vec3(.055,.068,.062);
    SPECULAR=.29;
    ROUGHNESS=.67;
    METALLIC=.45;
    ALPHA=mix(coverage*.79,.188,unresolved);
}
