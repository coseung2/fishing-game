shader_type spatial;
render_mode cull_disabled;
// Same response to light as Scales.gdshader, for jointed fish with a normal map.
uniform sampler2D skin_tex:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D relief_tex:hint_normal,filter_linear_mipmap_anisotropic,repeat_disable;
uniform float relief=1.;
uniform float gloss=.62;
uniform float roughness=.31;
// Age of the fish: overall light, colour strength, pattern contrast, warm or cool cast.
uniform float light=1.;
uniform float saturation=1.;
uniform float contrast=1.;
uniform vec3 tint=vec3(1.);
uniform float bars=0.; // Dark flank blotches carried by some young fish.
void fragment(){
	vec4 c=texture(skin_tex,UV);
	if(c.a<.4)discard;
	float tone=dot(c.rgb,vec3(.3,.59,.11));
	c.rgb=max(vec3(0.),mix(vec3(tone),c.rgb,saturation));
	c.rgb=pow(c.rgb/.22,vec3(contrast))*.22*light*tint;
	if(bars>0.){
		float along=fract(UV.x*bars);
		float blotch=smoothstep(.30,.44,along)*(1.-smoothstep(.62,.76,along));
		blotch*=smoothstep(.20,.32,UV.y)*(1.-smoothstep(.55,.68,UV.y))*smoothstep(.04,.10,UV.x)*(1.-smoothstep(.66,.74,UV.x));
		c.rgb=mix(c.rgb,c.rgb*vec3(.30,.36,.46),blotch*.8);
	}
	NORMAL_MAP=texture(relief_tex,UV).xyz;
	NORMAL_MAP_DEPTH=relief;
	vec3 n=normalize(NORMAL);
	float glint=pow(max(0.,dot(n,normalize(vec3(.18,.32,.94)))),22.);
	ALBEDO=c.rgb*.65;
	ROUGHNESS=roughness;
	SPECULAR=gloss;
	EMISSION=c.rgb*.47+vec3(.13,.16,.17)*glint*gloss;
}
