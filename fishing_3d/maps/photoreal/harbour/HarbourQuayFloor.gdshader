shader_type spatial;
render_mode cull_disabled;
// Procedural coastal rock: porous basalt (or, with vesicles 0, plain rock),
// tinted by height above the sea. Below the swell line it is wet, dark and
// glossy with white barnacle specks; a little above, a salt-bleached band;
// higher up, pale and orange lichen in the hollows. Everything is computed
// in world space, so any rock mesh at any scale shares the same tide line.
uniform vec3 base_color : source_color = vec3(0.17, 0.17, 0.18);
// World height of the top of the wet band (the swell's reach).
uniform float wet_line = 0.35;
// 0 smooth rock .. 1 lava full of gas holes.
uniform float vesicles = 1.0;
// How much lichen grows on high, dry faces.
uniform float lichen = 0.4;
// Photoreal tier only: a scanned rock laid over the procedural one in world
// space (triplanar), giving real fracture detail, relief and roughness.
// 0 leaves the shader exactly as on the web.
uniform float detail_mix = 0.0;
uniform float detail_scale = 0.35;
uniform sampler2D detail_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_arm : filter_linear_mipmap, repeat_enable;
// Sea level where rock reaches down through it: the water's mirror looks up
// from below and must not see what is under the water (Ground.gdshader).
uniform float mirror_level = -10000.0;
// How thickly barnacles sit in the wet band.
uniform float barnacles = 1.0;
// Columnar lava (Columns.gd): how far each prism has its own shade (COLOR.r),
// and how rusty the rock weathers above the spray.
uniform float drums = 0.0;
// Cast concrete by the sea (Harbour.gd): how far rain, rust and algae have
// run down it and lain on it.
uniform float stain = 0.0;
uniform float rust = 0.0;
// Jeju column heads: COLOR.b marks the flat inner dish that stands full of water.
uniform float puddles = 0.0;
uniform sampler2D quay_marks : filter_linear_mipmap,repeat_disable;
// Civil layer is opt-in only for SolbaramQuayApron; all previous wear is preserved.
uniform float quay_civil_enabled=0.;
uniform vec4 quay_drain_x=vec4(7.8,14.8,24.8,33.8);
uniform float quay_drain_z=35.30;

