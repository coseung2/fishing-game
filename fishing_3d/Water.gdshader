shader_type spatial;
render_mode unshaded;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
uniform sampler2D surface:filter_linear,repeat_disable;
uniform vec3 ring=vec3(0.,0.,10.);
void fragment(){
 vec3 d=normalize(wp-CAMERA_POSITION_WORLD);
 vec2 p=wp.xz*vec2(1.7,5.8);float t=TIME*.36;
 float f=n(p+t)-.5;float g=n(p*2.37-t*1.5)-.5;float l=n(p*.36+vec2(t*.76,-t))-.5;
 float dist=length(wp.xz-ring.xy)-ring.z*1.23;
 float ripple=sin(dist*21.)*exp(-abs(dist)*3.)*(1.-smoothstep(0.,3.,ring.z));
 vec2 uv=vec2(SCREEN_UV.x,1.-SCREEN_UV.y)+vec2(g*.009,.043*(f+.55*g+.7*l+.59*ripple))*smoothstep(.0,.16,-d.y);
 vec3 refl=texture(surface,clamp(uv,vec2(.002),vec2(.998))).rgb;
 float fres=pow(1.-abs(d.y),3.);
 ALPHA=.78+.21*fres;
 ALBEDO=mix(vec3(.055,.135,.135),refl*vec3(.83,.91,.92),.38+.53*fres)+.028*(f+l+g)+.073*ripple;
}
