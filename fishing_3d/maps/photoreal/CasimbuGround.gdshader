shader_type spatial;
render_mode cull_disabled;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
// Terrain with two ground textures, chosen per vertex: vertex alpha 1 shows
// the main texture, alpha 0 the second (sand, gravel, paving). Both are
// projected in world space and tinted by the baked vertex colour and AO.
uniform sampler2D main_albedo:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D main_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D alt_albedo:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D alt_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
// 1 on the fine mesh round the eye (maps/photoreal/GroundPatch.gd), which the
// scans' relief raises out of the terrain.
instance uniform float near_patch=0.;
#else
uniform float main_scale=.25;
uniform float alt_scale=.3;
#endif
uniform float alt_gain=1.8;
// West sandbar: fine pale silica, not the pebbles on the rock shelf.
uniform sampler2D beach_albedo:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D beach_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D beach_arm:filter_linear_mipmap_anisotropic,repeat_enable;
uniform float beach_scale=0.78;
float sandbar(vec2 p){
    float z=p.y;
    float cx=3.*sin(z*.028)+1.5*sin(z*.07+.9)+.018*pow(max(0.,z-52.),2.)-.02*pow(max(0.,-50.-z),2.);
    float hw=15.+2.5*sin(z*.05+.3);
    float d=cx-hw-p.x;
    return smoothstep(-26.,-14.,z)*(1.-smoothstep(26.,40.,z))*smoothstep(-4.,-0.9,d)*(1.-smoothstep(9.,15.,d));
}
// Photoreal tier only: packed AO (R) and roughness (G) of each scan.
uniform bool use_arm=false;
// How much of the map's ground colour tints the scans (0 grey, 1 full)
// and a brightness gain, so a scan keeps its own colour.
uniform float tint_saturation=1.;
uniform float tint_gain=1.;
uniform sampler2D main_arm:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D alt_arm:filter_linear_mipmap_anisotropic,repeat_enable;
// Photoreal tier only: ground below wet_level metres is water-soaked, darker
// and glossy, so tidal flats and shorelines get a wet rim that follows the
// terrain instead of a painted band (0 keeps the surface unchanged).
uniform float wet_level=0.;
uniform float wet_gloss=.36;
uniform float wet_edge=.10;
// Waterside places (MapBase.waterside_kit): the wet rim's top wanders by up
// to this many metres along the shore, and the ground darkens more the
// closer it lies to the water, with a fresher line where the last lap
// reached (0 keeps the flat rim the tidal flat uses).
uniform float wet_breakup=0.;
// Photoreal tier only: the water's height, for its mirror. The mirror camera
// looks up from under the water, and from there the bed between it and the
// surface would hide what the water reflects (near a shore all of it), so
// that camera leaves out the ground below this height, as a clip plane at
// the surface would. The default keeps all of it.
uniform float mirror_level=-10000.;
// Photoreal tier only: the swash (maps/Swash.gdshaderinc), as the water's
// edge creeps up the bank and slides back, between `swash` metres below the
// water's rest height `swash_rest` and that height. Where it has just slid
// back from, the ground keeps a glossy film that dulls in a few seconds, so
// the wet line moves with the water (0 off).
uniform float swash=0.;
uniform float swash_rest=0.;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
#include "res://maps/Swell.gdshaderinc"
#include "res://maps/Swash.gdshaderinc"
#endif
// Photoreal tier only: 1 lays the scans on steep banks from the side, where
// the plan projection drags them out into streaks (0 keeps the plan alone).
uniform float steep=0.;
// How much dry ground shines. The engine's own .5 veils a slope that faces a
// low sun in grey violet; damp and rain bring it back.
uniform float sheen:hint_range(0.,1.)=.5;
varying vec3 wp;
varying vec3 wn;
vec4 ground_scan(sampler2D scan,float scale,vec3 w){
	vec4 c=texture(scan,wp.xz*scale);
	if(steep>0.&&w.y<.995)c=c*w.y+texture(scan,wp.zy*scale)*w.x+texture(scan,wp.xy*scale)*w.z;
	return c;
}
float wet_hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float wet_noise(vec2 p){
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(wet_hash(i),wet_hash(i+vec2(1.,0.)),f.x),mix(wet_hash(i+vec2(0.,1.)),wet_hash(i+vec2(1.,1.)),f.x),f.y);
}
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if(near_patch>0.){
		vec4 shape=textureLod(ground_shape,ground_uv(wp.xz),0.);
		// Never under the terrain mesh, so that one needs no hole here.
		wp.y=ground_base(wp.xz)+.004+ground_lift(wp.xz,near_patch)*mix(1.,.12,sandbar(wp.xz));
		// The wide ring ducks under the fine one in its middle.
		vec2 off=abs(wp.xz-MODEL_MATRIX[3].xz);
		if(near_patch>4.&&max(off.x,off.y)<4.8)wp.y-=.12;
		VERTEX.y=wp.y-MODEL_MATRIX[3].y;
		NORMAL=normalize(vec3(shape.b,1.,shape.a));
		COLOR=textureLod(ground_tint,ground_uv(wp.xz),0.);
	}
	if(lift.x+lift.y>0.){
		TANGENT=normalize(vec3(1.,-NORMAL.x/max(NORMAL.y,.1),0.));
		BINORMAL=normalize(vec3(0.,NORMAL.z/max(NORMAL.y,.1),-1.));
	}
