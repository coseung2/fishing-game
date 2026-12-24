shader_type spatial;
// Fuji-only terrain. Source maps/Ground.gdshader retained with the same
// weather and scan interface, plus a finite rendered bank replacement.
// The original ground mesh continues to own collision and gameplay heights.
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
instance uniform float fuji_apron=0.;
uniform sampler2D fuji_bank_edge:filter_linear,repeat_disable;
uniform bool fuji_trim=false;
uniform bool fuji_tint_field=false;
float bank_edge(float x) {
	return textureLod(fuji_bank_edge,vec2((clamp((x+46.)*2.,0.,144.)+.5)/145.,.5),0.).r;
}
float apron_natural(vec2 p){
	// Existing two camera rings: 10 m fine, 42 m coarse. Match their
	// mip choice at the join and the original unraised land beyond them.
	vec2 off=abs(p-ground_eye.xz);
	float d=max(off.x,off.y);
	float lod=mix(2.3,5.2,smoothstep(4.83,5.12,d));
	return ground_base(p)+(1.-smoothstep(20.8,21.,d))*(.004+ground_lift(p,lod));
}
float apron_height(vec2 p){
	float base=apron_natural(p);
	float d=p.y-bank_edge(p.x);
	float strength=smoothstep(-1.4,-.70,d)*(1.-smoothstep(1.50,2.2,d));
	strength*=smoothstep(-46.8,-46.1,p.x)*(1.-smoothstep(26.1,26.8,p.x));
	float shoulder=mix(-.72,.895,smoothstep(-.43,.39,d));
	return mix(base,min(base,shoulder),strength);
}
#else
uniform float main_scale=.25;
uniform float alt_scale=.3;
#endif
uniform float alt_gain=1.8;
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
	if(fuji_apron>.5){
		wp.y=apron_height(wp.xz);
		VERTEX.y=wp.y-MODEL_MATRIX[3].y;
		// CPU-authored graded geometric normals plus the scan's
		// micro normals: no fivefold texture lookup per mesh vertex.
	}else if(near_patch>0.){
		vec4 shape=textureLod(ground_shape,ground_uv(wp.xz),0.);
		// Never under the terrain mesh, so that one needs no hole here.
		wp.y=ground_base(wp.xz)+.004+ground_lift(wp.xz,near_patch);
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
	// Only the true southern masonry footprint. All old base and eye
	// patch fragments in this corridor give way to the graded strip.
	if(fuji_trim&&fuji_apron<.5&&wp.x>=-46.8&&wp.x<=26.8){
		float d=wp.z-bank_edge(wp.x);
		if(d>=-1.4&&d<=2.2)discard;
	}
#endif
	vec4 ground_colour=COLOR;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// A single continuous 768-wide transition field is shared by coarse
	// ground, both fine rings and the bank apron: no coincident overlay.
	if(fuji_tint_field)ground_colour=texture(ground_tint,ground_uv(wp.xz));
#endif
	vec2 a=wp.xz*main_scale;
	vec2 b=wp.xz*alt_scale;
	vec3 side=pow(abs(normalize(wn)),vec3(5.));
	side/=side.x+side.y+side.z;
	// Break the edge between the two up a little with the textures themselves.
	float edge=ground_colour.a+(texture(alt_albedo,b*.37).r-.5)*.35;
	float w=smoothstep(.3,.7,edge);
	float hollow=1.;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if(lift.x+lift.y>0.){
		float stone=texture(alt_height,b).r;
		w=ground_mix(ground_colour.a,stone);
		hollow=mix(.81,1.06,smoothstep(.08,.6,mix(stone,texture(main_height,a).r,w)));
		float under=texture(ground_feet,wp.xz/feet_width+.5).g;
		hollow*=1.-mix(.44,.28,w)*under*under-mix(.13,.09,w)*under;
	}
#endif
	float litter_macro=smoothstep(.18,.82,wet_noise(wp.xz*.17+vec2(8.8,3.2)))*.46*smoothstep(.05,.42,w);
	vec3 m=ground_scan(main_albedo,main_scale,side).rgb;
	if(litter_macro>.005)m=mix(m,ground_scan(main_albedo,main_scale*.63,side).rgb,litter_macro);
	vec3 s=ground_scan(alt_albedo,alt_scale,side).rgb*alt_gain;
	// Gravel is compact volcanic shingle and fines, not a black/white
	// stipple. Retain scan hues, reduce extremes especially in the dry tread.
	float gl=dot(s,vec3(.2126,.7152,.0722));
	s=mix(s,vec3(gl*.90+.075),.28);
	s=mix(s,vec3(.27,.245,.215)*alt_gain,.22);
	vec3 tint=ground_colour.rgb;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Vertex colours are authored as sRGB; Compatibility uses them as they
	// are, Forward+ needs them linear or the whole ground washes out.
	tint=mix(pow((tint+.055)/1.055,vec3(2.4)),tint/12.92,lessThan(tint,vec3(.04045)));
	tint=mix(vec3(dot(tint,vec3(.2126,.7152,.0722))),tint,tint_saturation)*tint_gain;
#endif
	ALBEDO=mix(s,m,w)*tint*hollow;
	// Forest floor has a low but real diffuse return under shadows.
	// Do not fake a fill light: lift only very dark scan pixels, preserving
	// branch shadows and PBR lighting outside of the litter itself.
	float floor_luma=dot(ALBEDO,vec3(.2126,.7152,.0722));
	ALBEDO=mix(ALBEDO,ALBEDO+vec3(.035,.027,.019)*(1.-smoothstep(.025,.085,floor_luma)),w*.68);
	vec3 main_n=ground_scan(main_normal,main_scale,side).rgb;
	if(litter_macro>.005)main_n=mix(main_n,ground_scan(main_normal,main_scale*.63,side).rgb,litter_macro);
	NORMAL_MAP=mix(ground_scan(alt_normal,alt_scale,side).rgb,main_n,w);
	NORMAL_MAP_DEPTH=mix(.46,.69,w);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if(fuji_apron>.5){
		float d=wp.z-bank_edge(wp.x);
		float fill=smoothstep(.80,1.10,d)*(1.-smoothstep(1.38,1.93,d));
		// Fine compacted earth behind the coping, softly joining gravel;
		// no fresh white filler or a second coincident ground material.
		ALBEDO=mix(ALBEDO,ALBEDO*vec3(.69,.64,.56),fill*.57);
	}
#endif
	ROUGHNESS=mix(.93,.97,w);
	SPECULAR=sheen;
	if(use_arm){
		vec3 main_pbr=ground_scan(main_arm,main_scale,side).rgb;
		if(litter_macro>.005)main_pbr=mix(main_pbr,ground_scan(main_arm,main_scale*.63,side).rgb,litter_macro);
		vec3 arm=mix(ground_scan(alt_arm,alt_scale,side).rgb,main_pbr,w);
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
