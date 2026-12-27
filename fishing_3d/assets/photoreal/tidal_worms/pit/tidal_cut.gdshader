shader_type spatial;
render_mode cull_back, depth_prepass_alpha;
#include "res://assets/photoreal/tidal_worms/ground/TidalMudSkin.gdshaderinc"
uniform sampler2D fields : filter_linear_mipmap, repeat_disable;
uniform sampler2D encoded_normals : filter_linear_mipmap, repeat_disable;
uniform vec2 tile_origin = vec2(0.);
uniform bool is_cut = true;
uniform bool view_relief = true;
const float SPAN = .56;
const float MAXD = .151;
instance uniform float fit_lift=.0064;
varying float carrier_y;
varying float height_scale;
varying vec3 ex; varying vec3 ey; varying vec3 ez;
varying vec3 w_ax; varying vec3 w_ay; varying vec3 w_az;
varying vec2 hit_uv; varying float hit_y; varying float hit_lod; varying float gloss_k;
void vertex() {
 float inside=(1.-smoothstep(.142,.180,abs(VERTEX.x)))*(1.-smoothstep(.207,.248,abs(VERTEX.z)));
 inside*=1.-smoothstep(.195,.230,length(VERTEX.xz));
 VERTEX.y+=(is_cut?fit_lift:0.)*inside;carrier_y=VERTEX.y;
 height_scale=length(MODEL_MATRIX[1].xyz)/max(.001,length(MODEL_MATRIX[0].xyz));
 ex=normalize(MODELVIEW_MATRIX[0].xyz); ey=normalize(MODELVIEW_MATRIX[1].xyz); ez=normalize(MODELVIEW_MATRIX[2].xyz);
 w_ax=normalize(MODEL_MATRIX[0].xyz); w_ay=normalize(MODEL_MATRIX[1].xyz); w_az=normalize(MODEL_MATRIX[2].xyz);
}
#include "pit_intersect.gdshaderinc"

void fragment(){
 vec2 px=dFdx(UV)*512.; vec2 py=dFdy(UV)*512.;
 float lv=clamp(log2(max(1.,max(length(px),length(py)))),0.,5.);
 vec4 edge=dat(UV,lv);
 if(edge.a<=.014) discard;
 vec3 local_v=normalize(vec3(dot(VIEW,ex),dot(VIEW,ey),dot(VIEW,ez)));
 vec2 hit=UV;
 float y=hgt(UV,0.);
 vec2 dir=-local_v.xz/max(local_v.y,.05234)/SPAN;
 vec2 mouth=UV+dir*carrier_y;
 if(is_cut && view_relief && hgt(mouth,0.)<-.0004){
  // Intersect observer ray with signed relief beneath the OPAQUE carrier. We do NOT write virtual DEPTH.
  y=-first_contact(mouth,dir); hit=mouth+dir*(-y);
 }
 hit_uv=hit;hit_y=y;hit_lod=lv;
 vec4 m=dat(hit,lv);
 float nlv=min(lv+1.25,5.);
 if(hit_y>=-.0004)nlv=lv;
 vec3 enc=textureLod(encoded_normals,atlas(hit,nlv),nlv).rgb*2.-1.;
 vec3 n=normalize(vec3(enc.x,enc.z,-enc.y));
 vec2 local_xz=(hit-.5)*SPAN;
 vec3 local_hit=vec3(local_xz.x,y,local_xz.y);
 vec3 wp=(MODEL_MATRIX*vec4(local_hit,1.0)).xyz;
 float fold_gain=is_cut?1.0:1.25;
 vec3 wn=normalize(n.x*w_ax*height_scale*fold_gain+n.y*w_ay+n.z*w_az*height_scale*fold_gain);
 vec3 pert; float steep;
 vec3 gcol=skin_ground_mud(wp,wn,pert,steep);
 // Inner cut face 0.56; outer ground skin 0.85. The filled mound fades its skin
 // back into the surrounding mud across the outer 5-10 cm.
 float surface=smoothstep(-0.012,0.001,y);
 float fac=mix(0.56,0.85,surface);
 if(!is_cut){
  // The filled mesh spans x +-0.1985, z +-0.2698; blend its outer 10 cm from
  // the skin colour back into raw surrounding ground.
  vec2 to_edge=vec2(0.1985-abs(local_xz.x),0.2698-abs(local_xz.y));
  float rim_blend=1.0-smoothstep(0.0,0.10,min(to_edge.x,to_edge.y));
  fac=mix(fac,1.0,rim_blend);
 }
 ALBEDO=skin_tint(gcol,fac);
 EMISSION=skin_sky_emission(ALBEDO,steep);
 vec3 wn_final=normalize(wn+pert*(is_cut?0.85:0.60));
 NORMAL=normalize((VIEW_MATRIX*vec4(wn_final,0.0)).xyz);
 // Matte scan mud; gloss only on the lower freshly cut wall where water gathers.
 float deep=smoothstep(0.030,0.130,-y);
 float gloss=is_cut?deep:0.0;
 gloss_k=gloss;
 ROUGHNESS=clamp(mix(0.70,0.36,gloss)+(m.g-0.5)*0.08,0.34,0.92);
 METALLIC=0.; SPECULAR=mix(0.12,0.22,gloss);
 AO=1.-0.25*gloss;
 ALPHA=smoothstep(.015,.985,edge.a);
}
// Cavity occlusion: the near rim blocks the low sun inside the cut, so the far
// wall reads as a dark hole rather than a sunlit boulder. Direct light only;
// the sky-fill emission above still matches the surrounding ground.
void light(){
 vec3 lv=normalize(vec3(dot(LIGHT,ex),dot(LIGHT,ey),dot(LIGHT,ez)));
 float vis=1.;
 if(is_cut && LIGHT_IS_DIRECTIONAL && hit_y<-.001 && lv.y>.003){
  float dx=length(lv.xz);
  float reach=min(.33/max(dx,.02),(-hit_y+.033)/max(lv.y,.005));
  float horizon=0.;
  for(int k=1;k<=10;k++){
   float t=reach*float(k)/10.;
   float delta=hgt(hit_uv+lv.xz*t/SPAN,hit_lod)-(hit_y+lv.y*t);
   if(delta>.0016){horizon=max(horizon,smoothstep(.0016,.018,delta));}
  }
  vis=1.-0.78*horizon;
 }
 float nl=max(dot(NORMAL,LIGHT),0.);
 vec3 L=LIGHT_COLOR*ATTENUATION*vis;
 DIFFUSE_LIGHT+=L*nl/PI;
 if(gloss_k>0.02 && nl>0.0001){
  vec3 H=normalize(VIEW+LIGHT);
  float nv=max(.004,dot(NORMAL,VIEW));
  float nh=max(0.,dot(NORMAL,H));
  float vh=max(0.,dot(VIEW,H));
  float a=max(.06,ROUGHNESS*ROUGHNESS), a2=a*a;
  float dist=a2/(PI*pow(max(.003,nh*nh*(a2-1.)+1.),2.));
  float sv=nl*sqrt(nv*nv*(1.-a2)+a2), sl=nv*sqrt(nl*nl*(1.-a2)+a2);
  float fres=.028+.972*pow(1.-vh,5.);
  SPECULAR_LIGHT+=L*nl*(dist*.5/max(.002,sv+sl))*fres*gloss_k*0.45;
 }
}
