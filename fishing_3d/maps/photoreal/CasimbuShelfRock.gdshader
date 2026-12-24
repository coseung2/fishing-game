shader_type spatial;
render_mode cull_back;
uniform sampler2D albedo_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_scan : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_scan : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weather_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weather_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weather_arm : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 wn;
varying vec3 ln;
vec3 weights(vec3 n){ vec3 w=pow(abs(n),vec3(3.0));return w/max(dot(w,vec3(1.0)),0.00001); }
vec3 tri(sampler2D s,vec3 p,vec3 w){ return texture(s,p.zy).rgb*w.x+texture(s,p.xz).rgb*w.y+texture(s,p.xy).rgb*w.z; }
vec3 tri_n(sampler2D scan,vec3 p,vec3 n,vec3 w){
	vec3 x=texture(scan,p.zy).rgb*2.0-1.0;
	vec3 y=texture(scan,p.xz).rgb*2.0-1.0;
	vec3 z=texture(scan,p.xy).rgb*2.0-1.0;
	x=vec3(x.xy*0.73+n.zy,abs(x.z)*n.x);
	y=vec3(y.xy*0.73+n.xz,abs(y.z)*n.y);
	z=vec3(z.xy*0.73+n.xy,abs(z.z)*n.z);
	return normalize(x.zyx*w.x+y.xzy*w.y+z.xyz*w.z);
}
float hash31(vec3 p){return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);}
float noise3(vec3 p){
	vec3 i=floor(p);vec3 f=fract(p);f=f*f*(3.0-2.0*f);
	return mix(mix(mix(hash31(i),hash31(i+vec3(1,0,0)),f.x),mix(hash31(i+vec3(0,1,0)),hash31(i+vec3(1,1,0)),f.x),f.y),mix(mix(hash31(i+vec3(0,0,1)),hash31(i+vec3(1,0,1)),f.x),mix(hash31(i+vec3(0,1,1)),hash31(i+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	ln=NORMAL;
}
void fragment(){
	vec3 n=normalize(wn);
	vec3 w=weights(n);
	float side=1.0-smoothstep(0.20,0.74,abs(normalize(ln).y));
	vec3 p=wp*0.52;
	vec3 q=wp*1.19+vec3(11.7,7.4,-5.3);
	vec3 r=wp*0.83+vec3(-4.9,10.8,6.2);
	float coarse=noise3(wp*vec3(2.1,4.8,2.1)+vec3(9.0,-1.0,6.0));
	float fine=noise3(wp*vec3(8.1,11.4,8.1)+vec3(wp.y*3.0,3.7,-wp.x));
	float fracture=smoothstep(0.25,0.76,coarse*0.68+fine*0.32);
	float fresh=mix(mix(0.78,0.94,fracture),mix(0.60,0.88,fracture),side);
	vec3 a=mix(tri(albedo_scan,p,w),tri(albedo_scan,q,w),0.24);
	vec3 arm=mix(tri(arm_scan,p,w),tri(arm_scan,q,w),0.24);
	vec3 dn=normalize(mix(tri_n(normal_scan,p,n,w),tri_n(normal_scan,q,n,w),0.24));
	vec3 fresh_scan=tri(weather_albedo,r,w)*vec3(0.88,0.87,0.83);
	vec3 fresh_arm=tri(weather_arm,r,w);
	a=mix(a,fresh_scan,fresh);
	arm=mix(arm,fresh_arm,fresh);
	dn=normalize(mix(dn,tri_n(weather_normal,r,n,w),fresh));
	float wet_level=0.02+0.035*(noise3(wp*vec3(5.3,0.4,5.3))-0.5);
	// Dark coating only follows the real water datum; dry top remains weathered stone.
	float wet=1.0-smoothstep(wet_level-0.11,wet_level+0.035,wp.y);
	ALBEDO=a*mix(1.0,0.70,wet);
	ROUGHNESS=mix(clamp(arm.g,0.70,0.95),clamp(arm.g*0.72,0.36,0.55),wet);
	METALLIC=0.0;
	SPECULAR=mix(0.38,0.42,wet);
	AO=mix(1.0,arm.r,0.72);
	AO_LIGHT_AFFECT=0.3;
	NORMAL=normalize((VIEW_MATRIX*vec4(normalize(mix(dn,n,wet*0.15)),0.0)).xyz);
}
