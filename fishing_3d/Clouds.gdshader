shader_type sky;
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
// Per-place sky. The defaults are the Sanbit reservoir's, unchanged.
uniform vec3 horizon=vec3(.78,.79,.74);
uniform vec3 zenith=vec3(.22,.4,.54);
uniform vec3 cloud_light=vec3(.85,.83,.77);
uniform vec3 cloud_dark=vec3(.42,.51,.57);
uniform vec2 cover=vec2(.28,.7);
#include "res://maps/photoreal/SkyWeather.gdshaderinc"
void sky(){
 float y=max(EYEDIR.y,0.);vec2 p=EYEDIR.xz*vec2(1.9,3.)/(y+.11);float a=.54;float v=0.;
 for(int i=0;i<5;i++){v+=n(p)*a;p=mat2(vec2(1.77,1.1),vec2(-1.1,1.77))*p;a*=.49;}
 vec3 sky=mix(horizon,zenith,smoothstep(.01,.64,y));
 vec3 cloud=mix(cloud_light,cloud_dark,smoothstep(.41,.84,v));
 COLOR=weathered(mix(sky,cloud,smoothstep(cover.x,cover.y,v)*smoothstep(.02,.15,y))*energy,EYEDIR,AT_CUBEMAP_PASS);
}
