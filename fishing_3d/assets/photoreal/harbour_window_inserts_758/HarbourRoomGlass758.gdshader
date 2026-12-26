shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
uniform sampler2D room_opaque : hint_screen_texture, repeat_disable, filter_linear;
global uniform vec3 day_light;
uniform float pane_thickness_m : hint_range(.004,.012,.0005) = .008;
// Eight-millimetre neutral rolled window glass. At grazing angles a single,
// bounded opaque-scene sample refracts the physical interior. No emission
// rectangle, animated pattern, lights, shadow maps or per-window Viewports.
void fragment() {
    vec3 I=-normalize(VIEW);
    vec3 N=normalize(NORMAL);
    if (dot(I,N)>0.) { N=-N; }
    float c=clamp(-dot(I,N),0.,1.);
    vec3 T=refract(I,N,1./1.51);
    float c_t=max(-dot(T,N),.15);
    vec3 q0=VERTEX+I*(pane_thickness_m/max(c,.18)), q1=VERTEX+T*(pane_thickness_m/c_t);
    vec4 p0=PROJECTION_MATRIX*vec4(q0,1.),p1=PROJECTION_MATRIX*vec4(q1,1.);
    vec2 delta=.5*(p1.xy/max(p1.w,.001)-p0.xy/max(p0.w,.001));
    vec2 margin=3.*(1.0 / VIEWPORT_SIZE);
    vec2 uv=clamp(SCREEN_UV+clamp(delta,-margin,margin),margin,vec2(1.)-margin);
    float F=.041+.959*pow(1.-c,5.);
    float day=smoothstep(.22,.70,dot(day_light,vec3(.3333)));
    vec3 transmitted=textureLod(room_opaque,uv,0.).rgb;
    vec3 tint=mix(vec3(.963,.975,.968),vec3(.918,.945,.935),day);
    EMISSION=transmitted*tint*(1.-F);
    ALBEDO=mix(vec3(.012,.018,.019),clamp(COLOR.rgb*.11,vec3(.009),vec3(.039)),.4);
    ROUGHNESS=mix(.09,.16,clamp(COLOR.r*1.7,0.,1.));
    METALLIC=0.;SPECULAR=.52;
    ALPHA=.97;
}

