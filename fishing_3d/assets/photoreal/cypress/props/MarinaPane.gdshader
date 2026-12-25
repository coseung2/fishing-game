// renderer: forward_plus
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
uniform sampler2D view_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 cast_colour : source_color = vec4(.84,.90,.84,1.);
uniform float frosting : hint_range(0,1) = 0.0;
void fragment() {
    vec2 edge=smoothstep(vec2(0.),vec2(.055),UV)*smoothstep(vec2(0.),vec2(.055),1.-UV);
    float putty=1.-edge.x*edge.y;
    vec2 ripple=vec2(sin(UV.y*39.+.61*sin(UV.x*14.)),sin(UV.x*24.+.57*cos(UV.y*11.)))*.002;
    float n=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
    float fr=.042+.93*pow(1.-n,5.);
    // The scene already contains real shelves, the back wall and sill. Bend
    // that image slightly (old 6 mm pane), preserving the sky sheen at grazing angles.
    vec2 uv=clamp(SCREEN_UV + (NORMAL.xy*.0032+ripple)*(1.-.37*n),vec2(.001),vec2(.999));
    vec3 through=textureLod(view_tex,uv,.09+putty*.51+frosting*.9).rgb;
    ALBEDO=mix(through*cast_colour.rgb,vec3(.28,.36,.38),fr*.46 + putty*.07);
    ROUGHNESS=.075+putty*.1+frosting*.17;
    SPECULAR=.5;
    METALLIC=0.;
    ALPHA=clamp(.26+fr*.58+putty*.09+frosting*.09,0.,.94);
}
