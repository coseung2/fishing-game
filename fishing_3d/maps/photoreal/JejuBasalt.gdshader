shader_type spatial;
render_mode cull_disabled;
global uniform vec3 day_light;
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
// Far sea rocks calm their night response so they match the dark foreground.
uniform float night_calm = 0.0;
uniform float column_tone = 0.0;
// Columnar lava (Columns.gd): how far each prism has its own shade (COLOR.r),
// and how rusty the rock weathers above the spray.
uniform float drums = 0.0;
// Cast concrete by the sea (Harbour.gd): how far rain, rust and algae have
// run down it and lain on it.
uniform float stain = 0.0;
uniform float rust = 0.0;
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
// All pore profiles saturate by 0.30 cell radii. A feature is inside its
// own unit cell, so at each axis only the centre and at most one neighbour
// can contribute. Keep the original hash and arithmetic for every survivor.
float pore_cell_sq(vec3 i, vec3 f, vec3 o){
	vec3 r=o+vec3(h(i+o),h(i+o+3.1),h(i+o+7.7))-f;
	return dot(r,r);
}
float pits(vec3 p){
	vec3 i=floor(p),f=fract(p);
	vec3 side=step(vec3(0.5),f)*2.-1.;
	vec3 edge_dist=min(f,vec3(1.)-f);
	vec3 dx=vec3(side.x,0.,0.),dy=vec3(0.,side.y,0.),dz=vec3(0.,0.,side.z);
	float d=pore_cell_sq(i,f,vec3(0.));
	if(edge_dist.x<.31)d=min(d,pore_cell_sq(i,f,dx));
	if(edge_dist.y<.31)d=min(d,pore_cell_sq(i,f,dy));
	if(edge_dist.z<.31)d=min(d,pore_cell_sq(i,f,dz));
	if(edge_dist.x<.31 && edge_dist.y<.31)d=min(d,pore_cell_sq(i,f,dx+dy));
	if(edge_dist.x<.31 && edge_dist.z<.31)d=min(d,pore_cell_sq(i,f,dx+dz));
	if(edge_dist.y<.31 && edge_dist.z<.31)d=min(d,pore_cell_sq(i,f,dy+dz));
	if(edge_dist.x<.31 && edge_dist.y<.31 && edge_dist.z<.31)d=min(d,pore_cell_sq(i,f,dx+dy+dz));
	return sqrt(min(d,1.));
}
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
	vec3 tx=vec3(0.);
	if(w.x>0.)tx=textureLod(detail_normal,p.zy,lod).rgb*2.-1.;
	vec3 ty=vec3(0.);
	if(w.y>0.)ty=textureLod(detail_normal,p.xz,lod).rgb*2.-1.;
	vec3 tz=vec3(0.);
	if(w.z>0.)tz=textureLod(detail_normal,p.xy,lod).rgb*2.-1.;
	tx=vec3(tx.xy+n.zy,abs(tx.z)*n.x);
	ty=vec3(ty.xy+n.xz,abs(ty.z)*n.y);
	tz=vec3(tz.xy+n.xy,abs(tz.z)*n.z);
	return normalize(tx.zyx*w.x+ty.xzy*w.y+tz.xyz*w.z);
}
vec3 tri(sampler2D s,vec3 p,vec3 n){
	vec3 w=pow(abs(n),vec3(4.));w/=w.x+w.y+w.z;
	return texture(s,p.zy).rgb*w.x+texture(s,p.xz).rgb*w.y+texture(s,p.xy).rgb*w.z;
}
void fragment(){
	if(CAMERA_POSITION_WORLD.y<mirror_level&&wp.y<mirror_level)discard;
	float grain=fbm(wp*3.1);
	float broad=fbm(wp*.35);
	vec3 col=base_color*(.72+.5*grain)*(.85+.3*broad);
	// Gas holes of mixed sizes (about 3 mm to 4 cm), gathered in clumps and
	// absent on some faces: cut in with normals and shade only, not albedo.
	float hole=0.;
	float rim=0.;
	float p19=0.;
	if(drums>0. && vesicles!=0.){
		float cluster=smoothstep(.37,.59,fbm(wp*vec3(2.4,.9,2.4)+11.));
		float dense=smoothstep(.40,.55,broad+.22*(grain-.5));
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
	}else if(drums<=0. && vesicles!=0.){
		float pit=min(pits(wp*13.),pits(wp*5.3+2.)*1.6);
		float patchy=smoothstep(.35,.65,fbm(wp*.9+4.));
		hole=(1.-smoothstep(.1,.22,pit))*vesicles*patchy;
		rim=(1.-smoothstep(.22,.3,pit))*(1.-hole)*vesicles*patchy;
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
		// The scan is veined with pale quartz, and basalt never is. (Columns
		// only: painted walls and lighthouses wear this shader as well.)
		float dark=mix(lum,max(lum,.07),.35);
		dark=min(dark,.34);
		dark=min(dark,.17)+max(dark-.17,0.)*.22;
		col=mix(col,base_color*mix(.35+2.6*lum,.32+1.9*dark,clamp(drums,0.,1.))*(.85+.3*broad),detail_mix);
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
			NORMAL=normalize(abs(det)*NORMAL+ms*.036);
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
		NORMAL=normalize(abs(det)*NORMAL+slope*.009*near_eye*drums);
		AO=mix(AO,AO*(1.-hole*.38),clamp(drums,0.,1.));
	}
	col*=1.-hole*.62*detail_mix*(1.-clamp(drums,0.,1.));
	ROUGHNESS=1.;
	float above=wp.y-wet_line;
	// No tide or spray stops at a ruled line: the band wanders in height.
	float ragg=0.;
	if(drums!=0.)ragg=drums*((fbm(wp*vec3(.45,0.,.45)+5.)-.48)*1.10+(fbm(wp*vec3(1.7,0.,1.7)+2.)-.47)*.38);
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
		// Weed and slime from under the swell to a ragged line above it.
		float slime=1.-smoothstep(-.05,.34,wp.y-.34*fbm(vec3(wp.x*1.6,2.,wp.z*1.6))-.12*fbm(wp*6.));
		col=mix(col,vec3(.030,.042,.018)*(.6+.9*fbm(wp*5.)),stain*slime*.92*step(-40.,wet_line));
	}
	// Fresh basalt is all but black and its dust is grey: more contrast, less brown.
	col*=mix(1.,.68+.30*COLOR.r,drums);
	if(drums>0. && column_tone>0.5){
		float tone=clamp(COLOR.a,0.,1.);
		col*=mix(.75,1.25,tone);
		col*=mix(vec3(.95,1.0,1.06),vec3(1.06,1.01,.94),tone);
	}
	if(drums>0.){
		// Weathered by where it lies: bleached with salt and dust on its worn tops,
		// blotched with grey crusts, black where rain stands or runs down it.
		float top=smoothstep(.75,.97,wn.y);
		float worn=fbm(wp*vec3(.55,.3,.55)+17.);
		float blot=fbm(wp*vec3(2.6,1.2,2.6)+71.);
		col*=mix(1.,.75+.42*smoothstep(.25,.75,worn),drums*(.35+.65*top));
		col=mix(col,col*.52,drums*smoothstep(.55,.70,fbm(vec3(wp.x*3.1,wp.y*.35,wp.z*3.1)+33.))*(1.-.6*top));
		col=mix(col,vec3(.105,.102,.090)*(.6+.8*blot),drums*.26*top*smoothstep(.46,.68,blot)*smoothstep(.40,.60,worn)*smoothstep(.5,1.1,above));
	}
	col=mix(col,vec3(dot(col,vec3(.3,.6,.1)))*vec3(.97,1.,1.04),.6*drums);
	// Soft highlight shoulder BEFORE the side albedo lift: sunlit tops and
	// faces stay stone grey instead of blowing out to cream, without any hard
	// clamp on the colour.
	col=.06*(vec3(1.)-exp(-col/.06));
	// Vertical drum faces: the shaded ones are weathered paler in the albedo
	// only (no emission, nothing glows at night); sunlit ones keep their cap.
	float vertical=1.-smoothstep(.15,.65,abs(wn.y));
	if(vertical*drums!=0.)col*=1.+1.05*vertical*drums*(.6+.8*fbm(wp*vec3(1.6,.9,1.6)+27.));
	// Close to, a broken face is all pores and grit, not a cast one.
	float close=drums*vertical*(1.-smoothstep(5.,18.,length(VERTEX)));
	if(close!=0.)col*=1.+close*((fbm(wp*vec3(11.,9.,11.)+3.)-.47)*.95+(vn(wp*47.)-.5)*.40);
	col*=1.-close*.55*hole;
	// Horizontal break-lines on the shaft sides (r16 hcut, softened). Each
	// head gets its own phase (COLOR.r) plus a wandering noise offset, so the
	// joints never line up across neighbours into a grid.
	if(vertical*drums!=0. && length(VERTEX)<40.){
		float hj=abs(fract(wp.y*.96+COLOR.r*2.3+fbm(wp*vec3(.55,.28,.55)+13.)*1.2)-.5);
		float hcut=(1.-smoothstep(.03,.09,hj))*vertical*drums;
		col*=1.-.44*hcut*(1.-smoothstep(14.,40.,length(VERTEX))); // far off they would draw a grid
	}
	// Waterline rock is banded by real height above the sea: wet black up to
	// +.35 m, a ragged green-brown moss and barnacle belt from +.2 to +.9 m,
	// and dry grey above with only a faint red-brown oxide stain.
	float hb=wp.y+ragg*.45;
	float tide_on=step(0.,wet_line);
	float wet=0.,belt=0.,patch1=0.,mpatch=0.,algae=0.,barnacle=0.;
	// h,vn in [0,1]; four-octave fbm in [0,0.9375]. These bounds
	// strictly enclose every possible wet and growth band transition.
	if(tide_on>0. && hb<.75){
		if(hb<=.20){wet=1.;}
		else{
			float bound=fbm(wp*3.2+13.)+.42*(fbm(wp*23.+3.)-.5)+.20*(vn(wp*70.)-.5);
			float wet_top=.52+.22*(bound-.5);
			wet=(1.-smoothstep(wet_top-.12,wet_top+.06,hb));
		}
	}
	if(tide_on>0. && hb>-.02 && hb<1.65){
		float grain23_b=fbm(wp*23.+7.);
		float fine70=vn(wp*70.);
		float b1=fbm(wp*3.8+17.)+.42*(grain23_b-.5)+.20*(fine70-.5);
		float b2=fbm(wp*2.6+23.)+.42*(fbm(wp*23.+9.)-.5)+.20*(fine70-.5);
		float band_bot=.12+.16*(b1-.5);
		float band_top=1.35+.28*(b2-.5);
		belt=smoothstep(band_bot,band_bot+.14,hb)*(1.-smoothstep(band_top-.18,band_top+.08,hb));
		if(belt>0.){
			float belt_face=mix(.35,1.,smoothstep(.25,.7,wn.y));
			patch1=smoothstep(.26,.60,fbm(wp*vec3(1.8,1.0,1.8)+41.));
			float patch2=smoothstep(.40,.66,fbm(wp*vec3(2.4,1.2,2.4)+7.));
			// Break the belt in the same film_at way as the dry crusts, so a whole
			// head top never carries one flat painted green film.
			float mfilm=fbm(wp*6.4+3.)*.58+grain23_b*.28+fbm(wp*70.+2.)*.14+.12*(COLOR.r-.30);
			mpatch=smoothstep(.34,.54,mfilm);
			algae=belt*patch1*(.28+.72*mpatch)*(.35+.65*belt_face)*(.7+.3*grain);
			float bspecks=smoothstep(.80,.88,vn(wp*82.))*smoothstep(.50,.72,vn(wp*13.+3.));
			barnacle=bspecks*belt*patch2*barnacles*(.25+.75*belt_face);
		}
	}
	float up=clamp(wn.y,0.,1.);
	// Faint oxide on dry faces only, no strong warm wash.
	if(rust!=0. && hb>.92){
		float rust_patch=fbm(wp*vec3(.075,.05,.075)+21.)*.70+broad*.30;
		float rust_mask=smoothstep(.52,.70,rust_patch);
		col=mix(col,mix(col*vec3(1.20,1.06,.92),col*vec3(1.11,1.02,.93)+vec3(.004,.002,0.),drums),rust*rust_mask*.14*smoothstep(.92,1.25,hb));
	}
	if(lichen!=0. && wp.y-wet_line>1.2){
		float li=lichen*smoothstep(1.2,2.6,wp.y-wet_line)*smoothstep(.55,.8,fbm(wp*1.7+9.))*(.4+.6*up);
		vec3 lichen_col=mix(vec3(.105,.092,.068),vec3(.11,.062,.026),step(.62,fbm(wp*2.3)));
		col=mix(col,lichen_col,li*.18);
	}
	col=mix(col,vec3(.052,.053,.050)*(.75+.5*grain),drums*.16*smoothstep(.98,1.45,hb)*(.35+.65*up));
	col=mix(col,col*mix(.72,.66,drums),wet*(1.-.5*algae));
	vec3 algae_col=mix(vec3(.011,.013,.010),vec3(.024,.023,.017),smoothstep(.35,.65,grain));
	col=mix(col,algae_col*(.72+.65*grain),algae*.44);
	col=mix(col,mix(vec3(.011,.012,.010),vec3(.022,.021,.016),smoothstep(.3,.7,grain)),belt*patch1*mpatch*.09);
	col=mix(col,vec3(.090,.086,.076)*(.75+.5*grain),barnacle*.26);
	col=mix(col,vec3(.15,.14,.12)*(.75+.5*grain),barnacle*.12);
	// Three ragged film_at layers on dry rock: grey-white crustose lichen on
	// tops, a little orange/tan lichen on edges and tops, and red-brown oxide
	// and soil dust gathered in hollows and joints. Large blotches decide how
	// much each neighbourhood carries; mid (p*23) and fine (p*70) break the
	// edges into crumbs in one threshold.
	float above_ed=smoothstep(.90,1.12,hb)*tide_on;
	if(above_ed>0.){
		float topp=smoothstep(.30,.75,wn.y);
		float edge=1.-smoothstep(.22,.75,abs(wn.y));
		float clus=.55*smoothstep(.10,.55,fbm(wp*vec3(.075,.05,.075)+77.));
		float lf1=fbm(wp*7.2+5.)*.62+fbm(wp*23.+3.)*.28+fbm(wp*70.+9.)*.10+.16*(COLOR.r-.30);
		float lichen_g=smoothstep(.56,.68,lf1)*clus*above_ed*mix(.28,1.,topp);
		// All of it thins into the rock with distance, or it would crawl.
		float close_by=1.-smoothstep(14.,45.,length(VERTEX));
		col=mix(col,vec3(.128,.128,.116)*(.72+.40*grain),lichen_g*.50*mix(.35,1.,close_by));
		if(topp>0. && close_by>0.){
			float lf2=fbm(wp*11.+21.)*.60+fbm(wp*23.+11.)*.28+fbm(wp*70.+15.)*.12+.10*edge;
			float lichen_o=smoothstep(.70,.80,lf2)*above_ed*topp*close_by;
			col=mix(col,vec3(.105,.083,.042)*(.80+.30*grain),lichen_o*.40);
		}
		// Iron in the dry rock: a faint warmth lying in drifts metres across.
		float warm=smoothstep(.38,.68,fbm(wp*vec3(.42,.30,.42)+31.))*(.55+.45*smoothstep(.35,.65,fbm(wp*4.3+19.)));
		col*=mix(vec3(1.),vec3(1.24,1.03,.83),warm*above_ed*.75);
	}
	// Under water the rock sinks into a dark green-brown weed tone.
	float under=(1.-smoothstep(-.45,-.05,wp.y+ragg*.25))*wet;
	// Wet black waterline band (stone dark, not a mirror).
	col=mix(col,vec3(.007,.008,.009)*(.65+.55*grain),wet*.88*(1.-.5*under));
	col=mix(col,vec3(.012,.017,.013)*(.7+.7*grain),under*.94);
	float wet_gloss=wet*(1.-.55*algae)*(1.-.7*under);
	// Damp left in the dished heads of low, worn columns: dark and quiet. Not
	// open water: against the sun so small a pool is only a white scrap.
	float level_top=drums*smoothstep(.55,.85,wn.y)*(1.-under)*step(.001,COLOR.b)*(1.-smoothstep(16.,30.,length(VERTEX)));
	float puddle=0.;
	if(level_top!=0.){
		float pb=COLOR.b*.50+.50*fbm(wp*vec3(3.1,2.,3.1)+3.);
		puddle=smoothstep(.52,.68,pb)*level_top;
		col*=1.-.45*smoothstep(.46,.60,pb)*level_top; // damp round it
		col=mix(col,col*.55,puddle);
	}
	// Only the brightest dry stone loses its warm cast, so a sun-facing face
	// reads as neutral grey rock, not a cream slab.
	float hl=dot(col,vec3(.3,.6,.1));
	col=mix(col,vec3(hl),smoothstep(.03,.07,hl)*.5*(1.-wet));
	// Far sea rocks at night are exposed to the full moon and read pale next
	// to the shaded foreground; calm only those materials (night_calm).
	float night_n=1.-smoothstep(.08,.35,dot(day_light,vec3(.3,.6,.1)));
	col*=mix(1.,.40,night_calm*night_n);
	ALBEDO=col;
	// Damp rock catches light softly; only the tideline band is glossier, and
	// even there it stays stone, not foil.
	ROUGHNESS=mix(mix(max(rough_scan,.72),mix(.62,.72,drums),algae),mix(.74,.80,drums),wet_gloss);
	ROUGHNESS=mix(ROUGHNESS,.30,wet_gloss*(1.-.6*under));
	ROUGHNESS=mix(ROUGHNESS,.96,under);
	ROUGHNESS=mix(ROUGHNESS,.58,puddle);
	SPECULAR=mix(mix(.12,.025,drums),mix(.10,.08,drums),wet_gloss)*(1.-.85*under);
	SPECULAR=mix(SPECULAR,.24,wet_gloss*(1.-under));
	SPECULAR=mix(SPECULAR,.10,puddle);
	if(stain>0.)SPECULAR=mix(.12,.3,wet)*(1.-under);
}
