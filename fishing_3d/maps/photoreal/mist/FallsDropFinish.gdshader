shader_type spatial;
// renderer: forward_plus
render_mode blend_mix,cull_back,depth_draw_never,diffuse_burley,specular_schlick_ggx;
global uniform vec3 day_light;
void fragment(){
	float f=.02+.98*pow(1.-abs(dot(normalize(NORMAL),normalize(VIEW))),3.3);
	ALBEDO=mix(vec3(.22,.23,.23),vec3(.57,.59,.59),f)*mix(vec3(.71),vec3(1.),clamp(day_light,vec3(0.),vec3(1.)));
	ROUGHNESS=.115+.065*(1.-f);SPECULAR=.48;
	ALPHA=(.16+.44*f)*COLOR.a;
}
