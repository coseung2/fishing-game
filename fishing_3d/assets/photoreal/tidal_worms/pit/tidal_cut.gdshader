shader_type spatial;
render_mode cull_back, depth_prepass_alpha;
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
varying vec3 ex; varying vec3 ey; varying vec3 ez;
varying vec2 hit_uv; varying float hit_y; varying float hit_lod;
void vertex() {
 ex=normalize(MODELVIEW_MATRIX[0].xyz); ey=normalize(MODELVIEW_MATRIX[1].xyz); ez=normalize(MODELVIEW_MATRIX[2].xyz);
}
vec2 atlas(vec2 p, float lv) {
 float guard=(1.+.75*exp2(lv))/512.;
 return tile_origin+clamp(p,vec2(guard),vec2(1.-guard))*.5;
}
vec4 dat(vec2 p, float lv){return textureLod(fields,atlas(p,lv),lv);}
float hgt(vec2 p,float lv){return (dat(p,lv).r*255.-192.)*(.2/255.);}
// Conservative 8x8 cell hierarchy over the quantised bilinear height field.
// A simple fixed number of layers can jump across thin, slumped walls at grazing views.
float next_axis(float p, float v, float t, float cell_size) {
 if (abs(v)<0.00001) return MAXD+1.0;
 float at=p+v*t;
 float cell=floor((at+sign(v)*0.0005)/cell_size);
 return ((cell+(v>0.0?1.0:0.0))*cell_size-p)/v;
}
float field0(vec2 p){return (textureLod(fields,tile_origin+clamp((p+.5)/512.,vec2(.001),vec2(.999))*.5,0.).r*255.-192.)*(.2/255.);}
float first_contact(vec2 uv, vec2 dir){
 vec2 p=uv*512.-.5;vec2 vel=dir*512.;float t=0.;
 for(int j=0;j<144;j++){
  vec2 now=p+vel*t;
  ivec2 cell=clamp(ivec2(floor((now+sign(vel)*.0005)/8.)),ivec2(0),ivec2(63));
  float bound=(texelFetch(encoded_normals,ivec2(tile_origin*1024.)+cell*8+ivec2(4),0).a*255.-192.)*(.2/255.);
  float end=min(MAXD,min(next_axis(p.x,vel.x,t,8.),next_axis(p.y,vel.y,t,8.)));
  if(-end<=bound+.000001){
   float s=t;
   for(int k=0;k<19;k++){
    float e=min(end,min(next_axis(p.x,vel.x,s,1.),next_axis(p.y,vel.y,s,1.)));
    if(e<=s){s+=0.0000008;if(s>=end) break;continue;}
    float g0=field0(p+vel*s)+s;
    if(g0>=0.)return s;
    float mid=.5*(s+e);
    float gm=field0(p+vel*mid)+mid;float g1=field0(p+vel*e)+e;
    // Bilinear texture along a straight ray is a quadratic in each texel cell.
    float qa=2.*(g1+g0-2.*gm);float qb=g1-g0-qa;
    float peak=(qa<-.00000001)?clamp(-qb/(2.*qa),0.,1.):1.;
    float top=(qa*peak+qb)*peak+g0;
    if(top>=0. || g1>=0.){
     float lo=0.;float hi=(top>=0.)?peak:1.;
     for(int b=0;b<11;b++){float h=.5*(lo+hi);if((qa*h+qb)*h+g0>=0.){hi=h;}else{lo=h;}}
     return mix(s,e,.5*(lo+hi));
    }
    s=e;
    if(s>=end-.00000008)break;
   }
  }
  t=end;
  if(t>=MAXD-.00000008)break;
 }
 return MAXD;
}


void fragment(){
 vec2 px=dFdx(UV)*512.; vec2 py=dFdy(UV)*512.;
 float lv=clamp(log2(max(1.,max(length(px),length(py)))),0.,5.);
 vec4 edge=dat(UV,lv);
 if(edge.a<=.014) discard;
 vec3 local_v=normalize(vec3(dot(VIEW,ex),dot(VIEW,ey),dot(VIEW,ez)));
 vec2 hit=UV;
 float y=hgt(UV,0.);
 if(is_cut && view_relief && y<-.0004){
  // Intersect observer ray with signed relief beneath the OPAQUE carrier. We do NOT write virtual DEPTH.
  vec2 dir=-local_v.xz/max(local_v.y,.05234)/SPAN;
  y=-first_contact(UV,dir); hit=UV+dir*(-y);
 }
 hit_uv=hit;hit_y=y;hit_lod=lv;
 vec4 m=dat(hit,lv);
 // Ray-marched wall/floor texels magnify the grain-amplified normal map into
 // hatch marks; sample those normals slightly filtered, keep the carrier sharp.
 float nlv=min(lv+2.,5.);
 if(hit_y>=-.0004)nlv=lv;
 vec3 enc=textureLod(encoded_normals,atlas(hit,nlv),nlv).rgb*2.-1.;
 vec3 n=normalize(vec3(enc.x,enc.z,-enc.y));
 // Re-normalized material slopes in chart space are used ONCE; no double counting the rim mesh.
 NORMAL=normalize(n.x*ex+n.y*ey+n.z*ez);
 float reduct=m.b;float deep=smoothstep(.015,.145,-y);
 vec3 skin=substrate_linear*vec3(1.05,1.0,.95);
 vec3 inner=substrate_linear*vec3(.72,.70,.68);
 ALBEDO=mix(substrate_linear,mix(skin,inner,reduct),contrast)*(1.0-.30*deep);
 ROUGHNESS=clamp(0.40+(m.g-.50)*.16+(.60-wetness)*.04-.10*deep,.34,.44);
 EMISSION=ALBEDO*wet_sky*1.35;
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
  vis=1.-.86*horizon;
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

