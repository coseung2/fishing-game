shader_type spatial;
render_mode cull_disabled;
// Same response to light as Scales.gdshader, for jointed fish with a normal map.
uniform sampler2D skin_tex:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D relief_tex:hint_normal,filter_linear_mipmap_anisotropic,repeat_disable;
uniform float relief=1.;
uniform float gloss=.62;
uniform float roughness=.31;
void fragment(){
	vec4 c=texture(skin_tex,UV);
	if(c.a<.4)discard;
	NORMAL_MAP=texture(relief_tex,UV).xyz;
	NORMAL_MAP_DEPTH=relief;
	vec3 n=normalize(NORMAL);
	float glint=pow(max(0.,dot(n,normalize(vec3(.18,.32,.94)))),22.);
	ALBEDO=c.rgb*.65;
	ROUGHNESS=roughness;
	SPECULAR=gloss;
	EMISSION=c.rgb*.47+vec3(.13,.16,.17)*glint*gloss;
}
