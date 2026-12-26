shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_back,specular_schlick_ggx;
uniform bool water_surface=false;
varying vec3 p;
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 float f=pow(1.-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.),4.);
 float fp=max(length(dFdx(p)),length(dFdy(p)));
 float near=1.-smoothstep(.008,.05,fp);
 float wave=sin(p.x*31.+p.z*14.)*.55+sin(p.x*19.-p.z*27.)*.45;
 if(water_surface){
  ALBEDO=mix(max(COLOR.rgb,vec3(.022)),vec3(.19,.25,.22),.30);
  NORMAL=normalize(NORMAL+vec3(sin(p.x*23.+p.z*28.)*.08,cos(p.z*31.-p.x*16.)*.08,0.)*near);
  ROUGHNESS=.17+.04*wave*near;
  ALPHA=clamp(mix(.35,.71,f)+.025*wave*near,.27,.80);
 }else{
  ALBEDO=mix(vec3(.52,.60,.59),max(COLOR.rgb,vec3(.04)),.28);
  ROUGHNESS=.19;
  ALPHA=mix(.17,.68,f);
 }
 SPECULAR=.78;
 METALLIC=0.;
}
