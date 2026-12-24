shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
uniform vec3 anchor;
uniform vec4 pigment:source_color=vec4(.3,.03,.02,1.);
uniform float scan_mix=0.;
uniform sampler2D detail_albedo:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D detail_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D detail_arm:filter_linear_mipmap_anisotropic,repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz-anchor;wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);}
float hs(vec3 p){p=fract(p*.3183099+.1)*17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float ns(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(mix(hs(i),hs(i+vec3(1,0,0)),f.x),mix(hs(i+vec3(0,1,0)),hs(i+vec3(1,1,0)),f.x),f.y),mix(mix(hs(i+vec3(0,0,1)),hs(i+vec3(1,0,1)),f.x),mix(hs(i+vec3(0,1,1)),hs(i+vec3(1,1,1)),f.x),f.y),f.z);}
float fb(vec3 p){return ns(p)*.61+ns(p*2.07+7.)*.27+ns(p*4.19+13.)*.12;}
vec3 tri(sampler2D t,vec3 p,vec3 w){return texture(t,p.zy).rgb*w.x+texture(t,p.xz).rgb*w.y+texture(t,p.xy).rgb*w.z;}
void fragment(){
 vec3 n=normalize(wn);vec3 w=pow(abs(n),vec3(4.));w/=max(dot(w,vec3(1.)),.0001);
 float grain=fb(wp*6.3),large=fb(wp*.69+3.1);
 float vertical=1.-smoothstep(.55,.93,abs(n.y));
 vec3 c=pigment.rgb*mix(.88,1.12,large);float rough=.64;
 if(scan_mix>.01){vec3 q=wp*.48;vec3 arm=tri(detail_arm,q,w);float lum=dot(tri(detail_albedo,q,w),vec3(.299,.587,.114));c*=mix(1.,mix(.82,1.13,smoothstep(.07,.52,lum)),scan_mix);rough=mix(rough,arm.g,scan_mix*.6);AO=mix(1.,arm.r,scan_mix*.55);AO_LIGHT_AFFECT=.3;
 vec3 tx=texture(detail_normal,q.zy).rgb*2.-1.;vec3 ty=texture(detail_normal,q.xz).rgb*2.-1.;vec3 tz=texture(detail_normal,q.xy).rgb*2.-1.;tx=vec3(tx.xy*.28+n.zy,abs(tx.z)*n.x);ty=vec3(ty.xy*.28+n.xz,abs(ty.z)*n.y);tz=vec3(tz.xy*.28+n.xy,abs(tz.z)*n.z);vec3 nm=normalize(tx.zyx*w.x+ty.xzy*w.y+tz.xyz*w.z);NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(nm,0.)).xyz,scan_mix));}
 float a=atan(wp.z,wp.x);float r=max(length(wp.xz),.75);float sector=a*14./6.2831853;float k=mod(floor(sector+.5),14.);float seed=hs(vec3(k,7.,anchor.x*.13));
 float delta=(fract(sector+.5)-.5)*6.2831853/14.*r;
 float drop=9.87-wp.y;float len=mix(.36,1.95,seed);float width=mix(.022,.068,seed);
 float taper=1.-smoothstep(width*.28,width,abs(delta+.019*(fb(wp*vec3(8.,2.,8.))-.5)));
 float rail_run=taper*step(0.,drop)*(1.-smoothstep(len*.38,len,drop))*smoothstep(.43,.66,seed)*vertical;
 rail_run*=.35+.65*fb(wp*vec3(14.,1.6,14.)+11.);
 // Actual concrete profile breaks just above foot and below gallery, no invented stripes.
 float seam=(1.-smoothstep(.012,.048,abs(wp.y-1.60)))*.45+(1.-smoothstep(.018,.085,abs(wp.y-9.64)))*.35;
 seam*=vertical*(.25+.75*smoothstep(.30,.70,fb(wp*vec3(3.,.7,3.)+17.)));
 float door_delta=abs(cos(a-1.84)-1.);float door_run=(1.-smoothstep(.0002,.005,door_delta))*step(0.,1.99-wp.y)*(1.-smoothstep(.20,.65,1.99-wp.y))*vertical*.25;
 float stain=max(rail_run,door_run);vec3 oxide=vec3(.16,.068,.026);
 c=mix(c,c*vec3(.65,.56,.49)+oxide*.18,stain*.61);c*=1.-seam*.23;
 c*=mix(.95,1.05,grain);rough=mix(rough,.88,clamp(stain*.52+seam*.4,0.,1.));
 ALBEDO=c;ROUGHNESS=clamp(rough,.43,.89);METALLIC=0.;SPECULAR=.31;
}
