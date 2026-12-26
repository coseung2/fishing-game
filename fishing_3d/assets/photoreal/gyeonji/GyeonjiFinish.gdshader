shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform float bend_radians = 0.0;
instance uniform vec2 bend_dir = vec2(1.0,0.0);
// This material treats COLOR as data, not paint. Static objects retain the same PBR as the flexible blank.
vec3 rotated(vec3 v,vec2 d,float sn,float cs){
 float old_d=dot(v.xz,d);
 return vec3(v.x+(cs*old_d+sn*v.y-old_d)*d.x, cs*v.y-sn*old_d, v.z+(cs*old_d+sn*v.y-old_d)*d.y);
}
void vertex(){
 float w=clamp(COLOR.g,0.0,1.0);
 float a=clamp(bend_radians,-1.15,1.15);
 if(abs(a)>0.001 && w>0.0){
  vec2 d=length(bend_dir)>0.0001 ? normalize(bend_dir):vec2(1.0,0.0);
  float t=a*w;float sn=sin(t);float cs=cos(t);
  float r=0.351/a;float dx=r*2.0*sin(t*0.5)*sin(t*0.5);
  vec3 centre=vec3(d.x*dx,0.259+r*sn,d.y*dx);
  VERTEX=centre+rotated(VERTEX-vec3(0.0,0.259+0.351*w,0.0),d,sn,cs);
  NORMAL=normalize(rotated(NORMAL,d,sn,cs));
  TANGENT=normalize(rotated(TANGENT,d,sn,cs));
  BINORMAL=normalize(rotated(BINORMAL,d,sn,cs));
 }
}
void fragment(){
 vec3 orm=texture(orm_map,UV).rgb;
 ALBEDO=texture(albedo_map,UV).rgb; NORMAL_MAP=texture(normal_map,UV).rgb; NORMAL_MAP_DEPTH=0.83;
 AO=orm.r;ROUGHNESS=orm.g;METALLIC=orm.b;
}
