shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_back;
global uniform vec3 day_light;
void fragment() {
	ALBEDO=mix(vec3(.39,.42,.40),COLOR.rgb,.62);
	float facing=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	float fres=pow(1.-facing,3.);
	ROUGHNESS=mix(.18,.36,clamp(COLOR.r*1.5,0.,1.));
	METALLIC=0.;SPECULAR=.72;
	// By day a room is dark behind its pane and the glass shows the sky; after
	// dark the pane all but goes and the lit room shows.
	float day=smoothstep(.25,.75,dot(day_light,vec3(.333)));
	ALBEDO=mix(ALBEDO,vec3(.035,.045,.048),day*.92);
	ALPHA=mix(mix(.18,.82,day),mix(.82,.94,day),fres);
}
