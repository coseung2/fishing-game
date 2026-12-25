shader_type spatial;
// RockKit.skin winds its faces downward: culled, this floor is never seen and
// the sunken lawn under it shows as a brown trench. Keep this line.
render_mode cull_disabled;
// What lies between the column heads and along the lawn's edge: scanned dark
// volcanic soil, with drifts of scanned shingle greyed down to basalt.
uniform sampler2D soil_albedo:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D stone_albedo:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D stone_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D stone_arm:filter_linear_mipmap_anisotropic,repeat_enable;
global uniform float rain_wet;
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
	vec2 at=wp.xz;
	// Turned off the axes, so neither scan's tile lines up with the other's.
	vec2 soil_uv=mat2(vec2(.87,.50),vec2(-.50,.87))*at*.42;
	vec2 stone_uv=mat2(vec2(.62,-.78),vec2(.78,.62))*at*.78;
	vec3 soil=texture(soil_albedo,soil_uv).rgb;
	vec3 stone=texture(stone_albedo,stone_uv).rgb;
	float ao=texture(stone_arm,stone_uv).r;
	float light=dot(stone,vec3(.30,.59,.11));
	stone=mix(vec3(light),stone,.22)*vec3(.175,.178,.183);
	soil=mix(vec3(dot(soil,vec3(.30,.59,.11))),soil,.55)*vec3(.34,.315,.285);
	// Stones lie in drifts; at a drift's edge only the tallest show through.
	float drift=fbm2(at*.95+vec2(3.,8.))+.22*(noise2(at*5.1)-.5);
	float over=smoothstep(.0,.16,drift-.47+.30*(light-.35)+.16*(ao-.7));
	vec3 col=mix(soil,stone,over);
	col*=.80+.40*fbm2(at*.47+vec2(21.,4.));
	ALBEDO=col*mix(1.,.62,rain_wet);
	ROUGHNESS=mix(mix(.96,.86,over),.42,rain_wet);
	SPECULAR=mix(.12,.24,over);
	AO=mix(1.,ao,over);
	vec3 a=texture(soil_normal,soil_uv).rgb*2.-1.;
	vec3 b=texture(stone_normal,stone_uv).rgb*2.-1.;
	vec2 tilt=mix(a.xy*mat2(vec2(.87,.50),vec2(-.50,.87)),b.xy*mat2(vec2(.62,-.78),vec2(.78,.62)),over)*1.25;
	NORMAL=normalize((VIEW_MATRIX*vec4(normalize(vec3(tilt.x,1.,-tilt.y)),0.)).xyz);
}
