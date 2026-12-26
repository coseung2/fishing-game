shader_type spatial;
// renderer: forward_plus
// A small lifting/breaking free surface. Only isolated crest slivers retain
// opaque depth, leaving the existing _breaks white-water field intact below.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
global uniform vec3 day_light;
uniform sampler2D flow_field : repeat_enable, filter_linear_mipmap_anisotropic;
varying float v_wave;
varying float v_eddy;
varying float v_sector;

vec3 surface_terms(vec2 point,float tm) {
	vec2 p=vec2(point.x*1.12,point.y*.86);
	float radius=max(length(p),.0001);
	vec2 dir=p/radius;
	float front=radius*11.1-tm*7.05+dir.x*.97+sin(dir.y*3.+radius)*.49;
	float wave=sin(front);
	float beads=.55+.45*sin(dir.x*6.1+dir.y*2.8+radius*2.2-tm*.43);
	float pockets=sin(point.x*5.6+tm*3.3+sin(point.y*4.3-tm*1.5))*.53+sin(point.y*9.1-tm*4.9+cos(point.x*4.4))*.32+cos(point.x*9.6+point.y*2.8-tm*3.9)*.15;
	float core=1.-smoothstep(.32,.93,radius);
	float arc=smoothstep(.30,.63,beads);
	float ring_height=.078*pow(wave*.5+.5,3.)*exp(-radius*.63)*arc;
	float h=.01+core*(.14+.11*pockets)+ring_height;
	return vec3(h,wave,pockets);
}
void vertex() {
	vec2 pt=UV;
	float fade=1.-smoothstep(.88,.995,UV2.x);
	vec3 t=surface_terms(pt,TIME);
	float dx=(surface_terms(pt+vec2(.033,0.),TIME).x-t.x)/.033;
	float dz=(surface_terms(pt+vec2(0.,.033),TIME).x-t.x)/.033;
	VERTEX.y+=fade*t.x-.028*(1.-fade);
	NORMAL=normalize(vec3(-dx*fade,1.,-dz*fade));
	v_wave=t.y;v_eddy=t.z;
	v_sector=.5+.5*sin(pt.x*2.9-pt.y*1.38+TIME*.45);
}
void fragment() {
	vec2 pt=UV;
	float r=length(pt*vec2(1.12,.86));
	float near=1.-smoothstep(.25,.88,r);
	vec4 micro=texture(flow_field,vec2(pt.x*1.1+sin(TIME*.8)*.06,pt.y*.91-TIME*.30));
	float local_foam=smoothstep(-.03,.65,v_eddy+micro.g*.55-.21)*near;
	float arcs=smoothstep(.29,.87,v_wave)*smoothstep(.31,.73,v_sector+micro.g*.27-.11)*(1.-near);
	float cut=max(local_foam*.91,arcs*(.75+.16*micro.b))*(1.-smoothstep(.85,.989,UV2.x));
	if(cut<.49)discard;
	float white=smoothstep(.22,.96,local_foam)*(.48+.38*micro.g)+arcs*.23;
	// Small raised crests replace underlying pixels (not additive whites).
	ALBEDO=mix(vec3(.12,.225,.225),vec3(.72,.81,.80),clamp(white,0.,.93))*mix(vec3(.60),vec3(1.),clamp(day_light,vec3(0),vec3(1)));
	ROUGHNESS=mix(.095,.61,white);
	SPECULAR=mix(.46,.22,white);
}
