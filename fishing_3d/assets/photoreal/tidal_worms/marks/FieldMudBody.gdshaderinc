// Data texture only. No source_color, no hint_normal: A carries roughness.
// V0 is the approximately 11 cm texture repeat, UV2.x=coverage and UV2.y=optical depth.
uniform sampler2D field_data : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 substrate_linear = vec3(0.055,0.047,0.040);
uniform float normal_strength : hint_range(0.0,2.0) = 0.90;
void fragment(){
    float cover=clamp(UV2.x,0.0,1.0);
    float inside=clamp(UV2.y,0.0,1.0);
    // The cavity is ALWAYS opaque. Only the separate low non-casting apron blends at its perimeter.
#ifdef FIELDMARK_APRON
    ALPHA=smoothstep(0.025,0.92,cover);
#endif
    float spoil=1.0-COLOR.a;
    vec2 b=mix(vec2(0.008,0.008),vec2(0.992,0.492),fract(UV));
    vec2 sx=dFdx(UV)*vec2(0.984,0.484); vec2 sy=dFdy(UV)*vec2(0.984,0.484);
    vec4 g=textureGrad(field_data,b,sx,sy), m=textureGrad(field_data,b+vec2(0.0,0.5),sx,sy);
    float detail=smoothstep(0.02,0.82,cover);
    // Oxide and black-mud masks are bounded local shifts, not a separately painted palette.
    vec3 tint=vec3(1.0)+detail*((m.r-.28)*vec3(.12,.047,-.05)-(m.g-.27)*vec3(.10,.093,.082));
    tint*=1.0+detail*((g.b-.48)*.21+(m.b-.47)*.075);
    tint*=1.0+.12*spoil;
    float cavity=1.0-.86*pow(inside,.82);
    ALBEDO=clamp(substrate_linear*tint*cavity,vec3(0.0),vec3(1.));
    vec2 xy=g.rg*2.-1.; xy*=normal_strength*detail*(1.-.76*inside);
    NORMAL_MAP=vec3(xy*.5+.5,.5+.5*sqrt(max(0.,1.-dot(xy,xy))));
    NORMAL_MAP_DEPTH=1.0;
    ROUGHNESS=clamp(mix(.55,g.a-(m.a-.5)*.11,detail)+.24*inside+.15*spoil,.22,.93);
    SPECULAR=.36*(1.-.86*inside)*(1.-.33*spoil);
    AO=1.-.58*inside; AO_LIGHT_AFFECT=.28;
}
