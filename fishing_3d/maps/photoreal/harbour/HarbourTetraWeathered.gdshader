shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
// Only Solbaram armour. Weathered concrete is charcoal/brown-grey below
// the swell, not a second luminous green filter under WaterReal.
uniform vec3 base_color:source_color=vec3(.36,.35,.32);
uniform float seed_value=60.;
uniform float detail_mix=0.;
uniform sampler2D detail_albedo:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D detail_normal:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D detail_arm:filter_linear_mipmap_anisotropic,repeat_enable;
varying vec3 wp;
varying vec3 wn;
varying vec3 unit_local;
varying vec3 unit_origin;
varying flat vec4 armour_style;
void vertex(){
	unit_local=VERTEX;
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);
	unit_origin=MODEL_MATRIX[3].xyz;
	armour_style=INSTANCE_CUSTOM;
}
float h(vec3 p){p=fract(p*.3183099+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float vn(vec3 p){
	vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),
	       mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z);
}
float fbm(vec3 p){return .55*vn(p)+.29*vn(2.03*p+7.1)+.16*vn(4.13*p+13.7);}
vec3 tri(sampler2D tex,vec3 p,vec3 w){return texture(tex,p.zy).rgb*w.x+texture(tex,p.xz).rgb*w.y+texture(tex,p.xy).rgb*w.z;}
#include "res://maps/photoreal/harbour/HarbourContactTide.gdshaderinc"
void fragment(){
	if(CAMERA_POSITION_WORLD.y<0.&&wp.y<0.)discard;
	// Mesh UV.x is a per-face material-role marker, not a texture coordinate.
	// glTF uses a single surface/material; separate closed colony meshes have
	// constant .5 (shell) or 1.0 (weed), concrete remains zero.
	if (UV.x>.25) {
		if (wp.y>=-.18) discard;
		float mottling=fbm(wp*49.);
		float depth_tint=mix(.30,.66,smoothstep(-1.25,-.18,wp.y));
		if (UV.x<.75){
			if (wp.y<-.72) discard;
			ALBEDO=mix(vec3(.095,.078,.052),vec3(.26,.23,.17),mottling)*depth_tint;
			ROUGHNESS=.84; SPECULAR=.19;
		} else {
			if (wp.y<-1.8) discard;
			ALBEDO=mix(vec3(.013,.024,.008),vec3(.052,.064,.021),mottling)*depth_tint;
			ROUGHNESS=.83; SPECULAR=.15;
		}
		METALLIC=0.; AO=.82; AO_LIGHT_AFFECT=.30;
	} else {
	vec3 n=normalize(wn);
	vec3 weights=pow(abs(n),vec3(4.));weights/=max(dot(weights,vec3(1.)),.0001);
	vec3 p=wp+vec3(seed_value*.37,0.,seed_value*.71);
	float style_on=step(.5,armour_style.w);
	p+=vec3(armour_style.z*5.7,0.,armour_style.z*9.1)*style_on;
	float broad=fbm(p*.48),grain=fbm(p*5.);
	vec3 dry=base_color*(.83+.35*broad)*(.92+.16*grain);
	float rough=.91;
	if(detail_mix>.01){
		vec3 dp=wp*.58;
		float lum=dot(tri(detail_albedo,dp,weights),vec3(.299,.587,.114));
		dry=mix(dry,base_color*(.40+1.85*lum)*(.85+.30*broad),detail_mix);
		vec3 arm=tri(detail_arm,dp,weights);
		AO=mix(1.,arm.r,detail_mix)*mix(.75,1.,COLOR.r);AO_LIGHT_AFFECT=.3;
		rough=mix(rough,clamp(arm.g,.79,.97),detail_mix);
		vec3 tx=texture(detail_normal,dp.zy).rgb*2.-1.;
		vec3 ty=texture(detail_normal,dp.xz).rgb*2.-1.;
		vec3 tz=texture(detail_normal,dp.xy).rgb*2.-1.;
		tx=vec3(tx.xy*.65+n.zy,abs(tx.z)*n.x);
		ty=vec3(ty.xy*.65+n.xz,abs(ty.z)*n.y);
		tz=vec3(tz.xy*.65+n.xy,abs(tz.z)*n.z);
		vec3 nn=normalize(tx.zyx*weights.x+ty.xzy*weights.y+tz.xyz*weights.z);
		NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(nn,0.)).xyz,.70*detail_mix));
	}
	if(detail_mix<=.01)AO=mix(.75,1.,COLOR.r);
	float wet_top=harbour_wet_width(wp);
	float wet=harbour_wet(wp);
	float under=1.-smoothstep(-.55,-.08,wp.y);
	float salt=smoothstep(0.,.25,wp.y-wet_top)*(1.-smoothstep(.25,1.0,wp.y-wet_top));
	float tone=h(floor(unit_origin*4.));
	dry*=mix(.84,1.12,tone)*mix(vec3(.93,.95,.98),vec3(1.06,.99,.91),tone);
	dry*=mix(1.,mix(.90,1.10,armour_style.x),style_on);
	float dirt=smoothstep(.41,.78,fbm(p*vec3(2.4,.6,2.4)));
	dry*=1.-.42*dirt;
	// GLB COLOR.a is a broad, continuous *intensity* field, not a baked stain
	// colour/edge or opacity. World-space multiscale noise breaks thresholds
	// independently of the vertex grid (same field at every LOD/camera).
	float stain_mask=clamp(COLOR.a,0.,1.);
	float stain_noise=fbm(p*vec3(5.3,1.4,5.3)+vec3(19.3,4.7,31.1));
	float stain_edge=smoothstep(.22,.83,stain_mask+.30*(stain_noise-.5));
	dry*=mix(vec3(1.),vec3(.70,.72,.71),stain_edge*.58);
	rough=mix(rough,.94,stain_edge*.20);
	// Rain runs down it: dark tears below every edge, and soot in the pits.
	float runs=smoothstep(.50,.80,vn(vec3(wp.x*3.4,wp.y*.35,wp.z*3.4)))*(1.-smoothstep(.35,.8,abs(n.y)));
	dry*=1.-.38*runs*smoothstep(.2,.6,broad);
	dry*=.86+.28*fbm(p*17.);
	// Years of spray leave a black film, thickest just above the tide and on
	// what faces the sky, worn off where the blocks catch the weather.
	float steep=1.-smoothstep(.45,.85,abs(n.y));
	// On the flanks it hangs in runs from the shoulder; on top it lies in the grain.
	float runny=fbm(p*vec3(5.2,.55,5.2)+31.);
	float speck=fbm(p*23.+3.);
	float film_at=mix(fbm(p*1.1+5.),runny,.62*steep)+.42*(speck-.5)+.20*(vn(p*70.)-.5)+.20*(1.-smoothstep(.1,1.9,wp.y-wet_top))+.34*(tone-.5)+.30*(vn(p*.42+9.)-.5);
	// Mostly a slow greying; only its thickest part is the black skin itself.
	float film=smoothstep(.10,.95,film_at);
	dry=mix(dry,dry*vec3(.56,.57,.56),film);
	dry=mix(dry,dry*vec3(.62,.62,.60),smoothstep(.62,.84,film_at));
	// Fine air voids and hairline crazing complement the larger geometric pores.
	float holes=smoothstep(.77,.86,vn(p*88.))*smoothstep(.35,.65,vn(p*3.1+19.));
	float hair=1.-smoothstep(.0,.016,abs(vn(p*vec3(1.9,1.4,1.9)+61.)-.5));
	dry*=1.-.27*holes;
	dry*=1.-.38*hair*smoothstep(.52,.70,vn(p*.9+88.));
	// Broken corners reveal sand and 4–15 mm coarse aggregate; only the
	// geometrically recessed/chipped surfaces carry this vertex mask.
	float exposed=1.-smoothstep(.45,.95,COLOR.g);
	// Former cap triangles had a constant .78 shade and .45 exposure,
	// including the shared centre. Actual chipped rim is continuous now.
	// The four Fudo leg axes below match the exact geometry; projection
	// confines exposure to the rim and organic aggregate breaks up its edge.
	if(COLOR.b<.5){
		vec3 cap_axis=vec3(0.,1.,0.);
		vec3 aa=normalize(vec3(.943,-.333,0.));
		vec3 bb=normalize(vec3(-.471,-.333,.816));
		vec3 cc=normalize(vec3(-.471,-.333,-.816));
		if(dot(unit_local,aa)>dot(unit_local,cap_axis))cap_axis=aa;
		if(dot(unit_local,bb)>dot(unit_local,cap_axis))cap_axis=bb;
		if(dot(unit_local,cc)>dot(unit_local,cap_axis))cap_axis=cc;
		float radial=length(unit_local-cap_axis*dot(unit_local,cap_axis));
		float rag=fbm(p*24.+vec3(13.,7.,2.));
		float damage=1.-smoothstep(.70,.995,COLOR.g);
		float rim=smoothstep(.082,.143,radial+.024*(rag-.5));
		float broken=smoothstep(.10,.68,damage+.32*(rag-.5));
		exposed=damage*rim*broken;
	}
	float grit=smoothstep(.48,.78,vn(p*95.))*smoothstep(.35,.63,vn(p*35.));
	dry=mix(dry,dry*mix(.60,1.45,grit),exposed*.78);
	rough=mix(rough,max(.83,rough),exposed*.55);
	dry=mix(dry,dry*1.16,salt*.36);
	// This harbour's sun is strong: pale concrete would burn out to white.
	dry*=.60;
	dry*=mix(.55,1.,COLOR.r);
	vec3 damp=dry*vec3(.43,.45,.41);
	// Above the tide's own line the swell throws spray: some blocks stand wet to
	// the shoulder while the next has dried, and it runs down in fingers.
	float thrown=.42+1.25*smoothstep(.30,.72,fbm(wp*vec3(.38,.0,.38)+63.))+.55*(fbm(p*vec3(3.6,.5,3.6)+11.)-.5)+.25*(speck-.5);
	float spray=1.-smoothstep(thrown-.30,thrown+.08,wp.y);
	wet=max(wet,spray*.86);
	vec3 col=mix(dry,damp,wet);
	// Mineral spray/shadow grime, distinct from submerged biological growth.
	float tar=spray*(1.-smoothstep(wet_top+.05,wet_top+.60,wp.y+.35*(runny-.5)))*smoothstep(.30,.62,fbm(p*5.5+47.));
	col=mix(col,col*vec3(.50,.53,.47),tar*.8);
	// Identical world wet boundary; material tint remains tied to scan.
	// Persistent bio-colonies are strictly below the nominal world sea level.
	// Never use local Y, instance rotation, camera, crest height or spray here.
	// Swell=.13m; Swell.gdshaderinc bounds |shape| <= 1.35,
	// so y<=-.18 is always submerged even at a trough.
	float submerged_growth=1.-smoothstep(-.25,-.18,wp.y);
	// The noise and the shell dots are read only in their bands at the waterline.
	float algae=submerged_growth*harbour_algae_band(wp);
	if(algae>0.)algae*=smoothstep(.23,.57,fbm(wp*vec3(2.0,1.35,2.0)+41.));
	float barnacle=submerged_growth*harbour_shell_band(wp);
	float foot=length(fwidth(wp));
	if(barnacle>0.&&foot<.034)barnacle*=harbour_shell_dots(wp,n,foot)*smoothstep(.32,.64,fbm(wp*vec3(3.3,2.4,3.3)+13.))*.75;
	else barnacle=0.;
	vec3 algae_tint=mix(vec3(.34,.60,.27),vec3(.48,.38,.19),smoothstep(.30,.70,grain));
	col=mix(col,col*algae_tint,algae*.88);
	col=mix(col,col*.72+vec3(.11,.086,.056)*(.72+.56*grain)*mix(.12,1.,smoothstep(-.12,.10,wp.y)),barnacle*.60);
	vec3 weed=mix(vec3(.008,.010,.003),vec3(.016,.010,.004),smoothstep(.35,.65,fbm(p*2.2)))*(.6+.8*fbm(p*19.));
	col=mix(col,weed*mix(1.,.45,1.-smoothstep(-1.4,-.2,wp.y)),under*.95*submerged_growth);
	// What is always under is grown over, and lit it would glow through the water.
	col*=mix(.32,1.,smoothstep(-.32,.02,wp.y));
	ALBEDO=col;
	// Concrete remains coarse even when damp; smooth, uniform wet plastic is wrong.
	ROUGHNESS=mix(clamp(rough,.80,.97),.68,wet);
	ROUGHNESS=mix(mix(ROUGHNESS,.73,algae),.90,under);
	SPECULAR=mix(.22,.16,wet)*(1.-.7*under);METALLIC=0.;
	}
}
