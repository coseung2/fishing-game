shader_type spatial;
render_mode cull_back;
// The silhouette, forks, the opening in a fan and the descending underside
// are geometry. Scans only give the surface its grain, veins and highlights.
global uniform float rain_wet;
global uniform vec3 day_light;
uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D veins : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fissures : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 shaded_leaf : source_color = vec4(.12,.22,.12,1.);
uniform vec4 lit_leaf : source_color = vec4(.36,.48,.23,1.);
varying flat float tree;
void vertex() {
	vec2 foot=MODEL_MATRIX[3].xz;
	tree=fract(sin(dot(foot,vec2(13.417,35.186)))*7694.93);
}
void fragment(){
	float lit=COLOR.g;
	if(COLOR.r>.5){
		vec3 detail=texture(leaves,UV).rgb;
		float y=dot(detail,vec3(.21,.70,.09));
		float mix_light=clamp((lit-.40)*1.14+.21*COLOR.b+.11*tree,0.,1.);
		vec3 pigment=mix(shaded_leaf.rgb,lit_leaf.rgb,mix_light);
		// Lower faces stay green, not pure black; directional lighting still
		// separates the dark under-canopy and the lit crests of each spray.
		ALBEDO=pigment*(.78+min(y*1.9,.60))*mix(1.,.81,rain_wet);
		NORMAL_MAP=texture(veins,UV).rgb; NORMAL_MAP_DEPTH=.22;
		ROUGHNESS=clamp(.93-.16*lit-.18*rain_wet+.055*(1.-y),.53,.96);
		SPECULAR=.08+.06*rain_wet;
		// By night the far wood is one colourless mass, not a row of green parasols.
		float moonlit=1.-smoothstep(.25,.75,dot(day_light,vec3(.333)));
		ALBEDO=mix(ALBEDO,mix(vec3(dot(ALBEDO,vec3(.3,.59,.11))),ALBEDO,.26)*vec3(.34,.43,.56),moonlit*.88);
		AO=mix(.68,1.,lit); BACKLIGHT=ALBEDO*vec3(.35,.49,.25);
	}else{
		vec3 wood=texture(bark,UV).rgb;
		ALBEDO=wood*vec3(.79,.75,.64)*mix(.86,1.12,tree)*mix(1.,.7,rain_wet)*mix(.5,1.,smoothstep(.14,.52,dot(day_light,vec3(.333))));
		NORMAL_MAP=texture(fissures,UV).rgb; NORMAL_MAP_DEPTH=.28;
		ROUGHNESS=mix(.9,.72,rain_wet);SPECULAR=.08;AO=mix(.75,1.,lit);
	}
	AO_LIGHT_AFFECT=.14;
}
