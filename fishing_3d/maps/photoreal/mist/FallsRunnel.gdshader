shader_type spatial;
// renderer: forward_plus
// Clear film attached to the *actual* granite. Hashed micro-coverage passes
// the real stone and respects depth, unlike an opaque cyan sidewall or card.
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
global uniform vec3 day_light;
uniform sampler2D flow_field:repeat_enable,filter_linear_mipmap_anisotropic;
void fragment(){
	float t=UV.y-TIME;
	float fork=step(1.5,UV2.y);
	vec4 m=texture(flow_field,vec2(UV.x*1.23+.38*UV2.y,t*.53));
	vec4 n=texture(flow_field,vec2(UV.x*4.1+.34+m.g*.17,t*1.24+.08));
	float ridge=.5+.5*sin(UV.x*137.+m.a*2.4+n.a*1.5+t*.23);
	float ends=smoothstep(.0,.12,UV2.x)*(1.-smoothstep(.83,1.,UV2.x));
	float windows=smoothstep(.21,.72,.56*m.r+.44*n.g);
	float fine=ridge*windows*ends;
	float f=.02+.98*pow(1.-abs(dot(normalize(NORMAL),normalize(VIEW))),4.);
	float air=smoothstep(.42,.8,UV2.x)*windows*.32+fork*ridge*.23;
	ALBEDO=mix(vec3(.25,.254,.253),vec3(.68,.69,.68),air)*mix(vec3(.74),vec3(1.),clamp(day_light,vec3(0.),vec3(1.)));
	ROUGHNESS=mix(.12,.46,air);SPECULAR=.48;
	ALPHA=fine*(.12+.35*f)+air*.30;
	ALPHA_HASH_SCALE=1.;
}
