shader_type sky;
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
void sky(){
 float y=max(EYEDIR.y,0.);vec2 p=EYEDIR.xz*vec2(1.9,3.)/(y+.11);float a=.54;float v=0.;
 for(int i=0;i<5;i++){v+=n(p)*a;p=mat2(vec2(1.77,1.1),vec2(-1.1,1.77))*p;a*=.49;}
 vec3 sky=mix(vec3(.78,.79,.74),vec3(.22,.4,.54),smoothstep(.01,.64,y));
 vec3 cloud=mix(vec3(.85,.83,.77),vec3(.42,.51,.57),smoothstep(.41,.84,v));
 COLOR=mix(sky,cloud,smoothstep(.28,.7,v)*smoothstep(.02,.15,y));
}
