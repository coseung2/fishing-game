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
// Photoreal tier only: packed AO (R) and roughness (G) of each scan.
uniform bool use_arm=false;
// How much of the map's ground colour tints the scans (0 grey, 1 full)
// and a brightness gain, so a scan keeps its own colour.
uniform float tint_saturation=1.;
uniform float tint_gain=1.;
uniform sampler2D main_arm:filter_linear_mipmap,repeat_enable;
uniform sampler2D alt_arm:filter_linear_mipmap,repeat_enable;
// Photoreal tier only: ground below wet_level metres is water-soaked, darker
// and glossy, so tidal flats and shorelines get a wet rim that follows the
// terrain instead of a painted band (0 keeps the surface unchanged).
uniform float wet_level=0.;
uniform float wet_gloss=.14;
uniform float wet_edge=.10;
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
	vec3 tint=COLOR.rgb;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Vertex colours are authored as sRGB; Compatibility uses them as they
	// are, Forward+ needs them linear or the whole ground washes out.
	tint=mix(pow((tint+.055)/1.055,vec3(2.4)),tint/12.92,lessThan(tint,vec3(.04045)));
	tint=mix(vec3(dot(tint,vec3(.2126,.7152,.0722))),tint,tint_saturation)*tint_gain;
#endif
	ALBEDO=mix(s,m,w)*tint;
	NORMAL_MAP=mix(texture(alt_normal,b).rgb,texture(main_normal,a).rgb,w);
	ROUGHNESS=mix(.93,.97,w);
	if(use_arm){
		vec3 arm=mix(texture(alt_arm,b).rgb,texture(main_arm,a).rgb,w);
		AO=arm.r;
		AO_LIGHT_AFFECT=.35;
		ROUGHNESS=arm.g;
	}
	if(wet_level>0.){
		float wet=1.-smoothstep(wet_level,wet_level+wet_edge,wp.y);
		ALBEDO*=mix(1.,.8,wet);
		ROUGHNESS=mix(ROUGHNESS,wet_gloss,wet);
	}
}
