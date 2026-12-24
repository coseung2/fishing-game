shader_type spatial;
render_mode cull_back;
global uniform float rain_wet;
uniform sampler2D soil : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_n : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_arm : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D rock : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D rock_n : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D rock_arm : filter_linear_mipmap_anisotropic,repeat_enable;
varying vec3 wp;
varying vec3 wn;
float hash2(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vnoise(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash2(i),hash2(i+vec2(1.,0.)),f.x),mix(hash2(i+vec2(0.,1.)),hash2(i+vec2(1.)),f.x),f.y);}
vec3 tri(sampler2D t, float s,vec3 w){return texture(t,wp.zy*s).rgb*w.x+texture(t,wp.xz*s).rgb*w.y+texture(t,wp.xy*s).rgb*w.z;}
vec3 bump(sampler2D t,float s,vec3 w){
    vec2 x=texture(t,wp.zy*s).rg*2.-1.,y=texture(t,wp.xz*s).rg*2.-1.,z=texture(t,wp.xy*s).rg*2.-1.;
    vec3 q=vec3(0.,x.y,x.x)*w.x+vec3(y.x,0.,y.y)*w.y+vec3(z.x,z.y,0.)*w.z;
    return q-wn*dot(wn,q);
}
void vertex(){
    wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
    if(CAMERA_POSITION_WORLD.y<-.015&&wp.y<-.001)discard;
    vec3 w=pow(abs(wn),vec3(5.));w/=max(.001,w.x+w.y+w.z);
    float broad=.57*vnoise(wp.xz*.09)+.43*vnoise(wp.xz*.22+vec2(10.,-7.));
    float fine=vnoise(wp.xz*.7+17.);
    float slope=1.-abs(wn.y);
    float bare=smoothstep(.23,.67,slope+(broad-.52)*.33);
    float canopy_gap=smoothstep(.16,.72,broad);
    vec3 litter=tri(soil,.37,w)*mix(vec3(.59,.60,.43),vec3(.82,.83,.60),fine);
    vec3 strata=tri(rock,.42,w)*mix(vec3(.72,.73,.66),vec3(.88,.83,.72),broad);
    vec3 col=mix(litter,strata,bare);
    // Match the authored map-color convention and scans in the inner join.
    vec3 old_tint=mix(pow((COLOR.rgb+.055)/1.055,vec3(2.4)),COLOR.rgb/12.92,lessThan(COLOR.rgb,vec3(.04045)));
    vec3 original=tri(soil,.38,w)*old_tint;
    col=mix(original,col,smoothstep(91.,123.,length(wp.xz)));
    // Broad green-brown ground variation in the intervals between actual
    // tree stems; foliage geometry/assembly is not this material's job.
    col*=mix(.66,1.03,canopy_gap);
    float wet=clamp(rain_wet,0.,1.);
    vec3 arm=mix(tri(soil_arm,.37,w),tri(rock_arm,.42,w),bare);
    vec3 detail=mix(bump(soil_n,.37,w),bump(rock_n,.42,w),bare);
    NORMAL=normalize((VIEW_MATRIX*vec4(normalize(wn+detail*.65),0.)).xyz);
    ALBEDO=col*mix(1.,.70,wet);
    AO=arm.r*mix(.82,1.,canopy_gap); AO_LIGHT_AFFECT=.3;
    ROUGHNESS=mix(clamp(arm.g,.71,.98),.58,wet);
    SPECULAR=mix(.035,.11,wet);
}
