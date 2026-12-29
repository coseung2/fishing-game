shader_type spatial;
render_mode cull_disabled;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
global uniform vec3 day_light;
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
uniform float alt_saturation=1.0;
uniform float main_saturation=1.0;
uniform float foot_gain=1.0;
uniform float night_soil=0.0;
// The main scan is loose litter over the other: leaf by leaf it thins out,
// the topmost staying longest, instead of ending at a line (0 off, 1 on).
uniform float strewn=0.0;
// Wet soil in the shade is dark, not a hole: what the blackest of it still
// gives back.
uniform vec3 blackest=vec3(0.);
// When 1, the night lift follows the main (wooded/grass) ground mask, so pale
// beach sand keeps its night darkness while the forest slope stays readable.
uniform float night_soil_w=0.0;
// When 1, fade the lift into the distance and cool its brown so far/open
// slopes stay dark under the moon while the ground at arm's reach stays read.
uniform float night_soil_far=0.0;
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
// How far soaked ground goes toward water's own shine: 0 stays as dull as dry.
uniform float wet_shine:hint_range(0.,1.)=.4;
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
// The bare ground's own sheen where it is not the turf's (below 0: the same).
uniform float alt_sheen=-1.;
// A sea beach: its shoreline z = strand.x + strand.y*sin(x*strand.z), as far
// east as strand.w. All nought: no beach, and nothing here is drawn.
uniform vec4 strand=vec4(0.);
// Opt in only on shallow sand shores: use the ground elevation for the lower
// wash zone, preserving the artist's upper-berm tracks and dune coordinates.
uniform float strand_grade=0.;
varying vec3 wp;
varying vec3 wn;
vec4 ground_scan(sampler2D scan,float scale,vec3 w){
	vec4 c=texture(scan,wp.xz*scale);
	if(steep>0.&&w.y<.995)c=c*w.y+texture(scan,wp.zy*scale)*w.x+texture(scan,wp.xy*scale)*w.z;
	return c;
}
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
// The same with the screen derivatives of wp handed in, so it can be read
// inside a branch only some pixels take.
vec4 ground_scan_grad(sampler2D scan,float scale,vec3 w,vec3 dx,vec3 dy){
	vec4 c=textureGrad(scan,wp.xz*scale,dx.xz*scale,dy.xz*scale);
	if(steep>0.&&w.y<.995)c=c*w.y+textureGrad(scan,wp.zy*scale,dx.zy*scale,dy.zy*scale)*w.x+textureGrad(scan,wp.xy*scale,dx.xy*scale,dy.xy*scale)*w.z;
	return c;
}
#endif
float wet_hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float wet_noise(vec2 p){
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(wet_hash(i),wet_hash(i+vec2(1.,0.)),f.x),mix(wet_hash(i+vec2(0.,1.)),wet_hash(i+vec2(1.,1.)),f.x),f.y);
}
// (Not wet_hash: its sine rounds differently on the two sides of a cell, and a
// slope taken from it breaks along the lattice.)
float strand_hash(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float strand_noise(vec2 p){
	vec2 i=floor(p);
	vec2 f=p-i;
	f=f*f*f*(f*(f*6.-15.)+10.);
	return mix(mix(strand_hash(i),strand_hash(i+vec2(1.,0.)),f.x),mix(strand_hash(i+vec2(0.,1.)),strand_hash(i+vec2(1.,1.)),f.x),f.y);
}
float strand_fbm(vec2 p){
	mat2 turn=mat2(vec2(.8,.6),vec2(-.6,.8));
	return strand_noise(p)*.55+strand_noise(turn*p*2.07+7.3)*.29+strand_noise(p*turn*4.31+3.1)*.16;
}
// How the sand lies, in metres: trodden and blown into soft hollows above the
// berm, rippled by the wind in patches, and the prints of two who walked by.
float strand_relief(vec2 p,float d,float near_eye){
	float dry=smoothstep(4.2,6.0,d);
	float h=0.;
	// Ripples, fine grain and footprints are nothing past 24 m (near_eye 0),
	// and the dry sand's own relief below 4.2 m from the water (dry 0).
	if(dry>0.){
		float fine=0.;
		if(near_eye>0.)fine=(strand_fbm(p*4.6+17.)-.5)*near_eye;
		h=dry*(.030*(strand_fbm(p*1.9)-.5)+.020*fine);
		if(near_eye>0.){
			// Wind ripples run in parallel ridges, broken into patches; the old warped
			// phase could close on itself and draw bullseye rings on dry sand.
			float wind=p.x*.55+p.y*.83;
			float ripple=sin(wind*11.5+1.2*strand_fbm(p*.35+31.)+.6*strand_fbm(p*1.7+12.));
			h+=dry*near_eye*.0027*ripple*smoothstep(.40,.64,strand_fbm(p*.45+50.))*smoothstep(.34,.62,strand_fbm(p*1.9+23.));
		}
	}
	if(near_eye<=0.)return h;
	for(int k=0;k<2;k++){
		float line=5.1+.9*float(k)+.7*sin(p.x*.21+float(k)*2.)+.35*sin(p.x*.57);
		float step_=.70+.06*float(k);
		float at=p.x/step_+.37*float(k);
		float i=floor(at);
		float side=mod(i,2.)*2.-1.;
		vec2 q=vec2((fract(at)-.5+.16*(strand_hash(vec2(i,3.))-.5))*step_,d-line-side*.095-.05*(strand_hash(vec2(i,9.))-.5));
		float foot=length(q*vec2(1.,2.5)*vec2(1.+.25*step(0.,q.x),1.))/.150;
		h-=.017*(1.-smoothstep(.45,1.05,foot))*near_eye;
		h+=.006*smoothstep(.8,1.1,foot)*(1.-smoothstep(1.1,1.7,foot))*near_eye;
	}
	return h;
}
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if(near_patch>0.){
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
#endif
	vec2 a=wp.xz*main_scale;
	vec2 b=wp.xz*alt_scale;
	vec3 side=pow(abs(normalize(wn)),vec3(5.));
	side/=side.x+side.y+side.z;
	float w=0.;
	float hollow=1.;
	bool relief=false;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	if(lift.x+lift.y>0.){
		relief=true;
		float stone=texture(alt_height,b).r;
		w=ground_mix(COLOR.a,stone);
		float leaf_h=texture(main_height,a).r;
		hollow=mix(.5,1.1,smoothstep(.08,.6,mix(stone,leaf_h,w)));
		if(strewn>0.){
			// How far a leaf lies above those round it, against how many lie here.
			float up=leaf_h-textureLod(main_height,a,5.).r;
			float bar=.078-(COLOR.a-.26)*.26;
			float one=smoothstep(bar-.016,bar+.016,up);
			float shade=smoothstep(bar-.055,bar,up)*(1.-one);
			float blur=smoothstep(2.,9.,length(fwidth(a))*1024.);
			float few=smoothstep(.04,.26,COLOR.a);
			one=mix(one,COLOR.a*COLOR.a*.95,blur)*few;
			w=mix(w,one,strewn);
			hollow=mix(hollow,mix(mix(.62,1.08,smoothstep(.1,.6,stone)),1.06,one)*(1.-.34*shade*(1.-blur)*few),strewn);
		}
		float under=clamp(texture(ground_feet,wp.xz/feet_width+.5).g*foot_gain,0.,1.);
		hollow*=1.-.5*under*under-.1*under;
	}
#endif
	if(!relief){
		// Without the relief's own blend, break the edge between the two up a
		// little with the textures themselves.
		float edge=COLOR.a+(texture(alt_albedo,b*.37).r-.5)*.35;
		w=smoothstep(.3,.7,edge);
	}
	// Most ground is all one layer or all the other: only what shows is read.
	vec3 m=vec3(0.), m_normal=vec3(0.), m_arm=vec3(0.);
	vec3 s=vec3(0.), s_normal=vec3(0.), s_arm=vec3(0.);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	vec3 dx=dFdx(wp), dy=dFdy(wp);
	if(w>0.){
		m=ground_scan_grad(main_albedo,main_scale,side,dx,dy).rgb;
		m_normal=ground_scan_grad(main_normal,main_scale,side,dx,dy).rgb;
		if(use_arm)m_arm=ground_scan_grad(main_arm,main_scale,side,dx,dy).rgb;
	}
	if(w<1.){
		s=ground_scan_grad(alt_albedo,alt_scale,side,dx,dy).rgb;
		s_normal=ground_scan_grad(alt_normal,alt_scale,side,dx,dy).rgb;
		if(use_arm)s_arm=ground_scan_grad(alt_arm,alt_scale,side,dx,dy).rgb;
	}
#else
	m=ground_scan(main_albedo,main_scale,side).rgb;
	m_normal=ground_scan(main_normal,main_scale,side).rgb;
	s=ground_scan(alt_albedo,alt_scale,side).rgb;
	s_normal=ground_scan(alt_normal,alt_scale,side).rgb;
	if(use_arm){
		m_arm=ground_scan(main_arm,main_scale,side).rgb;
		s_arm=ground_scan(alt_arm,alt_scale,side).rgb;
	}
#endif
	m=mix(vec3(dot(m,vec3(.2126,.7152,.0722))),m,main_saturation);
	s*=alt_gain;
	s=mix(vec3(dot(s,vec3(.2126,.7152,.0722))),s,alt_saturation);
	vec3 tint=COLOR.rgb;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Vertex colours are authored as sRGB; Compatibility uses them as they
	// are, Forward+ needs them linear or the whole ground washes out.
	tint=mix(pow((tint+.055)/1.055,vec3(2.4)),tint/12.92,lessThan(tint,vec3(.04045)));
	tint=mix(vec3(dot(tint,vec3(.2126,.7152,.0722))),tint,tint_saturation)*tint_gain;
#endif
	ALBEDO=mix(s,m,w)*tint*hollow;
	NORMAL_MAP=mix(s_normal,m_normal,w);
	ROUGHNESS=mix(.93,.97,w);
	SPECULAR=alt_sheen<0.?sheen:mix(alt_sheen,sheen,max(w,1.-smoothstep(-.3,0.,wp.y)));
	if(use_arm){
		vec3 arm=mix(s_arm,m_arm,w);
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
		SPECULAR=mix(SPECULAR,mix(SPECULAR,.5,wet_shine),max(wet,line*.6));
	}
	ALBEDO+=blackest*(1.-smoothstep(0.,.13,dot(ALBEDO,vec3(.2126,.7152,.0722))));
	if(strand.x!=0.&&wp.x<strand.w){
		float d=wp.z-strand.x-strand.y*sin(wp.x*strand.z);
		float on_sand=smoothstep(-.6,.2,d);
		if(strand_grade>0.){
			d=mix(wp.y/strand_grade,d,smoothstep(.5,1.0,wp.y));
			on_sand=smoothstep(-2.2,-.3,d);
		}
		float bare=(1.-w)*on_sand*(1.-smoothstep(strand.w-4.,strand.w,wp.x));
		if(bare>.01){
			float near_eye=1.-smoothstep(7.,24.,-VERTEX.z);
			float e=.016+.05*(1.-near_eye);
			float h0=strand_relief(wp.xz,d,near_eye);
			float hx=(strand_relief(wp.xz+vec2(e,0.),d,near_eye)-h0)/e;
			float hz=(strand_relief(wp.xz+vec2(0.,e),d+e,near_eye)-h0)/e;
			NORMAL_MAP.xy=clamp(NORMAL_MAP.xy+vec2(-hx,hz)*.62*bare,0.,1.);
			ALBEDO*=1.+clamp(h0*9.,-.16,.08)*bare;
			// Granite sand is grey and buff, coarser and darker in drifts.
			float grey=dot(ALBEDO,vec3(.3,.59,.11));
			float drift=strand_fbm(wp.xz*vec2(.22,.6)+9.);
			ALBEDO=mix(ALBEDO,vec3(grey)*vec3(1.17,1.01,.80),.48*bare);
			ALBEDO*=mix(1.,mix(.72,1.08,smoothstep(.30,.66,drift)),bare);
			// Packed smooth and dark by the last laps, drying up toward the berm; each
			// lap's reach drawn by a thread of grit.
			float cusp=.75*sin(wp.x*.33)+.9*(strand_fbm(vec2(wp.x*.55,2.))-.5);
			float damp_=1.-smoothstep(1.9,4.3,d-cusp+.7*(strand_fbm(wp.xz*vec2(.9,2.2))-.5));
			vec3 soaked=vec3(.50,.49,.48);
			ALBEDO*=mix(vec3(1.),soaked,damp_*bare);
			ROUGHNESS=mix(ROUGHNESS,.55,damp_*bare*.8);
			NORMAL_MAP.xy=mix(NORMAL_MAP.xy,vec2(.5),damp_*bare*.55);
			for(int k=0;k<4;k++){
				float reach=1.1+.82*float(k)+cusp*(.5+.2*float(k))+.55*sin(wp.x*(.61+.13*float(k))+float(k)*2.3)+.10*(strand_fbm(wp.xz*vec2(3.,1.)+float(k)*7.)-.5);
				float thread=(1.-smoothstep(.0,.030+.03*strand_noise(vec2(wp.x*2.,float(k))),abs(d-reach)))*smoothstep(.34,.60,strand_fbm(vec2(wp.x*2.6,float(k)*5.)));
				ALBEDO*=1.-.34*thread*bare;
			}
		}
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
	if(night_soil>0.0){
		float night=1.-smoothstep(.25,.75,dot(day_light,vec3(.333)));
		float soil_w=mix(1.,w,night_soil_w);
		float far_cut=mix(1.,1.-smoothstep(18.,60.,length(CAMERA_POSITION_WORLD-wp)),night_soil_far);
		float k=night*night_soil*soil_w*far_cut;
		// Wet soil by the water is lifted most; dry slopes would turn to ash.
		float dry=smoothstep(.45,1.5,wp.y);
		// The moon's blue turns brown earth to ash: its own hue is held against
		// it, and the lights and darks of the scan drawn together a little.
		float lum=dot(ALBEDO,vec3(.30,.55,.15));
		float drawn=mix(lum*1.45,.105,.34);
		// At arm's reach keep the forest floor's warm earth even when the far
		// open slopes cool to the moon; night_soil_far stays 0 elsewhere, so its
		// default expression is unchanged.
		float floor_near=1.-smoothstep(6.,18.,length(CAMERA_POSITION_WORLD-wp));
		vec3 soil_tint=mix(vec3(1.62,.90,.42),vec3(1.22,.92,.58),night_soil_far*(1.-.72*floor_near));
		ALBEDO=mix(ALBEDO,soil_tint*drawn,.72*k);
		ALBEDO*=mix(1.,mix(1.75,1.18,dry),k);
		ALBEDO*=mix(vec3(1.),vec3(1.22,1.10,1.04),floor_near*night_soil_far);
		SPECULAR*=mix(1.,.35,k);
		ROUGHNESS=mix(ROUGHNESS,max(ROUGHNESS,.75),k);
		// The moon grazes: full relief turns every clod into a black hole.
		NORMAL_MAP_DEPTH*=mix(1.,.72,k);
	}
}
