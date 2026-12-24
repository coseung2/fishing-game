shader_type spatial;
render_mode cull_back;
global uniform float rain_wet;
uniform sampler2D earth : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool stone_only=false;
varying vec3 wp;
varying vec3 wn;
float hash2(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash2(i),hash2(i+vec2(1.,0.)),f.x),mix(hash2(i+vec2(0.,1.)),hash2(i+1.),f.x),f.y);}
vec3 tri(sampler2D tex,float scale,vec3 w){return texture(tex,wp.zy*scale).rgb*w.x+texture(tex,wp.xz*scale).rgb*w.y+texture(tex,wp.xy*scale).rgb*w.z;}
// Decode and blend detail as world-space perturbations, avoiding absent
// tangent arrays in RockKit meshes and stretched slope normal projection.
vec3 bump(sampler2D tex,float sc,vec3 w){
    vec2 x=texture(tex,wp.zy*sc).rg*2.-1.;
    vec2 y=texture(tex,wp.xz*sc).rg*2.-1.;
    vec2 z=texture(tex,wp.xy*sc).rg*2.-1.;
    vec3 delta=vec3(0.,x.y,x.x)*w.x+vec3(y.x,0.,y.y)*w.y+vec3(z.x,z.y,0.)*w.z;
    return delta-wn*dot(wn,delta);
}
float path_at(vec2 p){vec2 a=vec2(30.,-12.),b=vec2(36.,-21.);vec2 d=b-a;return length(p-a-d*clamp(dot(p-a,d)/dot(d,d),0.,1.));}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);}
void fragment(){
    if(CAMERA_POSITION_WORLD.y<-.015&&wp.y<-.001) discard;
    float radius=length(wp.xz-vec2(34.,-18.));
    float n0=noise2(wp.xz*.83),n1=noise2(wp.xz*4.3+12.);
    if(!stone_only && radius>7.8+(n0-.5)*.6) discard;
    vec3 w=pow(abs(normalize(wn)),vec3(5.));w/=max(.001,w.x+w.y+w.z);
    float rock=stone_only?1.:smoothstep(.20,.7,1.-abs(wn.y)+(n0-.42)*.4);
    float path=(1.-smoothstep(.8,1.45,path_at(wp.xz)+(n0-.5)*.30))*(1.-rock);
    if(stone_only)path=0.;
    vec3 earth_c=tri(earth,.64,w)*mix(vec3(.64,.70,.50),vec3(.98,.97,.80),n0);
    vec3 stone_c=tri(stone,.86,w)*mix(vec3(.70,.76,.70),vec3(1.02,.98,.90),n1);
    vec3 gravel_c=tri(gravel,1.0,w)*vec3(.75,.71,.63);
    vec3 c=mix(mix(earth_c,gravel_c,path),stone_c,rock);
    vec3 arm=mix(mix(tri(earth_arm,.64,w),tri(gravel_arm,1.0,w),path),tri(stone_arm,.86,w),rock);
    vec3 n=mix(mix(bump(earth_n,.64,w),bump(gravel_n,1.0,w),path),bump(stone_n,.86,w),rock);
    float wet=max(rain_wet*.75,1.-smoothstep(.02,.29+(n1-.5)*.10,wp.y));
    float algae=(1.-smoothstep(.05,.42,wp.y))*smoothstep(.40,.8,n0)*rock;
    ALBEDO=c*mix(vec3(1.),vec3(.56,.59,.55),wet)*mix(vec3(1.),vec3(.71,.83,.61),algae);
    NORMAL=normalize((VIEW_MATRIX*vec4(normalize(wn+n*mix(.65,.37,wet)),0.)).xyz);
    AO=arm.r;AO_LIGHT_AFFECT=.22;
    ROUGHNESS=mix(clamp(arm.g,.63,.98),.48,wet); SPECULAR=mix(.06,.18,wet);
}
