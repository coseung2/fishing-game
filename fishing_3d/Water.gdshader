shader_type spatial;
render_mode unshaded;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
uniform sampler2D surface:filter_linear,repeat_disable;
uniform vec4 basin : source_color=vec4(.055,.135,.135,1.);
uniform bool detail=true;
uniform vec4 ring=vec4(0.,0.,5.,0.);
uniform vec4 older=vec4(0.,0.,5.,0.);
uniform vec4 trail=vec4(0.);
float wave(vec4 event_data,vec2 pos){
 if(event_data.z>=3.) return 0.;
 float r=length(pos-event_data.xy)-event_data.z*1.23;
 return event_data.w*sin(r*21.)*exp(-abs(r)*3.)*(1.-smoothstep(0.,3.,event_data.z));
}
float wake(vec2 pos){
 float speed=length(trail.zw);
 if(speed<.05) return 0.;
 vec2 axis=trail.zw/speed;
 vec2 offset=pos-trail.xy;
 float back=-dot(offset,axis);
 float side=abs(dot(offset,vec2(axis.y,-axis.x)));
 float ridge=side-.34*back;
 float fade=smoothstep(0.,.16,back)*(1.-smoothstep(.3,2.3,back));
 return fade*smoothstep(.05,1.4,speed)*exp(-abs(ridge)*8.)*cos(ridge*25.);
}
void fragment(){
 vec3 d=normalize(wp-CAMERA_POSITION_WORLD);
 vec2 p=wp.xz*vec2(1.7,5.8);float t=TIME*.36;
 float f=n(p+t)-.5;float g=n(p*2.37-t*1.5)-.5;float l=n(p*.36+vec2(t*.76,-t))-.5;
 float ripple=wave(ring,wp.xz);
 if(detail) ripple+=wave(older,wp.xz)+wake(wp.xz);
 vec2 uv=vec2(SCREEN_UV.x,1.-SCREEN_UV.y)+vec2(g*.009,.043*(f+.55*g+.7*l+.59*ripple))*smoothstep(.0,.16,-d.y);
 vec3 refl=texture(surface,clamp(uv,vec2(.002),vec2(.998))).rgb;
 float fres=pow(1.-abs(d.y),3.);
 ALPHA=.78+.21*fres;
 ALBEDO=mix(basin.rgb,refl*vec3(.83,.91,.92),.38+.53*fres)+.028*(f+l+g)+.073*ripple;
 if(detail){
  float far_water=smoothstep(18.,65.,distance(wp,CAMERA_POSITION_WORLD));
  float mist=far_water*(1.-smoothstep(.04,.22,abs(d.y)))*(.135+.09*l);
  ALBEDO=mix(ALBEDO,vec3(.58,.69,.73),mist);
  float glimmer=smoothstep(.47,.72,f+.66*g+.35*l)*(.15+.85*max(0.,-d.x));
  ALBEDO+=vec3(1.,.88,.65)*glimmer*.26*(1.-far_water);
 }
}
