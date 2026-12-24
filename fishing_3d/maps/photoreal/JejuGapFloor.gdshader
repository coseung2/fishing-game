shader_type spatial;
// RockKit.skin winds its faces downward: culled, this floor was never seen
// and the sunken lawn under it showed as a brown trench.
render_mode cull_disabled;
// Gap floor between Jeju column heads: black sand, basalt gravel and
// shallow pools of standing water. World-space, small scale, for the cracks.
uniform vec3 sand : source_color = vec3(0.072, 0.066, 0.058);
uniform vec3 gravel : source_color = vec3(0.115, 0.112, 0.106);
uniform vec3 pool : source_color = vec3(0.13, 0.17, 0.17);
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
// Pebble skeleton: distance to the nearest cell point and its own cell value.
vec2 pebbles(vec2 p){
	vec2 i=floor(p),f=fract(p);
	float d=1.,id=0.;
	for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
		vec2 o=vec2(float(x),float(y));
		vec2 r=o+vec2(hash2(i+o),hash2(i+o+17.3))-f;
		float len=dot(r,r);
		if(len<d){d=len;id=hash2(i+o+41.7);}
	}
	return vec2(sqrt(d),id);
}
float height_at(vec2 p){
	float sand_ripple=noise2(p*21.)*.25;
	vec2 small=pebbles(p*15.);
	float small_stone=1.-smoothstep(.22,.44,small.x);
	vec2 big=pebbles(p*7.+vec2(5.3,1.1));
	float big_stone=1.-smoothstep(.24,.48,big.x);
	return sand_ripple*.1+small_stone*.75+big_stone*.35*(.4+big.y);
}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	float broad=fbm2(wp.xz*.75+vec2(3.,11.));
	// Stones lie in drifts with bare soil between them.
	float stones_mix=smoothstep(.40,.60,broad+.25*(noise2(wp.xz*3.1)-.5));
	vec2 small=pebbles(wp.xz*15.);
	float small_stone=(1.-smoothstep(.22,.44,small.x))*stones_mix;
	vec2 big=pebbles(wp.xz*7.+vec2(5.3,1.1));
	float big_stone=(1.-smoothstep(.24,.48,big.x))*(.25+.75*stones_mix)*step(.45,big.y);
	float grit=small_stone+big_stone;
	vec3 col=sand*(.72+.5*noise2(wp.xz*63.))*(.8+.3*fbm2(wp.xz*4.5));
	vec3 stone=gravel*(.45+1.1*small.y*small.y)*(.8+.4*fbm2(wp.xz*9.));
	col=mix(col,stone,clamp(grit*1.05,0.,1.));
	// Dry straw and bare soil mottle the raised soil band between the column
	// edge and the lawn; no standing pools, so it never reads as a brown pit.
	float straw=smoothstep(.42,.68,fbm2(wp.xz*1.8+vec2(17.,4.)));
	col=mix(col,vec3(.075,.071,.063)*(.78+.42*fbm2(wp.xz*7.+vec2(2.,9.))),straw*.20);
	col*=mix(vec3(.96,.95,.93),vec3(1.08,1.02,.94),smoothstep(.35,.65,fbm2(wp.xz*.55+vec2(8.,1.))));
	// No standing pools: the raised band is dry soil, fine gravel and straw.
	float pool_y=0.0;
	ALBEDO=col;
	EMISSION=vec3(0.0);
	ROUGHNESS=1.0;
	SPECULAR=.05;
	float e=.008;
	float h0=height_at(wp.xz);
	float hx=height_at(wp.xz+vec2(e,0.));
	float hz=height_at(wp.xz+vec2(0.,e));
	vec3 n=normalize(vec3(-(hx-h0)/e*.012*(1.-pool_y),1.,-(hz-h0)/e*.012*(1.-pool_y)));
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
}
