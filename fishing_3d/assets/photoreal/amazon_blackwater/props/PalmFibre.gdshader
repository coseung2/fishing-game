// renderer: forward_plus
shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
// UV.x crosses a folded palm lobe, UV.y follows it down the pitch. Fine
// plicate folds die out beyond their screen-space footprint instead of moiré.
uniform vec4 sun_dried : source_color = vec4(.58,.49,.32,1.);
uniform vec4 inner_fibre : source_color = vec4(.32,.29,.18,1.);
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
    if ((CAMERA_VISIBLE_LAYERS & 4u)==0u && wp.y < -.02) discard;
    vec2 p=UV;
    float strand=p.x*27.+.30*sin(p.y*11.+wp.x*.7)+.11*sin(p.y*23.+wp.z*.72);
    float wave=sin(6.283185*strand);
    float mask=1.-smoothstep(.13,.67,fwidth(strand));
    float ridges=wave*mask;
    float mottled=.5+.23*sin(wp.x*7.12+wp.z*4.83)+.18*sin(wp.z*.2+wp.y*12.13);
    float dry=clamp(.60+.55*mottled+.11*ridges-.12*smoothstep(.86,1.,fract(p.y)),.15,1.);
    ALBEDO=mix(inner_fibre.rgb,sun_dried.rgb,dry)*(.92+.07*ridges);
    NORMAL_MAP=normalize(vec3(.127*cos(6.283185*strand)*mask,.014*sin(p.y*17.)*mask,1.))*.5+.5;
    NORMAL_MAP_DEPTH=.8;
    ROUGHNESS=clamp(.83+.075*(1.-dry)+.025*ridges,.76,.97);
    AO=.91+.07*dry;
    SPECULAR=.20;
}
