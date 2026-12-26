shader_type spatial;
// renderer: forward_plus
// Bark, branching and each closed blade supply the silhouette, never a sprite.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://maps/Wind.gdshaderinc"
global uniform float rain_wet;
uniform sampler2D base_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform int tissue = 0; // 0: bark; 1: leaf; 2: palm stem; 3: fine palm rachis.
uniform int bark_kind = 0; // 0 upland; 1 flood tree; 2 pale kapok; 3 palm
uniform vec4 bands=vec4(-1.0,1.0,-1.0,1.0);
uniform float tree_height=12.0;
uniform bool solid_shadow=false;
varying flat vec2 fade;
varying flat float variation;
varying vec3 wp;
varying float stem_height;
void vertex(){
 vec3 o=MODEL_MATRIX[3].xyz;
 if(tissue==1){
  float zcode=round(COLOR.b*255.0)*256.0+round(COLOR.a*255.0);
  vec3 delta=vec3(UV2.xy,zcode/65534.0*2.0-1.0);
  vec3 sc=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
  // Keep this organ's attachment, but do not scale the physical leaf length,
  // width or thickness with the tree's taller/nonuniform placement.
  VERTEX+=delta*(1.0/max(sc,vec3(.05))-1.0);
 }
 float d=distance(o,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
 fade=vec2(bands.x<0.0?1.0:smoothstep(bands.x-bands.y,bands.x+bands.y,d),bands.z<0.0?0.0:smoothstep(bands.z-bands.w,bands.z+bands.w,d));
 variation=INSTANCE_CUSTOM.r;stem_height=VERTEX.y;
 wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 if(fade.x<=0.0||fade.y>=1.0){VERTEX=vec3(0.0);}
 else if(tissue==1||tissue==3) {
  // Spatial wind is continuous between branch and leaves. Small displacements
  // keep rooted joins intact. Rigid lower trunks, buttresses and blockers do not sway.
  vec2 w=wind_sway(wp,max(tree_height,3.0),TIME,12.0);
  float flutter=(tissue==1?.028:.009)*smoothstep(.2,4.0,wp.y);
  VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(w.x,0.,w.y)*flutter;
 }
}
void fragment(){
 if(fade.x<1.0||fade.y>0.0){
  float pick=fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
  if(pick>=fade.x||pick<fade.y)discard;
 }
 vec3 alb=texture(base_map,UV).rgb;vec3 pack=texture(normal_map,UV).rgb;
 vec2 slope=pack.rg*2.0-1.0;NORMAL_MAP=vec3(pack.rg,sqrt(max(0.,1.-dot(slope,slope)))*.5+.5);
 float rain=clamp(rain_wet,0.,1.);
 if(tissue==1){
  float g=COLOR.g;vec3 pigment=vec3(COLOR.r,g,g*(.35+.11*variation));
  ALBEDO=pigment*clamp(alb*1.72,vec3(.63),vec3(1.22))*(.93+.13*variation)*(1.-.10*rain);
  NORMAL_MAP_DEPTH=.37;ROUGHNESS=clamp(pack.b-.09*rain,.58,.94);SPECULAR=.085;BACKLIGHT=ALBEDO*.13;
 } else {
  vec3 arm=texture(arm_map,UV).rgb;float lum=dot(alb,vec3(.2126,.7152,.0722));
  vec3 tint=bark_kind==2?mix(vec3(lum*1.11,lum*1.11,lum*1.01),alb,.20):bark_kind==3?mix(vec3(lum*1.06,lum*1.08,lum*.99),alb,.43):alb*vec3(.88,.86,.77);
  // Current wet foot near y=0 versus a soft, broken remnant of a higher last
  // flood. Only igapó stems get it; no uniformly black band along upland trees.
  float wet=bark_kind==1?(1.-smoothstep(-.13,.84,wp.y+sin(wp.x*.64+wp.z*1.21)*.18)):0.;
  float old=bark_kind==1?(1.-smoothstep(1.15,2.55,wp.y+sin(wp.z*.36+variation*5.)*.51))*(.10+.08*sin(wp.x*2.13+wp.y)):0.;
  if(tissue==2){float shaft=smoothstep(8.03,8.81,stem_height);tint=mix(tint,vec3(.085,.16,.052)*(.73+.36*lum),shaft*.81);}
  if(tissue==3)tint=mix(tint,vec3(.099,.131,.044),.61);
  ALBEDO=tint*COLOR.rgb*(.91+.13*variation)*mix(1.,.62,wet)*(1.-old)*(1.-.115*rain);
  NORMAL_MAP_DEPTH=bark_kind==2?.26:bark_kind==3?.34:.58;
  ROUGHNESS=clamp(.57+.37*arm.g-.13*wet-.11*rain,.43,.98);AO=mix(1.,arm.r,.52);SPECULAR=.115;
 }
}
