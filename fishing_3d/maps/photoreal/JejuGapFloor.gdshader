shader_type spatial;
// Soil and fine sand between the Jeju column heads. World-space fbm only:
// no cell/droplet pebble pattern; real moved stones carry the gravel.
uniform vec3 sand : source_color = vec3(0.145, 0.118, 0.094);
uniform vec3 soil : source_color = vec3(0.215, 0.175, 0.132);
uniform vec3 grit : source_color = vec3(0.315, 0.29, 0.255);
varying vec3 wp;

float hash2(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash2(i),hash2(i+vec2(1.,0.)),f.x),mix(hash2(i+vec2(0.,1.)),hash2(i+vec2(1.,1.)),f.x),f.y);
}
float fbm2(vec2 p){
	float s=0.,a=.5;
	for(int k=0;k<4;k++){s+=a*noise2(p);p=p*2.03+vec2(3.1,1.7);a*=.5;}
	return s;
}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	float a=fbm2(wp.xz*1.05+vec2(3.,8.));
	float b=fbm2(wp.xz*4.6+vec2(11.,2.));
	float c=fbm2(wp.xz*17.0+vec2(5.,7.));
	float d=noise2(wp.xz*61.0);
	vec3 col=mix(sand,soil,smoothstep(.32,.68,a));
	col=mix(col,col*1.30,smoothstep(.38,.70,b)*.55);
	col=mix(col,grit,smoothstep(.60,.84,c)*smoothstep(.44,.66,d)*.50);
	col*=.82+.34*b;
	col=mix(col,vec3(.085,.079,.067)*(.78+.40*fbm2(wp.xz*7.+vec2(2.,9.))),smoothstep(.44,.70,fbm2(wp.xz*1.8+vec2(17.,4.)))*.24);
	ALBEDO=col;
	EMISSION=vec3(0.0);
	ROUGHNESS=1.0;
	SPECULAR=.02;
	float e=.012;
	float h0=fbm2(wp.xz*8.0+vec2(3.,1.))*.6+noise2(wp.xz*29.0)*.4;
	float hx=fbm2((wp.xz+vec2(e,0.))*8.0+vec2(3.,1.))*.6+noise2((wp.xz+vec2(e,0.))*29.0)*.4;
	float hz=fbm2((wp.xz+vec2(0.,e))*8.0+vec2(3.,1.))*.6+noise2((wp.xz+vec2(0.,e))*29.0)*.4;
	vec3 n=normalize(vec3(-(hx-h0)/e*.010,1.,-(hz-h0)/e*.010));
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
}
