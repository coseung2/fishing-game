shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
global uniform float rain_wet;
#include "res://maps/Wind.gdshaderinc"
uniform vec4 ranges=vec4(-1.,1.,12.,1.5);
uniform vec3 dark_leaf:source_color=vec3(.10,.18,.045);
uniform vec3 light_leaf:source_color=vec3(.23,.32,.09);
uniform vec3 tint_a:source_color=vec3(1.);
uniform vec3 tint_b:source_color=vec3(1.);
uniform bool mirror_only=false;
uniform sampler2D leaf_scan:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
varying flat vec2 own;
varying vec3 sky_up;
float rnd(vec2 p){return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
void vertex(){
 vec3 root=MODEL_MATRIX[3].xyz;
 own=vec2(rnd(floor(root.xz*7.)),rnd(floor(root.zx*5.)+3.7));
 float d=distance(root,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
 float come=ranges.x<0.?1.:smoothstep(ranges.x-ranges.y,ranges.x+ranges.y,d);
 float gone=ranges.z<0.?0.:smoothstep(ranges.z-ranges.w,ranges.z+ranges.w,d);
 sky_up=(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz;
 if((mirror_only && CAMERA_POSITION_WORLD.y>=0.)||COLOR.b>=come||COLOR.b<gone){VERTEX=vec3(0.);}
 else{
  float tall=length(MODEL_MATRIX[1].xyz);
  vec3 at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
  float u=clamp(VERTEX.y,0.,1.);
  vec2 sway=wind_sway(root,tall,TIME,9.2)*min(tall*.075,1.45)*u*u;
  vec3 shift=vec3(sway.x,-dot(sway,sway)*.12,sway.y);
  float bough=wind_bough(root+vec3(0.,tall*.7,0.),COLOR.b,root,TIME)*.018;
  float g=wind_gust(at,TIME);
  float phase=dot(at,vec3(.9,1.3,.7))+COLOR.b*6.283;
  float flex=sin(TIME*(5.+5.*fract(COLOR.b*7.31))+phase*5.)*.006*gust*(.25+1.2*g)*COLOR.a*UV.y;
  shift+=vec3(flex,bough+flex,0.);
  VERTEX+=inverse(mat3(MODEL_MATRIX))*shift;
 }
}
void fragment(){
 float open=COLOR.r;
 float tissue=COLOR.a;
 vec3 base=mix(dark_leaf,light_leaf,smoothstep(.05,.92,COLOR.b*.78+own.x*.22));
 base*=mix(tint_a,tint_b,own.x)*mix(.76,1.16,own.y);
 vec3 scan=texture(leaf_scan, UV*vec2(1.4,1.7)+own*3.).rgb;
 float lum=dot(scan,vec3(.3,.55,.15));
 base*=mix(.74,1.13,smoothstep(.05,.60,lum));
 float midrib=(1.-smoothstep(.015,.060,abs(UV.x-.5)))*smoothstep(.04,.20,UV.y)*(1.-smoothstep(.82,.98,UV.y));
 float minor=(.5+.5*sin(36.*UV.y+14.*abs(UV.x-.5)))*smoothstep(.4,.9,UV.y);
 base*=1.+midrib*.13+minor*.035;
 
 NORMAL=normalize(mix(NORMAL,sky_up,.09*(1.-smoothstep(-.5,.35,dot(NORMAL,sky_up)))*tissue));
 base*=mix(.55,1.,smoothstep(.12,.82,open))*mix(1.,.77,rain_wet);
 vec3 bark=vec3(.052,.044,.026)*mix(.7,1.15,own.x);
 ALBEDO=mix(bark,base,tissue);
 BACKLIGHT=base*tissue*vec3(.55,.75,.32)*mix(.35,.66,open);
 ROUGHNESS=mix(.88,mix(.74,.44,rain_wet),tissue);
 SPECULAR=tissue*mix(.13,.26,rain_wet)*open;
 AO=mix(.46,open,tissue);AO_LIGHT_AFFECT=.20;
}