// Marks are local to the actual Solbaram apron, no geometry or collision changes.
varying vec3 wp;
varying vec3 wn;
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);
}
float h(vec3 p){p=fract(p*.3183099+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float vn(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z);}
float fbm(vec3 p){float s=0.,a=.5;for(int k=0;k<4;k++){s+=a*vn(p);p*=2.03;a*=.5;}return s;}
// Distance to the nearest random cell point: small round pits (gas holes).
float pits(vec3 p){vec3 i=floor(p),f=fract(p);float d=1.;
	for(int x=-1;x<=1;x++)for(int y=-1;y<=1;y++)for(int z=-1;z<=1;z++){
		vec3 o=vec3(float(x),float(y),float(z));vec3 r=o+vec3(h(i+o),h(i+o+3.1),h(i+o+7.7))-f;d=min(d,dot(r,r));}
	return sqrt(d);}
// Whiteout-blended triplanar normal in world space.
vec3 tri_normal(vec3 p,vec3 n){
	vec3 w=pow(abs(n),vec3(4.));w/=w.x+w.y+w.z;
	vec3 tx=texture(detail_normal,p.zy).rgb*2.-1.;
	vec3 ty=texture(detail_normal,p.xz).rgb*2.-1.;
	vec3 tz=texture(detail_normal,p.xy).rgb*2.-1.;
	tx=vec3(tx.xy+n.zy,abs(tx.z)*n.x);
	ty=vec3(ty.xy+n.xz,abs(ty.z)*n.y);
	tz=vec3(tz.xy+n.xy,abs(tz.z)*n.z);
	return normalize(tx.zyx*w.x+ty.xzy*w.y+tz.xyz*w.z);
}
vec3 tri_normal_lod(vec3 p,vec3 n,float lod){
	vec3 w=pow(abs(n),vec3(4.));w/=w.x+w.y+w.z;
	vec3 tx=textureLod(detail_normal,p.zy,lod).rgb*2.-1.;
	vec3 ty=textureLod(detail_normal,p.xz,lod).rgb*2.-1.;
	vec3 tz=textureLod(detail_normal,p.xy,lod).rgb*2.-1.;
	tx=vec3(tx.xy+n.zy,abs(tx.z)*n.x);
	ty=vec3(ty.xy+n.xz,abs(ty.z)*n.y);
	tz=vec3(tz.xy+n.xy,abs(tz.z)*n.z);
	return normalize(tx.zyx*w.x+ty.xzy*w.y+tz.xyz*w.z);
}
vec3 tri(sampler2D s,vec3 p,vec3 n){
	vec3 w=pow(abs(n),vec3(4.));w/=w.x+w.y+w.z;
	return texture(s,p.zy).rgb*w.x+texture(s,p.xz).rgb*w.y+texture(s,p.xy).rgb*w.z;
}
#include "res://maps/photoreal/harbour/HarbourContactTide.gdshaderinc"

float quay_box_sdf(vec2 p,vec2 center,vec2 halfsize){
	vec2 q=abs(p-center)-halfsize;
	return length(max(q,vec2(0.)))+min(max(q.x,q.y),0.);
}
float quay_line(float d,float halfwidth,float aa){return smoothstep(-aa,aa,d+halfwidth)-smoothstep(-aa,aa,d-halfwidth);}
float quay_patch(float d,float aa){return 1.-smoothstep(-aa,aa,d);}
void fragment(){
	if(CAMERA_POSITION_WORLD.y<mirror_level&&wp.y<mirror_level)discard;
	float grain=fbm(wp*3.1);
	float broad=fbm(wp*.35);
	vec3 col=base_color*(.72+.5*grain)*(.85+.3*broad);
	// Gas holes of mixed sizes (about 3 mm to 4 cm), gathered in clumps and
	// absent on some faces: cut in with normals and shade only, not albedo.
	float cluster=0.;
	if(vesicles!=0.)cluster=smoothstep(.37,.59,fbm(wp*vec3(2.4,.9,2.4)+11.));
	float dense=smoothstep(.40,.55,broad+.22*(grain-.5));
	float hole=0.;
	float rim=0.;
	float p19=0.;
	if(drums>0.){
		float bare=smoothstep(.49,.64,fbm(wp*vec3(1.15,.8,1.15)+8.));
		float ves=vesicles*(1.-.88*bare);
		float p46=pits(wp*46.);
		p19=pits(wp*19.+2.);
		float p9=pits(wp*8.6+5.);
		float hs=1.-smoothstep(.145,.235,p46);
		float hm=1.-smoothstep(.123,.203,p19*1.15);
		float hl=1.-smoothstep(.14,.215,p9);
		float ws=cluster*(.55+.45*dense);
		float wm=cluster*(.40+.60*dense);
		float wl=cluster*dense;
		hole=clamp((hs*.45*ws+hm*.80*wm+hl*1.0*wl)*ves,0.,1.);
	}else if(vesicles*cluster!=0.){
		// Pits show only in clusters: 54 cells searched for nothing elsewhere.
		float pit=min(pits(wp*13.),pits(wp*5.3+2.)*1.6);
		hole=(1.-smoothstep(.1,.22,pit))*vesicles*cluster;
		rim=(1.-smoothstep(.22,.3,pit))*(1.-hole)*vesicles*cluster;
		col*=1.-hole*.6;
		col+=rim*.04;
	}
	float rough_scan=.92;
	float scan_lum=.25;
	if(detail_mix>0.){
		vec3 dp=wp*detail_scale;
		vec3 dn=normalize(wn);
		vec3 dc=tri(detail_albedo,dp,dn);
		// Keep the map's colour, take the scan's light and dark.
		float lum=dot(dc,vec3(.299,.587,.114));
		scan_lum=lum;
		// The scan is veined with pale quartz, and basalt never is.
		lum=mix(lum,min(lum,.17)+max(lum-.17,0.)*.22,drums);
		col=mix(col,base_color*(.30+2.3*lum)*(.85+.3*broad),detail_mix);
		vec3 arm=tri(detail_arm,dp,dn);
		AO=mix(1.,arm.r,detail_mix);
		AO_LIGHT_AFFECT=.3;
		rough_scan=mix(.92,arm.g,detail_mix);
		// Columns: keep the scan's rough rock normal, sampled at a lower mip so
		// its fine grain does not alias into scratched parallel lines, plus a
		// crisp procedural grain that does the close relief.
		float scan_n=detail_mix*mix(1.,.80,clamp(drums,0.,1.));
		if(scan_n>0.01){
			vec3 nw=tri_normal_lod(dp,dn,1.8);
			NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(nw,0.)).xyz,scan_n));
		}
		if(drums>0.){
			float micro=fbm(wp*vec3(7.,5.,7.))*.62+fbm(wp*vec3(23.,19.,23.)+4.)*.38;
			vec3 across=dFdx(VERTEX),along=dFdy(VERTEX);
			vec3 r1=cross(along,NORMAL),r2=cross(NORMAL,across);
			float det=dot(across,r1);
			vec3 ms=sign(det)*(dFdx(micro)*r1+dFdy(micro)*r2);
			NORMAL=normalize(abs(det)*NORMAL+ms*.024);
		}
	}
	// The scan has no gas holes of its own: cut them into it, as relief and
	// shade without piling dark pixels on the albedo.
	if(drums>0.){
		float near_eye=1.-smoothstep(10.,26.,length(VERTEX));
		vec3 across=dFdx(VERTEX),along=dFdy(VERTEX);
		vec3 r1=cross(along,NORMAL),r2=cross(NORMAL,across);
		float det=dot(across,r1);
		vec3 slope=sign(det)*(dFdx(hole)*r1+dFdy(hole)*r2);
		NORMAL=normalize(abs(det)*NORMAL+slope*.018*near_eye*drums);
		AO=mix(AO,AO*(1.-hole*.38),clamp(drums,0.,1.));
	}
	col*=1.-hole*.62*detail_mix*(1.-clamp(drums,0.,1.));
	ROUGHNESS=1.;
	float above=wp.y-wet_line;
	// No tide or spray stops at a ruled line.
	float ragg=0.;
	if(drums!=0.)ragg=drums*(fbm(wp*vec3(.5,0.,.5)+5.)-.47)*.95;
	if(drums>0.)above-=ragg;
	if(stain>0.){
		float flat_here=smoothstep(.6,.9,abs(wn.y));
		// Runs down the faces, longer than wide; ponds and tyre-black on the flats.
		float runs=fbm(vec3(wp.x*2.3,wp.y*.22+3.,wp.z*2.3))*.65+fbm(vec3(wp.x*7.,wp.y*.5,wp.z*7.)+9.)*.35;
		float ponds=fbm(wp*.55+31.)*.6+fbm(wp*2.1+5.)*.4;
		float dirt=smoothstep(.42,.72,mix(runs,ponds,flat_here));
		col*=1.-stain*.52*dirt;
		col=mix(col,col*vec3(1.0,.93,.80),stain*.5*smoothstep(.45,.7,fbm(wp*.8+77.)));
		float rusty=smoothstep(.66,.78,fbm(vec3(wp.x*1.7,wp.y*.16,wp.z*1.7)+51.))*(1.-flat_here);
		col=mix(col,col*vec3(1.05,.70,.45),stain*.55*rusty);
		// The grain of the sand in it.
		col*=.90+.20*h(floor(wp*260.));
		// Water-contact algae is handled once by the shared Solbaram tide
		// mask below, not by an independently shifted second band.
	}
	// Fresh basalt is all but black and its dust is grey: more contrast, less brown.
	col*=mix(1.,.68+.30*COLOR.r,drums);
	if(drums>0.){
		// Weathered by where it lies: bleached with salt and dust on its worn tops,
		// blotched with grey crusts, black where rain stands or runs down it.
		float top=smoothstep(.75,.97,wn.y);
		float worn=fbm(wp*vec3(.55,.3,.55)+17.);
		float blot=fbm(wp*vec3(2.6,1.2,2.6)+71.);
		col*=mix(1.,.80+.55*smoothstep(.25,.75,worn),drums*(.35+.65*top));
		col=mix(col,col*.52,drums*smoothstep(.55,.70,fbm(vec3(wp.x*3.1,wp.y*.35,wp.z*3.1)+33.))*(1.-.6*top));
		col=mix(col,vec3(.215,.212,.190)*(.6+.8*blot),drums*.32*top*smoothstep(.46,.68,blot)*smoothstep(.40,.60,worn)*smoothstep(.5,1.1,above));
	}
	col=mix(col,vec3(dot(col,vec3(.3,.6,.1)))*vec3(.97,1.,1.04),.6*drums);
	// Weathered red-brown spreads faintly over several slabs rather than one.
	float rust_reach=smoothstep(.65,1.7,above);
	if(rust*rust_reach!=0.){
		float rust_patch=fbm(wp*vec3(.13,.08,.13)+21.)*.70+broad*.30;
		float rust_mask=smoothstep(.46,.62,rust_patch);
		col=mix(col,mix(col*vec3(1.46,1.14,.90),col*vec3(1.32,1.09,.92)+vec3(.006,.002,0.),drums),rust*rust_mask*.92*rust_reach);
	}
	// All wall, armour and quay contact share one bounded world tide mask.
	float wet_top=harbour_wet_width(wp);
	float wet=harbour_wet(wp);
	// Only at the waterline: the noise is read only where the band is.
	float algae=harbour_algae_band(wp);
	if(algae>0.)algae*=smoothstep(.23,.57,fbm(wp*vec3(2.0,1.35,2.0)+41.));
	// The shell dots search 27 cells: only in their band, near enough to see.
	float barnacle=harbour_shell_band(wp);
	float foot=length(fwidth(wp));
	if(barnacle>0.&&foot<.034&&barnacles!=0.)barnacle*=harbour_shell_dots(wp,normalize(wn),foot)*smoothstep(.32,.64,fbm(wp*vec3(3.3,2.4,3.3)+13.))*barnacles;
	else barnacle=0.;
	// Salt-bleached band just above the wet strip, then lichen on upward faces.
	float salt=smoothstep(.0,.25,wp.y-wet_top)*(1.-smoothstep(.25,1.0,wp.y-wet_top));
	float up=clamp(wn.y,0.,1.);
	// Lichen starts a metre above the wet line: no noise for it below.
	float li=lichen*smoothstep(1.0,2.6,wp.y-wet_line);
	vec3 lichen_col=vec3(0.);
	if(li!=0.){
		li=li*smoothstep(.55,.8,fbm(wp*1.7+9.))*(.4+.6*up);
		li*=smoothstep(.40,.62,fbm(wp*13.+5.))*.8; // Crusts of a few centimetres, never a sheet.
		lichen_col=mix(vec3(.78,.74,.62),vec3(.78,.46,.18),smoothstep(.56,.72,fbm(wp*2.3)));
	}
	col=mix(col,col*1.2+vec3(.02),salt*.25);
	col=mix(col,lichen_col,li*.7);
	col=mix(col,col*vec3(.43,.45,.41),wet);
	vec3 algae_tint=mix(vec3(.34,.60,.27),vec3(.48,.38,.19),smoothstep(.30,.70,grain));
	col=mix(col,col*algae_tint,algae*.88);
	col=mix(col,col*.72+vec3(.11,.086,.056)*(.72+.56*grain),barnacle*.85);
	// Under water the rock keeps its own grain under a green-brown weed tint,
	// so submerged heads do not collapse into one flat teal polygon.
	float under=(1.-smoothstep(-.55,-.08,wp.y))*wet;
	vec3 weed_tint=mix(vec3(.18,.27,.13),vec3(.30,.24,.12),smoothstep(.30,.70,grain));
	col=mix(col,col*weed_tint*(.70+.90*scan_lum+.30*grain),under*.88);
	float wet_gloss=wet*(1.-.75*algae)*(1.-.6*under);
	// Standing water in the dished heads: flat dark mirror with sky gloss.
	float puddle=0.;
	if(puddles!=0.){
		float pb=COLOR.b+.28*(fbm(wp*vec3(17.,13.,17.))-.5);
		puddle=puddles*smoothstep(.28,.62,pb)*smoothstep(.12,.40,normalize(wn).y);
	}
	col=mix(col,vec3(.014,.018,.020),puddle*.60);
	ALBEDO=col;
	ROUGHNESS=mix(mix(rough_scan,mix(.52,.64,drums),algae),mix(.22,.30,drums),wet_gloss);
	ROUGHNESS=mix(ROUGHNESS,.96,under);
	ROUGHNESS=mix(ROUGHNESS,.55,puddle);
	SPECULAR=mix(mix(.35,.07,drums),mix(.68,.50,drums),wet_gloss)*(1.-.85*under);
	SPECULAR=mix(SPECULAR,.08,puddle);
	NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz,puddle*.4));
	if(stain>0.)SPECULAR=mix(.12,.3,wet)*(1.-under);
	// Only the horizontal working apron, no marked vertical quay wall.
	if(abs(wp.y-1.30)<.015&&normalize(wn).y>.96){
		vec2 u=(wp.xz-vec2(-2.,34.))/vec2(44.,8.);
		if(all(greaterThanEqual(u,vec2(0.)))&&all(lessThanEqual(u,vec2(1.)))){
			vec3 marks=texture(quay_marks,u).rgb;
			float damp=marks.r,oil=marks.g,scrub=marks.b;
			ALBEDO=mix(ALBEDO,ALBEDO*vec3(.52,.57,.60),damp*.74);
			ALBEDO=mix(ALBEDO,ALBEDO*vec3(.30,.26,.22),oil*.80);
			ALBEDO=mix(ALBEDO,ALBEDO*vec3(.94,.90,.82),scrub*.34);
			ROUGHNESS=mix(ROUGHNESS,.40,damp*.83);
			ROUGHNESS=mix(ROUGHNESS,.27,oil*.78);
			SPECULAR=max(SPECULAR,max(.34*damp,.43*oil));
			NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz,max(damp*.17,oil*.28)));
			// Fish boxes are hosed down at the edge and the water finds its way
			// back; carts have worn their two dark lines past the hall.
			float hosed=smoothstep(.50,.64,fbm(vec3(wp.x*.42,8.,wp.z*.75))+.16*(fbm(vec3(wp.xz*3.1,5.))-.5)+.16*(1.-smoothstep(34.6,37.4,wp.z)))*(1.-smoothstep(37.6,39.4,wp.z));
			float carts=0.;
			for(int k=0;k<3;k++){
				float way=36.9+.55*float(k)+.9*sin(wp.x*(.11+.03*float(k))+2.1*float(k));
				float off_=abs(abs(wp.z-way)-.29);
				carts=max(carts,(1.-smoothstep(.018,.050,off_+.03*(fbm(vec3(wp.xz*6.,float(k)))-.5)))*smoothstep(.38,.62,fbm(vec3(wp.x*.8,float(k)*7.,wp.z*2.))));
			}
			ALBEDO*=mix(vec3(1.),vec3(.60,.62,.62),hosed*.80);
			ALBEDO*=1.-.30*carts;
			ROUGHNESS=mix(ROUGHNESS,.46,hosed*.7);
			if(quay_civil_enabled>0.5){
				vec2 p=wp.xz;
				float aa=clamp(max(length(dFdx(p)),length(dFdy(p)))*.5,.0007,.12);
				// 4m x 4m poured bays: a regularly sawed transverse and
				// longitudinal layout. The mitred apron perimeter is not painted black.
				float jx=abs(mod(p.x+4.,4.)-2.);
				float jz=abs(p.y-38.);
				float jd=min(jx,jz);
				float edge=fbm(vec3(p*17.,4.));
				float joint=quay_line(jd+.002*(edge-.5),.008,aa)*(.72+.28*edge);
				float worn=quay_line(jd,.030+.012*edge,aa)*(1.-joint);
				// Sealed repairs where past slab distress reached a joint;
				// same original concrete scan, small differences in aggregate colour.
				float rep=min(quay_box_sdf(p,vec2(10.,38.0),vec2(1.10,.72)),
					min(quay_box_sdf(p,vec2(30.,38.0),vec2(.88,.98)),quay_box_sdf(p,vec2(18.,35.25),vec2(.64,.38))));
				rep+=(edge-.5)*.019;
				float patch=quay_patch(rep,aa);
				float patchedge=quay_line(rep,.007,aa);
				ALBEDO=mix(ALBEDO,ALBEDO*vec3(1.10,1.085,1.045),patch*.54);
				ALBEDO*=1.-worn*.17;
				ALBEDO*=1.-max(joint*.75,patchedge*.56);
				ROUGHNESS=mix(ROUGHNESS,.90,max(joint,patch*.34));
				// Seaward edge of the working strip. Segment ends exclude bollard paths;
				// unrestored yellow paint is weathered, not a luminous traffic line.
				float work=quay_line(p.y-35.76,.045,aa);
				work*=quay_patch(quay_box_sdf(p,vec2(19.0,35.76),vec2(15.,.08)),aa);
				work*=smoothstep(.38,.48,abs(mod(p.x+4.5,7.)-3.5));
				work*=smoothstep(.23,.54,fbm(vec3(p*12.,16.)));
				// One parallel vehicle lay-by at the clear eastern end: 6 x 2m.
				// No stalls in the sorting-floor or 2m breakwater approach.
				float park=quay_line(quay_box_sdf(p,vec2(38.2,40.25),vec2(3.,1.)),.04,aa);
				park*=smoothstep(.18,.55,fbm(vec3(p*14.,7.)));
				float paint_wear=1.-max(oil*.82,damp*.38);
				ALBEDO=mix(ALBEDO,vec3(.41,.32,.095)*(.68+.32*grain),work*paint_wear*.57);
				ALBEDO=mix(ALBEDO,vec3(.56,.55,.49)*(.72+.28*grain),park*paint_wear*.58);
				ROUGHNESS=mix(ROUGHNESS,.75,max(work,park)*.4);
				// Real cast-iron bars sit above these dark slots. No physical cut
				// through the slab (unchanged original collision/height).
				float dx=min(min(abs(p.x-quay_drain_x.x),abs(p.x-quay_drain_x.y)),
					min(abs(p.x-quay_drain_x.z),abs(p.x-quay_drain_x.w)));
				float slot=quay_patch(quay_box_sdf(vec2(dx,p.y),vec2(0.,quay_drain_z),vec2(.468,.208)),aa);
				float drain_d=length(vec2(dx*.56,p.y-quay_drain_z));
				float drain_edge=(1.-smoothstep(.26,.68,drain_d))*(.48+.52*edge);
				ALBEDO=mix(ALBEDO,ALBEDO*vec3(.72,.76,.72),drain_edge*.45);
				ALBEDO=mix(ALBEDO,vec3(.024,.026,.023)*( .76+.24*grain),slot*.97);
				ROUGHNESS=mix(ROUGHNESS,.82,slot);
				// Subtle recessed sealant normal, no vertex displacement.
				float recess=joint*.0018+patchedge*.0012;
				vec3 ac=dFdx(VERTEX),al=dFdy(VERTEX);
				vec3 r1=cross(al,NORMAL),r2=cross(NORMAL,ac);
				float det=dot(ac,r1);
				if(abs(det)>1e-8)NORMAL=normalize(abs(det)*NORMAL+sign(det)*(dFdx(recess)*r1+dFdy(recess)*r2));
			}
		}
	}
}
