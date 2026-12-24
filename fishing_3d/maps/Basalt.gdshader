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
vec3 tri(sampler2D s,vec3 p,vec3 n){
	vec3 w=pow(abs(n),vec3(4.));w/=w.x+w.y+w.z;
	return texture(s,p.zy).rgb*w.x+texture(s,p.xz).rgb*w.y+texture(s,p.xy).rgb*w.z;
}
void fragment(){
	if(CAMERA_POSITION_WORLD.y<mirror_level&&wp.y<mirror_level)discard;
	float grain=fbm(wp*3.1);
	float broad=fbm(wp*.35);
	vec3 col=base_color*(.72+.5*grain)*(.85+.3*broad);
	// Gas holes: dark round pits with a lighter rim.
	// Gas holes of mixed sizes, scattered unevenly: some patches dense, some bare.
	float patchy=mix(smoothstep(.35,.65,fbm(wp*.9+4.)),smoothstep(.22,.50,fbm(wp*.9+4.)),step(.001,drums));
	float pit=drums>0.?min(pits(wp*33.),pits(wp*14.+2.)*1.45):min(pits(wp*13.),pits(wp*5.3+2.)*1.6);
	float hole=(1.-smoothstep(.1,.22,pit))*vesicles*patchy;
	float rim=(1.-smoothstep(.22,.3,pit))*(1.-hole)*vesicles*patchy*(1.-drums);
	col*=1.-hole*.6;
	col+=rim*.04;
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
		col=mix(col,base_color*(.35+2.6*lum)*(.85+.3*broad),detail_mix);
		vec3 arm=tri(detail_arm,dp,dn);
		AO=mix(1.,arm.r,detail_mix);
		AO_LIGHT_AFFECT=.3;
		rough_scan=mix(.92,arm.g,detail_mix);
		vec3 nw=tri_normal(dp,dn);
		NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(nw,0.)).xyz,detail_mix));
	}
	// The scan has no gas holes of its own: cut them into it.
	if(drums>0.){
		float near_eye=1.-smoothstep(5.,16.,length(VERTEX));
		float deep=(1.-smoothstep(.06,.26,pit))*vesicles*patchy*near_eye;
		vec3 across=dFdx(VERTEX),along=dFdy(VERTEX);
		vec3 r1=cross(along,NORMAL),r2=cross(NORMAL,across);
		float det=dot(across,r1);
		vec3 slope=sign(det)*(dFdx(deep)*r1+dFdy(deep)*r2);
		NORMAL=normalize(abs(det)*NORMAL+slope*.006*drums);
	}
	col*=1.-hole*.62*detail_mix;
	ROUGHNESS=1.;
	float above=wp.y-wet_line;
	// No tide or spray stops at a ruled line.
	if(drums>0.)above-=drums*((fbm(wp*vec3(.5,.0,.5)+5.)-.47)*1.1+(fbm(wp*vec3(2.7,.6,2.7)+8.)-.47)*.45);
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
	col*=mix(1.,.50+.42*COLOR.r,drums);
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
	col=mix(col,col*mix(vec3(1.55,1.16,.86),vec3(1.75,1.12,.80),drums)+vec3(.012,.004,0.),rust*smoothstep(.6,1.8,above)*smoothstep(mix(.35,.44,drums),mix(.62,.60,drums),fbm(wp*.7+21.)));
	// Wet band: darker and glossy, with barnacles near its top.
	float wet=(1.-smoothstep(-.15,.25,above));
	float barnacle=(1.-smoothstep(.17,.27,pits(wp*26.+3.)))*smoothstep(.46,.58,fbm(wp*1.9+13.))*smoothstep(-1.2,-.2,above)*wet;
	// Salt-bleached band just above the swell, then lichen on upward faces.
	float salt=smoothstep(-.1,.4,above)*(1.-smoothstep(.6,1.6,above));
	float up=clamp(wn.y,0.,1.);
	float li=lichen*smoothstep(1.,2.5,above)*smoothstep(.55,.8,fbm(wp*1.7+9.))*(.4+.6*up);
	vec3 lichen_col=mix(vec3(.78,.74,.62),vec3(.78,.46,.18),step(.62,fbm(wp*2.3)));
	col=mix(col,col*1.2+vec3(.02),salt*.3);
	col=mix(col,lichen_col,li*.75);
	col=mix(col,col*mix(.55,.56,drums),wet);
	col=mix(col,vec3(.30,.29,.26),barnacle*.5*barnacles);
	// Weed on what the swell washes, olive and brown, thickest just under the line.
	if(drums>0.){
		float weed=smoothstep(.40,.58,fbm(wp*vec3(1.9,1.1,1.9)+41.))*smoothstep(-1.4,-.5,above)*(1.-smoothstep(-.35,-.05,above));
		col=mix(col,mix(vec3(.030,.034,.010),vec3(.050,.030,.012),smoothstep(.4,.6,fbm(wp*3.3+2.)))*(.6+.9*grain),weed*.85*drums);
	}
	// Under water the rock wears a brown turf of weed and has no gloss.
	float under=(1.-smoothstep(-.55,-.08,above))*wet;
	col=mix(col,vec3(.020,.021,.015)*(.5+broad)*mix(1.,.25+3.4*scan_lum*(.5+grain),drums),under*.8);
	ALBEDO=col;
	ROUGHNESS=mix(mix(rough_scan,mix(.44,.58,drums),wet*(1.-barnacle)),.95,under);
	// Dry lava has no sheen: at .35 the sky's light on it outshone its own black.
	SPECULAR=mix(mix(.35,.07,drums),mix(.5,.2,drums),wet)*(1.-.9*under);
	if(stain>0.)SPECULAR=mix(.12,.3,wet)*(1.-under);
}
