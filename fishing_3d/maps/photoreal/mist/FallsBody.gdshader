shader_type spatial;
// renderer: forward_plus
// Transmitted light is the actual scene under a low-coverage film. No screen
// copy, environment baked into the water colour, emission or additive white.
render_mode blend_mix,cull_back,depth_draw_never,diffuse_burley,specular_schlick_ggx;
global uniform vec3 day_light;
uniform sampler2D flow_field: repeat_enable,filter_linear_mipmap_anisotropic;
void vertex(){
	float lower=smoothstep(.17,.92,UV2.x);
	float t=UV.y-TIME;
	VERTEX+=NORMAL*lower*(.008*sin(8.9*t+UV.x*10.5)+.006*sin(17.1*t-UV.x*6.0));
}
void fragment(){
	float t=UV.y-TIME;
	float d=UV2.x;
	vec4 cell=texture(flow_field,vec2(UV.x*.81+.031*COLOR.b+.33,t*.56+.14));
	vec4 fine=texture(flow_field,vec2(UV.x*2.09+.13*cell.g+.26,t*1.21-.12*cell.r));
	float wave=UV.x*55.+1.9*cell.a+.92*sin(UV.x*12.1+t*4.0)+2.*fine.a;
	float filament=smoothstep(.10,.90,.5+.5*cos(wave));
	float gates=smoothstep(.23,.78,.54*cell.g+.46*fine.r);
	float side=abs(COLOR.r*2.-1.);
	// It tears into threads soon after the lip and is broken white by the foot.
	float lower=smoothstep(.06,.63,d);
	float struck=smoothstep(.86,.985,d);
	float air=clamp(lower*(.59+.41*cell.g)+COLOR.g*.25*smoothstep(.24,.40,d),0.,1.);
	float micro=.44*cell.g+.33*fine.r+.23*fine.b;
	float threads=filament*gates*smoothstep(.024,.194,d)*(1.-.55*air);
	float foam=smoothstep(.48-.25*air,.78-.22*air,micro)*air;
	foam=max(foam,.80*threads);
	foam=mix(foam,1.,struck*smoothstep(.22,.55,micro));
	vec3 nrm=normalize(NORMAL);
	vec3 across=normalize((VIEW_MATRIX*vec4(1.,0.,0.,0.)).xyz);
	vec3 vertical=normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz);
	// Individual tilted flutes produce interrupted sky glints; no luminous rim.
	NORMAL=normalize(nrm+across*((cell.a-.50)*.40+.072*sin(wave))+vertical*(fine.b-.50)*(.10+.12*air));
	float fresnel=.020+.98*pow(1.-abs(dot(normalize(NORMAL),normalize(VIEW))),5.);
	float reflection=(.025+.33*fresnel)*filament*(.18+.82*gates);
	float thinning=smoothstep(.49,.93,side)*smoothstep(.12,.33,d);
	float torn=smoothstep(.19,.51,.63*cell.g+.37*fine.r+.08*filament);
	float coverage=mix(.12+reflection+.70*threads,.36+.50*foam,air)*mix(1.,torn,thinning);
	float edge_thread=filament*gates*smoothstep(.62,.95,side);
	coverage+=.13*edge_thread*(.30+.70*smoothstep(.03,.17,d));
	vec3 neutral=vec3(.235,.241,.243);
	vec3 air_color=mix(vec3(.43,.45,.45),vec3(.83,.85,.84),micro);
	ALBEDO=mix(neutral,air_color,foam)*mix(vec3(.74),vec3(1.),clamp(day_light,vec3(0.),vec3(1.)));
	ROUGHNESS=mix(.10+.10*(1.-gates),.47+.15*cell.b,foam);
	SPECULAR=mix(.49,.26,foam);
	// Whole and clear where it slides through the notch: no glass edge above the rim.
	coverage*=mix(.25,1.,smoothstep(.0,.055,d));
	// The last hand's breadth is lost unevenly in its own froth.
	coverage*=1.-smoothstep(.955+.04*fine.g,1.,d)*(1.-.35*foam);
	ALPHA=clamp(coverage,.008,.86);
}
