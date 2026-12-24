shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_back;
void fragment() {
	ALBEDO=mix(vec3(.39,.42,.40),COLOR.rgb,.62);
	float facing=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	float fres=pow(1.-facing,3.);
	ROUGHNESS=mix(.18,.36,clamp(COLOR.r*1.5,0.,1.));
	METALLIC=0.;SPECULAR=.72;
	ALPHA=mix(.18,.82,fres);
}
