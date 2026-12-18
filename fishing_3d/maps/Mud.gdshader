shader_type spatial;
render_mode cull_disabled;
// West Sea mudflat at mid tide, in world space. Near the water the mud is
// soaked and glossy, so it mirrors the low sun; ripple marks run across it,
// crab and lugworm holes pock it, and shallow pools left by the ebb lie in
// its hollows, flat and bright. Higher up it dries paler and cracks, and on
// the marsh by the dike seepweed stains it red.
uniform vec3 wet_mud : source_color = vec3(0.17, 0.15, 0.13);
uniform vec3 dry_mud : source_color = vec3(0.36, 0.31, 0.26);
uniform vec3 marsh_red : source_color = vec3(0.42, 0.14, 0.11);
uniform vec3 pool_tint : source_color = vec3(0.55, 0.47, 0.40);
// World heights: below wet_top the mud is soaked; above dry_top it is dry.
uniform float wet_top = 0.12;
uniform float dry_top = 0.30;
// z beyond which (toward the dike) the marsh reddens.
uniform float marsh_z = 6.0;
// How mirror-like the soaked mud gets (1 = a sheet of water at a low sun).
uniform float gloss = 0.75;
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);}
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
float fbm(vec2 p){float s=0.,a=.5;for(int k=0;k<5;k++){s+=a*n(p);p*=2.07;a*=.5;}return s;}
void fragment(){
	vec2 p=wp.xz;
	float wet=1.-smoothstep(wet_top,dry_top,wp.y);
	// Ripple marks: bent crests a hand apart, stronger on the wetter mud.
	float bend=fbm(p*.08)*6.;
	float crest=sin(p.x*6.0+p.y*1.3+bend*3.);
	float ripple=smoothstep(.4,1.,crest)*(.4+.6*wet);
	// Pools: hollows that keep water, flat and mirror-bright.
	float pool=smoothstep(.62,.68,fbm(p*.11+3.))*wet;
	// Holes: crab burrows, each a dark dot with a pale rim of spoil.
	vec2 cell=floor(p*3.);
	vec2 f=fract(p*3.)-.5-(vec2(h(cell),h(cell+7.))-.5)*.6;
	float has=step(.72,h(cell+13.));
	float hole=has*(1.-smoothstep(.04,.08,length(f)));
	float spoil=has*(1.-smoothstep(.1,.16,length(f)))*(1.-hole);
	// Drying: pale crust and polygon cracks higher up.
	vec2 c2=fract(p*.7+fbm(p*.5))-.5;
	float crack=(1.-wet)*smoothstep(.47,.5,max(abs(c2.x),abs(c2.y)))*smoothstep(.3,.6,fbm(p*.3+8.));
	vec3 col=mix(dry_mud,wet_mud,wet)*(.85+.3*fbm(p*.7));
	col*=1.-ripple*.18;
	col=mix(col,marsh_red,smoothstep(marsh_z,marsh_z+8.,wp.z)*smoothstep(.3,.7,fbm(p*.25+1.))*.6*(1.-wet*.5));
	col=mix(col,col*.35,hole);
	col=mix(col,col*1.25,spoil*.6);
	col=mix(col,col*.6,crack);
	col=mix(col,pool_tint,pool*.7);
	ALBEDO=col;
	// Soaked mud is nearly a mirror at a low sun; pools more so.
	ROUGHNESS=mix(.9,mix(.9,.22,gloss),wet*(1.-ripple*.6))*(1.-pool*.85)+pool*.06;
	SPECULAR=mix(.25,.25+.35*gloss,max(wet*(1.-ripple*.5),pool));
	METALLIC=0.;
}