#endif
	wn=(MODEL_MATRIX*vec4(NORMAL,0.)).xyz;
}
void fragment(){
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if(CAMERA_POSITION_WORLD.y<mirror_level&&wp.y<mirror_level)discard;
#endif
	vec2 a=wp.xz*main_scale;
	vec2 b=wp.xz*alt_scale;
	vec3 side=pow(abs(normalize(wn)),vec3(5.));
	side/=side.x+side.y+side.z;
	// Break the edge between the two up a little with the textures themselves.
	float edge=COLOR.a+(texture(alt_albedo,b*.37).r-.5)*.35;
	float w=smoothstep(.3,.7,edge);
	float hollow=1.;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if(lift.x+lift.y>0.){
		float stone=texture(alt_height,b).r;
		w=ground_mix(COLOR.a,stone);
		hollow=mix(.5,1.1,smoothstep(.08,.6,mix(stone,texture(main_height,a).r,w)));
		float under=texture(ground_feet,wp.xz/feet_width+.5).g;
		hollow*=1.-.5*under*under-.1*under;
	}
#endif
	vec3 m=ground_scan(main_albedo,main_scale,side).rgb;
	vec3 s=ground_scan(alt_albedo,alt_scale,side).rgb*alt_gain;
	vec3 tint=COLOR.rgb;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Vertex colours are authored as sRGB; Compatibility uses them as they
	// are, Forward+ needs them linear or the whole ground washes out.
	tint=mix(pow((tint+.055)/1.055,vec3(2.4)),tint/12.92,lessThan(tint,vec3(.04045)));
	tint=mix(vec3(dot(tint,vec3(.2126,.7152,.0722))),tint,tint_saturation)*tint_gain;
#endif
	float sand=sandbar(wp.xz)*(1.-w);
    vec3 silica=ground_scan(beach_albedo,beach_scale,side).rgb;
    ALBEDO=mix(mix(s,m,w)*tint*hollow,silica*tint*1.05,sand);
	NORMAL_MAP=mix(ground_scan(alt_normal,alt_scale,side).rgb,ground_scan(main_normal,main_scale,side).rgb,w);
	NORMAL_MAP=mix(NORMAL_MAP,ground_scan(beach_normal,beach_scale,side).rgb,sand);
	ROUGHNESS=mix(.93,.97,w);
	SPECULAR=sheen;
	if(use_arm){
		vec3 arm=mix(ground_scan(alt_arm,alt_scale,side).rgb,ground_scan(main_arm,main_scale,side).rgb,w);
		arm=mix(arm,ground_scan(beach_arm,beach_scale,side).rgb,sand);
		AO=arm.r;
		AO_LIGHT_AFFECT=.35;
		ROUGHNESS=arm.g;
	}
	if(wet_level>0.){
		float top=wet_level;
		float soak=0.;
		float line=0.;
		if(wet_breakup>0.){
			top+=wet_breakup*((wet_noise(wp.xz*.45)-.5)+(wet_noise(wp.xz*2.3)-.5)*.5);
			soak=1.-smoothstep(top-wet_breakup*2.,top,wp.y);
			line=1.-smoothstep(0.,wet_edge*.5,abs(wp.y-top-wet_edge*.25));
		}
		float wet=1.-smoothstep(top,top+wet_edge,wp.y);
		ALBEDO*=mix(1.,.8,wet)*(1.-.18*soak)*(1.-.12*line);
		ROUGHNESS=mix(ROUGHNESS,wet_gloss,max(wet,line*.6));
		SPECULAR=mix(SPECULAR,mix(SPECULAR,.5,.4),max(wet,line*.6));
	}
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if(swash>0.){
		// Between where the water is now and the top of its last lap, the
		// ground is still running wet: darker, nearly a mirror, then dull.
		vec2 last=swash_last(wp.xz,swell_time);
		float now=swash_rest+swash*swash_height(wp.xz,swell_time);
		float top=swash_rest+swash*last.x;
		float film=(1.-smoothstep(top-.003,top+.003,wp.y))*smoothstep(now-.002,now+.004,wp.y)*exp(-last.y/SWASH_DRY);
		ALBEDO*=1.-.16*film;
		ROUGHNESS=mix(ROUGHNESS,.07,film);
		SPECULAR=mix(SPECULAR,.5,film);
	}
#endif
	if(rain_wet>0.){
		// Rain darkens the soil and stands in its hollows.
		ALBEDO*=mix(1.,.62,rain_wet);
		// Water stands and shines at one's feet; a slope far off only darkens.
		float off=smoothstep(9.,40.,-VERTEX.z);
		SPECULAR=mix(SPECULAR,mix(.5,.10,off),rain_wet);
		ROUGHNESS=mix(ROUGHNESS,mix(mix(.55,.22,smoothstep(.6,.2,hollow)),.8,off),rain_wet);
	}
}
