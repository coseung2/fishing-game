shader_type sky;
// Numeric global buffer, not a SkyMaterial change that dirties the cubemap.
global uniform vec4 sanbit_weather_sky;
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
void sky(){
 float y=max(EYEDIR.y,0.);vec2 p=EYEDIR.xz*vec2(1.9,3.)/(y+.11);float a=.54;float v=0.;
 for(int i=0;i<5;i++){v+=n(p)*a;p=mat2(vec2(1.77,1.1),vec2(-1.1,1.77))*p;a*=.49;}
 vec3 sky=mix(vec3(.78,.79,.74),vec3(.22,.4,.54),smoothstep(.01,.64,y));
 vec3 cloud=mix(vec3(.85,.83,.77),vec3(.42,.51,.57),smoothstep(.41,.84,v));
 vec3 base=mix(sky,cloud,smoothstep(.28,.7,v)*smoothstep(.02,.15,y));
 COLOR=base;
 // Always keep the original radiance cube. The visible sky (also drawn by
 // the existing lake mirror) gets these accents without another pass.
 if(!AT_CUBEMAP_PASS && (sanbit_weather_sky.x>0. || sanbit_weather_sky.y>0.)){
  vec2 ray=EYEDIR.xz/max(length(EYEDIR.xz),.001);
  float flank=smoothstep(.53,.99,dot(ray,sanbit_weather_sky.zw));
  float ember=(1.-smoothstep(.045,.23,y))*flank;
  vec3 gold=mix(base*vec3(.84,.78,.82),vec3(.98,.56,.33),ember*.74);
  gold+=vec3(.055,.020,.006)*flank*smoothstep(.44,.79,v)*(1.-smoothstep(.12,.46,y));
  float haze=1.-smoothstep(.035,.32,y);
  vec3 cool=mix(base*vec3(.91,.97,1.02),vec3(.73,.81,.84),.19+.58*haze);
  COLOR=base+(gold-base)*sanbit_weather_sky.x+(cool-base)*sanbit_weather_sky.y;
 }
}
