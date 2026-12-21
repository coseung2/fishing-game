shader_type spatial;
render_mode cull_disabled;
uniform sampler2D skin_tex:source_color,filter_linear_mipmap,repeat_disable;
#include "res://Caustics.gdshaderinc"
uniform bool aquarium=false;
uniform bool scanned=false;
uniform bool atlas=false;
varying vec2 body_uv;
uniform bool detail=true;
uniform float rows=14.;
varying vec2 tank_pos;
uniform vec4 tint : source_color=vec4(1.);
uniform vec3 profile=vec3(1.);
uniform float rate=5.;
uniform float beat=.085;
void vertex(){VERTEX*=profile;body_uv=vec2(clamp(VERTEX.x+.5,0.,1.),clamp(.5-VERTEX.y*2.,0.,1.));float tail=pow(1.-body_uv.x,2.);float fin=smoothstep(.32,.49,abs(UV.y-.5));VERTEX.z+=beat*(tail*sin(TIME*rate+body_uv.x*7.)+.19*fin*sin(TIME*rate*1.5));VERTEX.y+=beat*.16*tail*cos(TIME*rate);
 tank_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xy-vec2(0.,220.);
}
void fragment(){
 // The mesh already defines the silhouette. A side-view alpha cut opens its seam.
 vec4 c=scanned?vec4(pow(COLOR.rgb,vec3(.82)),1.):texture(skin_tex,UV);
 if(atlas && c.a<.21) discard;
 if(!atlas && c.a<.95){
  vec2 inner=mix(UV,vec2(.57,.5),.105);
  vec4 skin=texture(skin_tex,inner);
  vec3 base=mix(texture(skin_tex,vec2(.59,.49)).rgb,skin.rgb,smoothstep(.1,.85,skin.a));
  c.rgb=mix(base,c.rgb,smoothstep(.12,.95,c.a));
 }
 c.rgb*=tint.rgb;
 vec3 n=normalize(NORMAL);if(dot(n,VIEW)<0.)n=-n;NORMAL=n;float glint=pow(max(0.,dot(n,normalize(vec3(.18,.32,.94)))),22.);ALBEDO=c.rgb*.65;ROUGHNESS=.27;SPECULAR=.62;EMISSION=c.rgb*.47+vec3(.13,.16,.17)*glint;
 if(detail && !scanned){
  vec2 tile=body_uv*vec2(rows*2.8,rows);
  float footprint=max(fwidth(tile.x),fwidth(tile.y));
  tile.x+=.5*mod(floor(tile.y),2.);
  vec2 cell=fract(tile)-.5;
  float arc=cell.x+.85*cell.y*cell.y-.19;
  float edge=1.-smoothstep(.015,.085+footprint,abs(arc));
  float body=smoothstep(.12,.32,body_uv.x)*(1.-smoothstep(.68,.81,body_uv.x));
  body*=1.-smoothstep(.19,.34,abs(UV.y-.5));
  float visibility=body*(1.-smoothstep(.13,.48,footprint));
  float sheen=pow(max(0.,dot(n,normalize(VIEW+vec3(.34,.46,.0)))),6.);
  EMISSION+=visibility*edge*sheen*vec3(.16,.20,.19);
  ROUGHNESS-=.11*visibility*edge;
  if(aquarium) EMISSION+=water_light(tank_pos,TIME*.52)*vec3(.045,.095,.107);
 }
}
