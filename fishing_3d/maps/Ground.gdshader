shader_type spatial;
render_mode cull_disabled;
// Terrain with two ground textures, chosen per vertex: vertex alpha 1 shows
// the main texture, alpha 0 the second (sand, gravel, paving). Both are
// projected in world space and tinted by the baked vertex colour and AO.
uniform sampler2D main_albedo:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D main_normal:hint_normal,filter_linear_mipmap,repeat_enable;
uniform sampler2D alt_albedo:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D alt_normal:hint_normal,filter_linear_mipmap,repeat_enable;
uniform float main_scale=.25;
uniform float alt_scale=.3;
uniform float alt_gain=1.8;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec2 a=wp.xz*main_scale;
	vec2 b=wp.xz*alt_scale;
	// Break the edge between the two up a little with the textures themselves.
	float edge=COLOR.a+(texture(alt_albedo,b*.37).r-.5)*.35;
	float w=smoothstep(.3,.7,edge);
	vec3 m=texture(main_albedo,a).rgb;
	vec3 s=texture(alt_albedo,b).rgb*alt_gain;
	ALBEDO=mix(s,m,w)*COLOR.rgb;
	NORMAL_MAP=mix(texture(alt_normal,b).rgb,texture(main_normal,a).rgb,w);
	ROUGHNESS=mix(.93,.97,w);
}
