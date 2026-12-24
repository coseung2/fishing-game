shader_type spatial;
render_mode cull_disabled;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
// Casimbu material regions are analytic shore distances, not the metre-grid
// vertex alpha. Sand, gravels and outcropping stone form mixed riverbed bars;
// mineral soil with discontinuous litter dominates the dry wooded slope.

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
// The existing CC0 soil, silica and dark-rock scans are used as separate
// true PBR layers. In the woods, leaf litter is an accent rather than a
// very dark full-map carpet; in the water, silica remains the matrix.
uniform sampler2D beach_albedo:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D beach_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D beach_arm:filter_linear_mipmap_anisotropic,repeat_enable;
uniform float beach_scale=0.78;
uniform sampler2D soil_albedo:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_arm:filter_linear_mipmap_anisotropic,repeat_enable;
uniform float soil_scale=0.38;
uniform sampler2D rock_albedo:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D rock_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D rock_arm:filter_linear_mipmap_anisotropic,repeat_enable;
uniform float rock_scale=0.68;
float river_cx(float z){
    return 3.*sin(z*.028)+1.5*sin(z*.07+.9)+.018*pow(max(0.,z-52.),2.)-.02*pow(max(0.,-50.-z),2.);
}
float river_hw(float z){return 15.+2.5*sin(z*.05+.3);}
float shore_distance(vec2 p){return abs(p.x-river_cx(p.y))-river_hw(p.y);}
float beach_preference(vec2 p){
    if(p.x>river_cx(p.y)) return 0.;
    // Independent unequal tongues at the two transitions, not a symmetric
    // pale cone at each end of a uniform z-based beach mask.
    float d=max(shore_distance(p),0.);
    float upper=p.y+2.9*sin(d*.23+.9)+1.1*sin(d*.69+p.y*.09);
    float lower=p.y+4.1*sin(d*.17+2.5)+1.5*sin(d*.53+p.y*.13);
    return smoothstep(-29.,-13.,upper)*(1.-smoothstep(24.,43.,lower));
}
float sandbar(vec2 p){
    float d=shore_distance(p);
    return beach_preference(p)*smoothstep(-1.5,-.3,d)*(1.-smoothstep(8.,15.,d));
}
vec4 ground_regions(vec2 p){
    float d=shore_distance(p);
    float beach=beach_preference(p);
    float rough=0.72*sin(p.x*.58+p.y*.31)+0.41*sin(p.x*1.5-p.y*.84+1.3);
    float forest=smoothstep(mix(1.8,9.5,beach),mix(5.2,15.5,beach),d+rough);
    float bed=1.-smoothstep(-.45,.45,d);
    float rapid=1.-smoothstep(-27.,-16.,p.y);
    // Elongated deposits oriented down the river; bars are patchy across
    // the stream and change with channel station even at the same depth.
    float ribbon=.50+.26*sin(p.x*.69+p.y*.17)+.24*sin(p.x*1.48-p.y*.29+1.7);
    float cobble=smoothstep(.35,.72,ribbon);
    float sand_in_bed=mix(.86,.24,cobble)*mix(1.,.44,rapid);
    float sand=clamp(mix(beach*.94,sand_in_bed,bed),0.,1.);
    float stony=.50+.27*sin(p.x*.43+p.y*.20+2.0)+.23*sin(p.x*.96-p.y*.52);
    float rock=clamp((1.-sand)*mix(.12,.46,smoothstep(.4,.86,stony))*mix(1.-beach,.40+.6*rapid,bed),0.,1.-sand);
    return vec4(forest,(1.-forest)*sand,(1.-forest)*(1.-sand-rock),(1.-forest)*rock);
}
float litter_share(vec2 p){
    float patch=.5+.24*sin(p.x*.31+p.y*.28)+.16*sin(p.x*1.63-p.y*.92+1.3)+.10*sin(p.x*3.9+p.y*3.3);
    // At the end of the dry season the wood has dropped half its leaves.
    return mix(.48,.93,smoothstep(.22,.66,patch));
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
// Explicit gradients are derived before branches so that inactive material
// families need not sample maps and mosaic edges retain proper mip filtering.
vec4 ground_scan(sampler2D scan,float scale,vec3 w,vec3 dx,vec3 dy){
    vec4 c=textureGrad(scan,wp.xz*scale,dx.xz*scale,dy.xz*scale);
    if(steep>0.&&w.y<.995)c=c*w.y+
        textureGrad(scan,wp.zy*scale,dx.zy*scale,dy.zy*scale)*w.x+
        textureGrad(scan,wp.xy*scale,dx.xy*scale,dy.xy*scale)*w.z;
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
		wp.y=ground_base(wp.xz)+.004+min(.046,ground_lift(wp.xz,near_patch)*mix(1.,.12,sandbar(wp.xz)));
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
    vec4 regions=ground_regions(wp.xz);
    float forest=regions.x;
    vec3 dx=dFdx(wp), dy=dFdy(wp);
    float hollow=1.;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
    if(lift.x+lift.y>0.){
        float stone=texture(alt_height,b).r;
        hollow=mix(.5,1.1,smoothstep(.08,.6,mix(stone,texture(main_height,a).r,forest)));
        float under=texture(ground_feet,wp.xz/feet_width+.5).g;
        hollow*=1.-.5*under*under-.1*under;
    }
#endif
    vec3 tint=COLOR.rgb;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
    tint=mix(pow((tint+.055)/1.055,vec3(2.4)),tint/12.92,lessThan(tint,vec3(.04045)));
    tint=mix(vec3(dot(tint,vec3(.2126,.7152,.0722))),tint,tint_saturation)*tint_gain;
#endif
    // The old leaf .038 median reflectance was multiplied by a .14-.19
    // linear vertex tint, baked AO and hollow again. Keep this as a slight
    // colour/contact cue only; the actual soil scan supplies its reflectance.
    vec3 wooded_tint=mix(vec3(.96,.94,.87),clamp(tint,vec3(.10),vec3(1.0)),.18);
    vec3 mineral_tint=mix(vec3(.95,.92,.84),clamp(tint,vec3(.10),vec3(1.0)),.28);
    vec3 col=vec3(0.);
    vec3 normal_sum=vec3(0.);
    vec3 material_arm=vec3(0.);
    float sum=0.;
    if(regions.x>.001){
        float leaf=litter_share(wp.xz);
        vec3 bare=ground_scan(soil_albedo,soil_scale,side,dx,dy).rgb;
        vec3 litter=ground_scan(main_albedo,main_scale,side,dx,dy).rgb;
        col+=regions.x*mix(bare,litter,leaf)*wooded_tint*mix(1.,hollow,.20);
        normal_sum+=regions.x*mix(ground_scan(soil_normal,soil_scale,side,dx,dy).rgb,ground_scan(main_normal,main_scale,side,dx,dy).rgb,leaf);
        material_arm+=regions.x*mix(ground_scan(soil_arm,soil_scale,side,dx,dy).rgb,ground_scan(main_arm,main_scale,side,dx,dy).rgb,leaf);
        sum+=regions.x;
    }
    if(regions.y>.001){
        // Warm river sand, and dark where the falling river has only just left it.
        col+=regions.y*ground_scan(beach_albedo,beach_scale,side,dx,dy).rgb*mineral_tint*vec3(1.0,.87,.70)*mix(1.,hollow,.24);
        normal_sum+=regions.y*ground_scan(beach_normal,beach_scale,side,dx,dy).rgb;
        material_arm+=regions.y*ground_scan(beach_arm,beach_scale,side,dx,dy).rgb;
        sum+=regions.y;
    }
    if(regions.z>.001){
        col+=regions.z*ground_scan(alt_albedo,alt_scale,side,dx,dy).rgb*alt_gain*mineral_tint*mix(1.,hollow,.38);
        normal_sum+=regions.z*ground_scan(alt_normal,alt_scale,side,dx,dy).rgb;
        material_arm+=regions.z*ground_scan(alt_arm,alt_scale,side,dx,dy).rgb;
        sum+=regions.z;
    }
    if(regions.w>.001){
        col+=regions.w*ground_scan(rock_albedo,rock_scale,side,dx,dy).rgb*mineral_tint*1.16;
        normal_sum+=regions.w*ground_scan(rock_normal,rock_scale,side,dx,dy).rgb;
        material_arm+=regions.w*ground_scan(rock_arm,rock_scale,side,dx,dy).rgb;
        sum+=regions.w;
    }
    ALBEDO=col/max(sum,.001);
    NORMAL_MAP=normal_sum/max(sum,.001);
    NORMAL_MAP_DEPTH=mix(.52,.85,abs(normalize(wn).y));
    ROUGHNESS=mix(.93,.97,forest);
    SPECULAR=sheen;
    if(use_arm){
        vec3 arm=material_arm/max(sum,.001);
        AO=mix(1.,arm.r,mix(.82,.48,forest));
        AO_LIGHT_AFFECT=mix(.35,.22,forest);
        ROUGHNESS=arm.g;
    }
	{
		float away=shore_distance(wp.xz);
		float reach=1.7+1.5*wet_noise(wp.xz*.23)+.5*wet_noise(wp.xz*1.3);
		float damp=(1.-smoothstep(reach*.35,reach,away))*smoothstep(-.4,.05,away);
		ALBEDO*=mix(1.,.46,damp*regions.y);
		ALBEDO*=mix(1.,.72,damp*(regions.z+regions.w));
		ROUGHNESS=mix(ROUGHNESS,.52,damp*regions.y*.8);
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
