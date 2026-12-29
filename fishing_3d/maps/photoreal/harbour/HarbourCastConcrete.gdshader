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
// Only east wall material opts in; original geometry normals exclude seaward sides.
uniform float inner_wall_fill : hint_range(0.0,1.0) = 0.0;
global uniform vec3 day_light;
global uniform float rain_wet;
// Jeju column heads: COLOR.b marks the flat inner dish that stands full of water.
uniform float puddles = 0.0;
// Where people stand to fish: groundbait trodden and dried on, water sloshed
// from the bucket, rain left lying in the low places.
uniform float traces = 0.0;
uniform vec4 pitch_0 = vec4(0.0);
uniform vec4 pitch_1 = vec4(0.0);
uniform vec4 pitch_2 = vec4(0.0);
uniform vec4 pitch_3 = vec4(0.0);
// A wall poured behind panels: their seams, tie holes, and the lime that
// weeps out of both.
uniform float forms = 0.0;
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
void fragment(){
	if(CAMERA_POSITION_WORLD.y<mirror_level&&wp.y<mirror_level)discard;
	float inner_face=clamp(inner_wall_fill,0.0,1.0)*smoothstep(.30,.90,-normalize(wn).x);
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
	if(drums!=0.)ragg+=drums*(fbm(wp*vec3(.5,0.,.5)+5.)-.47)*.95;
	if(stain!=0.)ragg+=stain*(fbm(wp*vec3(.45,0.,.75)+27.)-.5)*.32;
	if(drums>0. || stain>0.)above-=ragg;
	if(stain>0.){
		float flat_here=smoothstep(.6,.9,abs(wn.y));
		// Runs down the faces, longer than wide; ponds and tyre-black on the flats.
		float runs=fbm(vec3(wp.x*2.3,wp.y*.22+3.,wp.z*2.3))*.65+fbm(vec3(wp.x*7.,wp.y*.5,wp.z*7.)+9.)*.35;
		float ponds=fbm(wp*.55+31.)*.6+fbm(wp*2.1+5.)*.4;
		float dirt=smoothstep(.42,.72,mix(runs,ponds,flat_here));
		col*=1.-stain*.52*dirt;
		col=mix(col,col*vec3(1.0,.93,.80),stain*.5*smoothstep(.45,.7,fbm(wp*.8+77.)));
		float rusty=smoothstep(.55,.72,fbm(vec3(wp.x*1.7,wp.y*.16,wp.z*1.7)+51.))*(1.-flat_here);
		col=mix(col,col*vec3(1.05,.70,.45),stain*.68*rusty);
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
	// Where feet and weather go: a dark skin in ragged drifts, heavy in some
	// stretches and all but gone in others.
	if(stain>0.){
		float skin=fbm(wp*vec3(.62,.5,.62)+53.)+.40*(fbm(wp*17.+3.)-.5)+.18*(vn(wp*66.)-.5)+.10*(wn.y-.5);
		col*=mix(vec3(1.),vec3(.52,.515,.50),smoothstep(.46,.80,skin)*mix(.15,.95,smoothstep(.36,.66,fbm(wp*vec3(.13,.1,.13)+81.))));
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
	float lying=0.;
	if(traces>0.){
		float flat_top=smoothstep(.80,.96,normalize(wn).y);
		// Everything here lies on level tops.
		if(flat_top>0.){
			vec4 at4[4]=vec4[4](pitch_0,pitch_1,pitch_2,pitch_3);
			float grub=0.,slosh=0.;
			for(int k=0;k<4;k++){
				vec2 to=wp.xz-at4[k].xy;
				to.y*=.62;
				float far=length(to)/max(at4[k].z,.01)+.55*(fbm(vec3(wp.xz*2.6,at4[k].w))-.5);
				float near_=1.-smoothstep(.15,1.,far);
				float crumbs=smoothstep(.60,.78,vn(vec3(wp.xz*62.,at4[k].w))*.55+vn(vec3(wp.xz*23.,at4[k].w+3.))*.45+.26*near_-.10);
				float cake=smoothstep(.52,.74,fbm(vec3(wp.xz*7.5,at4[k].w+9.))+.30*near_-.12);
				grub=max(grub,near_*max(crumbs*.9,cake*.55));
				// It runs to the edge where it was thrown out.
				float run=1.-smoothstep(.10,.34,abs(wp.z-at4[k].y-.35-.12*sin(wp.x*4.+at4[k].w))+.22*(fbm(vec3(wp.xz*5.,at4[k].w+21.))-.5));
				slosh=max(slosh,run*smoothstep(at4[k].x-.35,at4[k].x+.1,wp.x)*.9);
			}
			grub*=flat_top*traces;slosh*=flat_top*traces;
			col=mix(col,mix(vec3(.115,.060,.038),vec3(.20,.125,.080),vn(vec3(wp.xz*90.,2.))),grub*.82);
			// Low places are the last to dry.
			float low=fbm(vec3(wp.x*.75,3.7,wp.z*.42))+.10*(fbm(vec3(wp.xz*6.,1.))-.5);
			float damp_=.55*smoothstep(.575,.625,low)*flat_top*traces;
			damp_=max(damp_,slosh);lying=slosh*.30;
			col*=mix(1.,.56,damp_);
			// Chewing gum, bait spots and trodden tar.
			float spots=smoothstep(.80,.86,vn(vec3(wp.xz*34.,41.)))*smoothstep(.45,.65,vn(vec3(wp.xz*1.3,17.)));
			col*=1.-.14*spots*flat_top*traces;
		}
	}
	if(forms>0.){
		float face=smoothstep(.75,.95,abs(normalize(wn).x));
		float topside=smoothstep(.75,.95,normalize(wn).y)*step(2.9,wp.y);
		// The cap's marks are on its x faces and its top edge only.
		if(face>0.||topside>0.){
			vec2 q=vec2(wp.z+.004*sin(wp.y*9.),wp.y);
			float panel_x=abs(fract(q.x/1.8+.5)-.5)*1.8;
			float seam=(1.-smoothstep(.003,.010,panel_x));
			float tone_=h(vec3(floor(q.x/1.8),4.,9.));
			vec2 tie=vec2(abs(fract(q.x/.9)-.5)*.9,abs(q.y-2.95));
			float hole=.6*(1.-smoothstep(.008,.014,length(tie)))*step(.45,h(vec3(floor(q.x/.9),7.,1.)));
			// Lime: pale curtains under seams and ties, thickest where they start.
			float down=2.95-q.y;
			float ragged=fbm(vec3(q.x*26.,q.y*2.2,2.));
			float run_=.18+.75*h(vec3(floor(q.x/.9),3.,8.));
			float curtain=smoothstep(.0,.05,down)*(1.-smoothstep(run_*.25,run_,down))*(1.-smoothstep(.0,.030+.10*down,tie.x+.10*(ragged-.42)))*step(.62,h(vec3(floor(q.x/.9),7.,5.)))*smoothstep(.30,.62,ragged);
			float lime=max(curtain,(1.-smoothstep(.0,.13,panel_x+.12*(ragged-.4)))*smoothstep(.50,.74,fbm(vec3(q.x*4.,q.y*1.1,8.)))*smoothstep(.30,.60,ragged)*.8);
			// Splash and boots along the foot, black damp under the coping.
			float foot=(1.-smoothstep(.0,.55,q.y-2.35+.35*(fbm(vec3(q.x*1.7,q.y*3.,5.))-.5)));
			col*=mix(1.,mix(.90,1.07,tone_),face*forms);
			col*=1.-.30*foot*face*forms;
			col=mix(col,vec3(.40,.39,.36)*(.85+.3*grain),lime*.16*face*forms);
			col*=1.-(.55*seam+.75*hole)*face*forms;
			// The arris along the top is knocked off in places, down to the stones.
			float crown=2.0+1.22;
			float lip=max(1.-smoothstep(.0,.11,crown-wp.y+.10*(fbm(vec3(wp.xz*vec2(9.,5.),2.))-.5))*face,0.)*face;
			float gone=lip*smoothstep(.54,.66,fbm(vec3(q.x*1.7,3.,1.))+.22*(fbm(vec3(q.x*13.,q.y*13.,4.))-.5));
			// Rough inside, a little darker than the skin: turned off the axes so no
			// lattice shows, and never paler than the wall round it.
			vec3 tw=mat3(vec3(.36,.48,-.80),vec3(-.80,.60,0.),vec3(.48,.64,.60))*wp;
			float grit=fbm(tw*31.)*.6+fbm(tw*83.+5.)*.4;
			col=mix(col,col*mix(.52,.98,smoothstep(.34,.64,grit)),gone*.9*forms);
			// Soot and black lichen run from the top in ragged tongues, and stand
			// on it where the wet stays.
			float tongue=smoothstep(.50,.72,fbm(vec3(q.x*2.1,q.y*.35,17.))+.10*(fbm(vec3(q.x*21.,q.y*4.,3.))-.5))*(1.-smoothstep(.12,.95,crown-wp.y+.4*(vn(vec3(q.x*3.3,8.,2.))-.5)));
			vec2 aslant=mat2(vec2(.8,.6),vec2(-.6,.8))*wp.xz;
			float crusts=smoothstep(.46,.72,fbm(vec3(aslant*vec2(3.1,2.3),29.)))*smoothstep(.36,.66,fbm(vec3(aslant*23.,3.)));
			col*=1.-.52*tongue*face*forms;
			col=mix(col,col*vec3(.42,.43,.40),crusts*topside*.75*forms);
		}
	}
	float cast_gain=mix(mix(.60,.78,wet),mix(.90,.78,wet),inner_face);
	vec3 joint_tint=mix(vec3(1.),COLOR.rgb,.65);
	ALBEDO=col*cast_gain*joint_tint;
	// Weak broad reflected daylight, never self-lit at night or submerged.
	if(inner_face>0.001){
		vec3 sky_fill=clamp(day_light,vec3(0.0),vec3(1.0));
		float daylight_fill=smoothstep(.16,.70,dot(sky_fill,vec3(.2126,.7152,.0722)));
		daylight_fill*=1.0-smoothstep(.10,.80,rain_wet);
		float height_fill=smoothstep(.04,.23,wp.y)*(1.0-.55*smoothstep(.25,3.2,wp.y));
		float bounce=inner_face*daylight_fill*height_fill*(1.0-.75*wet)*.46;
		EMISSION=min(col*joint_tint*vec3(.86,.95,1.0)*sky_fill*bounce,vec3(.075));
	}
	// Out of the moon a wall still has the whole night sky before it.
	float moonlit=1.-smoothstep(.10,.45,dot(clamp(day_light,vec3(0.),vec3(1.)),vec3(.2126,.7152,.0722)));
	EMISSION+=col*vec3(.55,.70,1.)*moonlit*.030*(.55+.45*normalize(wn).y);
	ROUGHNESS=mix(mix(rough_scan,mix(.52,.64,drums),algae),mix(.22,.30,drums),wet_gloss);
	ROUGHNESS=mix(ROUGHNESS,.96,under);
	ROUGHNESS=mix(ROUGHNESS,.55,puddle);
	ROUGHNESS=mix(ROUGHNESS,.09,lying);
	SPECULAR=mix(mix(.35,.07,drums),mix(.68,.50,drums),wet_gloss)*(1.-.85*under);
	SPECULAR=mix(SPECULAR,.08,puddle);
	NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz,puddle*.4));
	if(stain>0.)SPECULAR=mix(.12,.3,wet)*(1.-under);
}
