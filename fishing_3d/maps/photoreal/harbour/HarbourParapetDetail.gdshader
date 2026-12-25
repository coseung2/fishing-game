shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform int material_role = 1; // 1 exposed/rusted rebar; 2 shell and algae relief
global uniform float rain_wet;
varying vec3 wp;
varying vec3 wn;
float hash3(vec3 p) {
	p=fract(p*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yxz+33.33);
	return fract((p.x+p.y)*p.z);
}
float grain(vec3 p) {
	vec3 a=floor(p),u=fract(p);u=u*u*(3.-2.*u);
	return mix(mix(mix(hash3(a),hash3(a+vec3(1,0,0)),u.x),
				   mix(hash3(a+vec3(0,1,0)),hash3(a+vec3(1,1,0)),u.x),u.y),
			   mix(mix(hash3(a+vec3(0,0,1)),hash3(a+vec3(1,0,1)),u.x),
				   mix(hash3(a+vec3(0,1,1)),hash3(a+vec3(1,1,1)),u.x),u.y),u.z);
}
void vertex() {
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	vec3 n=normalize(wn);
	float micro=grain(wp*75.+vec3(3.,8.,.2));
	float scalegrain=grain(wp*16.+vec3(7.,.5,4.));
	float footprint=max(length(dFdx(wp)),length(dFdy(wp)));
	float detail=1.-smoothstep(.003,.035,footprint);
	vec3 base=max(COLOR.rgb,vec3(.004));
	float wet=clamp(rain_wet,0.,1.);
	float oxide=material_role==1?1.:0.;
	float alg=material_role==2?smoothstep(.015,.11,base.g-base.r):0.;
	ALBEDO=base*(.77+.34*scalegrain+(micro-.5)*.12*detail)*(1.-wet*.24);
	METALLIC=oxide*(.13+.14*scalegrain);
	ROUGHNESS=clamp(mix(.83,.72,oxide)+.12*(micro-.5)-wet*(.25+.08*alg),.40,.98);
	SPECULAR=.29+.11*oxide+.08*alg;
	float g1=grain((wp+vec3(.004,0.,0.))*75.+vec3(3.,8.,.2))-micro;
	float g2=grain((wp+vec3(0.,.004,0.))*75.+vec3(3.,8.,.2))-micro;
	float g3=grain((wp+vec3(0.,0.,.004))*75.+vec3(3.,8.,.2))-micro;
	vec3 grad=vec3(g1,g2,g3);
	NORMAL=normalize((VIEW_MATRIX*vec4(normalize(n-(grad-n*dot(n,grad))*.14*detail),0.)).xyz);
}
