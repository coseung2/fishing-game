shader_type spatial;
// renderer: forward_plus
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
global uniform vec3 day_light;
void fragment(){
	float edge=pow(1.-abs(dot(normalize(NORMAL),normalize(VIEW))),2.);
	ALBEDO=mix(vec3(.32,.45,.48),vec3(.68,.75,.75),edge)*mix(vec3(.58),vec3(1.),clamp(day_light,vec3(0),vec3(1)));
	ROUGHNESS=.16+.14*edge;
	SPECULAR=.49;
}
