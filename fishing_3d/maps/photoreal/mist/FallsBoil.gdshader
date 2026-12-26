shader_type spatial;
// renderer: forward_plus
// Where the fall strikes: froth heaped up and torn, thrown outward and gone
// within a metre. The stream's own _breaks carries the white water beyond it.
render_mode blend_mix,cull_back,depth_draw_never,diffuse_burley,specular_schlick_ggx;
global uniform vec3 day_light;
uniform sampler2D flow_field: repeat_enable,filter_linear_mipmap_anisotropic;
// UV: metres from the strike; UV2.x: 0 there, 1 at the rim.
void vertex(){
	float swell=sin(TIME*6.1+UV.x*9.0)*sin(TIME*4.7-UV.y*8.0);
	VERTEX.y+=(1.-smoothstep(.10,.80,UV2.x))*(.022+.020*swell);
}
void fragment(){
	vec2 out_way=UV/max(length(UV),.02);
	float froth=0.;
	for(int i=0;i<2;i++){
		// Two pictures drifting outward, each faded before it is stretched.
		float ph=fract(TIME*.85+.5*float(i));
		vec2 q=UV-out_way*(ph-.5)*.42+vec2(.37,.61)*float(i);
		vec4 big=texture(flow_field,q*.95);
		vec4 fine=texture(flow_field,q*2.7+.17);
		froth+=(.50*big.g+.30*fine.r+.20*fine.b)*(1.-abs(2.*ph-1.));
	}
	float r=UV2.x+(froth-.5)*.55;
	float heap=1.-smoothstep(.18,.92,r);
	float torn=smoothstep(.62-.46*heap,.80-.36*heap,froth);
	vec3 tone=mix(vec3(.50,.53,.53),vec3(.84,.86,.85),smoothstep(.30,.72,froth));
	ALBEDO=tone*mix(vec3(.70),vec3(1.),clamp(day_light,vec3(0.),vec3(1.)));
	NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4((froth-.5)*out_way.x,0.,(froth-.5)*out_way.y,0.)).xyz*.8);
	ROUGHNESS=.62;
	SPECULAR=.24;
	ALPHA=clamp(torn*heap*1.25,0.,.90)*(1.-smoothstep(.86,1.,UV2.x));
}
