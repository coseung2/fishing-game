shader_type spatial;
render_mode cull_back, depth_prepass_alpha;
uniform sampler2D pigment_rgb : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D fields : filter_linear_mipmap, repeat_disable;
uniform sampler2D encoded_normals : filter_linear_mipmap, repeat_disable;
uniform vec2 tile_origin = vec2(0.);
uniform bool is_cut = true;
uniform bool view_relief = true;
uniform bool cavity_shadow = true;
// Intentional linear RGB without source_color: set exactly the LOCAL wet-mud base, not UI sRGB.
uniform vec3 substrate_linear = vec3(.027,.025,.023);
uniform float contrast : hint_range(0.,1.) = 1.;
uniform float wetness : hint_range(0.,1.) = .6;
// Wet dielectric glint from the sun; kept separate from engine sky reflection so
// the mud stays grey-brown by day while low sun still glints on wet slopes at dusk.
uniform float wet_glint : hint_range(0., 2.) = .05;
// Cool sky fill shared with the wet mud at dusk; nearly zero in daylight.
uniform vec3 wet_sky = vec3(0.0);
const float SPAN = .56;
const float MAXD = .151;
instance uniform float fit_lift=.0064;
varying float carrier_y;
varying float height_scale;
varying vec3 ex; varying vec3 ey; varying vec3 ez;
varying vec2 hit_uv; varying float hit_y; varying float hit_lod;
void vertex() {
 float inside=(1.-smoothstep(.142,.180,abs(VERTEX.x)))*(1.-smoothstep(.207,.248,abs(VERTEX.z)));
 inside*=1.-smoothstep(.195,.230,length(VERTEX.xz));
 VERTEX.y+=(is_cut?fit_lift:0.)*inside;carrier_y=VERTEX.y;
 height_scale=length(MODEL_MATRIX[1].xyz)/max(.001,length(MODEL_MATRIX[0].xyz));
 ex=normalize(MODELVIEW_MATRIX[0].xyz); ey=normalize(MODELVIEW_MATRIX[1].xyz); ez=normalize(MODELVIEW_MATRIX[2].xyz);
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
 // Ray-marched wall/floor texels magnify the grain-amplified normal map into
 // hatch marks; sample those normals slightly filtered, keep the carrier sharp.
 float nlv=min(lv+1.25,5.);
 if(hit_y>=-.0004)nlv=lv;
 vec3 enc=textureLod(encoded_normals,atlas(hit,nlv),nlv).rgb*2.-1.;
 vec3 n=normalize(vec3(enc.x,enc.z,-enc.y));
 // Re-normalized material slopes in chart space are used ONCE; no double counting the rim mesh.
 NORMAL=normalize(n.x*ex*height_scale+n.y*ey+n.z*ez*height_scale);
 float reduct=m.b;float deep=smoothstep(.015,.145,-y);
 // Absolute authored pigment (sRGB texture decoded to linear); preserve the game's substrate tuning.
 vec3 measured=textureLod(pigment_rgb,atlas(hit,lv),lv).rgb;
 // Local integration gain: the delivered R2 albedo under the game's Forward+
 // sun/ambient reads above the agreed luminance ratio, so darken only the
 // rendered albedo; the authored substrate_linear uniform value stays .027/.025/.023.
 vec3 tuned0=measured*(substrate_linear/vec3(.027,.025,.023));
 vec3 tuned=tuned0*0.67;
 ALBEDO=mix(substrate_linear*0.67,tuned,contrast)*(1.0-.30*deep);
 ROUGHNESS=clamp(0.40+(m.g-.50)*.16+(.60-wetness)*.04-.10*deep,.34,.44);
 // External wet sky may modulate reflected tint; neither mud nor puddle is self-lit.
 ALBEDO*=vec3(1.0)+clamp(wet_sky,vec3(0.),vec3(.45))*.10;
 METALLIC=0.; SPECULAR=.05;
 AO=1.-.32*deep; AO_LIGHT_AFFECT=0.; ALPHA=smoothstep(.015,.985,edge.a);
}
void light(){
 vec3 lv=normalize(vec3(dot(LIGHT,ex),dot(LIGHT,ey),dot(LIGHT,ez)));
 float vis=1.;
 if(is_cut && cavity_shadow && LIGHT_IS_DIRECTIONAL && hit_y<-.001 && lv.y>.003){
  float dx=length(lv.xz);
  float reach=min(.33/max(dx,.02),(-hit_y+.033)/max(lv.y,.005));
  float horizon=0.;
  for(int k=1;k<=10;k++){
   float t=reach*float(k)/10.;
   float delta=hgt(hit_uv+lv.xz*t/SPAN,hit_lod)-(hit_y+lv.y*t);
   if(delta>.0016){horizon=max(horizon,smoothstep(.0016,.018,delta));}
  }
  vis=1.-.60*horizon;
 }
 float nl=max(dot(NORMAL,LIGHT),0.);
 vec3 L=LIGHT_COLOR*ATTENUATION*vis;
 DIFFUSE_LIGHT+=L*nl/PI;
 // Smith GGX wet dielectric. Godot supplies light color incl. PI, not attenuation twice.
 if(nl>.0001){
  vec3 H=normalize(VIEW+LIGHT);float nv=max(.004,dot(NORMAL,VIEW));
  float nh=max(0.,dot(NORMAL,H));float vh=max(0.,dot(VIEW,H));
  float a=max(.06,ROUGHNESS*ROUGHNESS),a2=a*a;
  float dist=a2/(PI*pow(max(.003,nh*nh*(a2-1.)+1.),2.));
  float sv=nl*sqrt(nv*nv*(1.-a2)+a2),sl=nv*sqrt(nl*nl*(1.-a2)+a2);
  float fres=.028+(.972)*pow(1.-vh,5.);
  SPECULAR_LIGHT+=L*nl*(dist*.5/max(.002,sv+sl))*fres*wet_glint;
 }
}

