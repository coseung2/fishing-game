shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
// One finish of the inshore boat (tools/blender/harbour_skiff.py), in the
// boat's own metres. Its shelter and its worn edges were baked in Blender: dirt
// goes where the sky does not, paint is gone where hands and ropes have been.
global uniform float rain_wet;
uniform sampler2D wear_map:filter_linear_mipmap_anisotropic; // R open to the sky, G worn edges
uniform sampler2D stains:source_color,filter_linear_mipmap_anisotropic,repeat_enable,hint_default_white;
uniform vec3 paint:source_color=vec3(.6);
uniform vec3 under:source_color=vec3(.42,.41,.38); // what shows where the paint is gone
uniform float gloss=.42;
uniform float metal=0.;
uniform float dirt=1.;
uniform float chip=1.;
uniform float rust=0.;
uniform float hull=0.;
uniform float rope=0.;
uniform vec3 bottom:source_color=vec3(.24,.07,.05);
uniform vec3 stripe:source_color=vec3(.10,.22,.42);
uniform float seed=0.;
uniform float beads=0.; // floats strung along z: each has its own age
uniform float bump=0.; // metres of relief taken from the stain scan
uniform float told=0.; // 1: shelter and worn edges come in the vertex colour
varying vec3 lp;
varying vec3 ln;
varying float world_y;
float h2(vec2 q){vec3 a=fract(q.xyx*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}
float n2(vec2 q){vec2 i=floor(q),f=fract(q);f=f*f*(3.-2.*f);return mix(mix(h2(i),h2(i+vec2(1,0)),f.x),mix(h2(i+vec2(0,1)),h2(i+1.),f.x),f.y);}
float fbm(vec2 q){return n2(q)*.53+n2(q*2.13+7.1)*.27+n2(q*4.37+3.3)*.13+n2(q*9.1)*.07;}
float drip(float x,float d,float wide,float chance,float s){
	float cell=floor(x/wide);
	if(d<0.||h2(vec2(cell,s))>chance)return 0.;
	float k=h2(vec2(cell,s+7.));
	float len=.06+.55*k*k,w=.009+.024*h2(vec2(cell,s+13.));
	float at=(.2+.6*h2(vec2(cell,s+3.)))*wide+.022*(n2(vec2(d*5.,cell+s))-.5);
	return (1.-smoothstep(w*.25,w*(1.+.9*d/len),abs(x-cell*wide-at)))*(1.-smoothstep(len*.2,len,d))*smoothstep(0.,.018,d)*(.35+.65*k)*(.5+.5*n2(vec2(x*55.+s,d*7.5)));
}
void vertex(){lp=VERTEX;ln=NORMAL;world_y=(MODEL_MATRIX*vec4(VERTEX,1.)).y;}
void fragment(){
	if((CAMERA_VISIBLE_LAYERS&4u)==0u&&world_y<-.035)discard;
	vec3 n=normalize(ln);
	vec2 baked=told>.5?COLOR.rg:texture(wear_map,UV).rg;
	float open=baked.r,edge=baked.g;
	float side=1.-smoothstep(.45,.85,abs(n.y));
	float along=mix(lp.x,lp.z,step(abs(n.z),abs(n.x)))+seed*3.7+sign(n.x)*5.;
	vec2 wall=vec2(along,lp.y);
	vec2 at=mix(lp.xz+seed*3.7,wall,step(.5,side));
	float big=fbm(at*1.4),fine=fbm(at*11.),speck=n2(at*90.);
	vec3 c=paint;
	float rough=gloss+.16*(big-.5);
	if(beads>.5){
		float own=h2(vec2(floor(lp.z/.206+.3*sin(lp.z*3.)),sign(lp.x)+seed*5.));
		c=mix(c,vec3(dot(c,vec3(.3,.59,.11)))*vec3(1.15,1.02,.80),.65*own);
		c*=mix(.55,1.18,h2(vec2(own*91.,seed)));
		if(own>.93)c=vec3(.075,.10,.13);
	}
	// Sun-bleached above, thicker in the shade.
	float up=clamp(n.y,0.,1.);
	float pale=dot(c,vec3(.3,.59,.11));
	c=mix(c,mix(vec3(pale),c,.72)*1.10+.012,up*smoothstep(.30,.75,big)*.55*(1.-metal));
	c*=.93+.12*fine;
	if(hull>.5){
		float y=lp.y+.012*(n2(vec2(along*6.,3.))-.5);
		c=mix(c,stripe,1.-smoothstep(.165,.170,y));
		c=mix(c,bottom*(.8+.5*fine),1.-smoothstep(.115,.120,y));
	}
	// Feet, fish and hosing: a brown film in the corners, trodden in on the flats.
	float film=smoothstep(.42,.74,mix(big,fbm(vec2(wall.x*5.2,wall.y*.6)+31.),.55*side)+.40*(fine-.5)+.18*(speck-.5)+.42*(.62-open));
	c=mix(c,c*vec3(.56,.50,.40)+vec3(.010,.008,.004),film*dirt*.62);
	rough=mix(rough,.84,film*dirt*.6);
	float corner=1.-smoothstep(.12,.62,open+.16*(fine-.5));
	c=mix(c,c*vec3(.36,.32,.26),corner*dirt*.70);
	float mark=dot(texture(stains,at*.37+.13*seed).rgb,vec3(.3,.59,.11));
	c*=mix(1.,smoothstep(.10,.55,mark)*.30+.78,dirt*.7);
	if(hull>.5){
		float sheer=.76+.66*pow(smoothstep(.40,1.05,.5-lp.z/9.),1.25)-.10-lp.y;
		float runs=clamp(drip(along,sheer,.17,.5,3.)+.8*drip(along,sheer,.41,.6,34.),0.,1.)*side;
		c=mix(c,c*vec3(.50,.44,.34),runs*.75);
		float weep=drip(along,sheer,.97,.55,71.)*side;
		c=mix(c,vec3(.30,.14,.055),weep*.55);
		// Fender rub, salt and the weed's fringe at the water.
		float rub=smoothstep(.55,.75,fbm(vec2(along*1.1,lp.y*9.)))*smoothstep(.25,.45,lp.y)*(1.-smoothstep(.55,.72,lp.y))*side;
		c=mix(c,c*.62,rub*.35);
		float weed=(1.-smoothstep(.07,.13+.09*n2(vec2(along*7.,2.)),lp.y))*side;
		c=mix(c,vec3(.070,.088,.038),weed*(.30+.5*fine));
	}
	// Chips along the worn edges, a few across the open faces.
	float gone=smoothstep(.50,.66,edge*.75+.55*(fbm(at*26.)-.32)+.10*(speck-.5))*smoothstep(.12,.35,edge);
	gone=max(gone,smoothstep(.735,.76,fbm(at*17.+9.))*.8)*chip;
	c=mix(c,under*(.75+.5*speck),gone*.85);
	rough=mix(rough,.80,gone);
	float metallic=metal*(1.-gone*.3);
	if(rust>0.){
		float r=smoothstep(.48,.72,fbm(at*13.+4.)+.35*(1.-open)-.10)*rust;
		c=mix(c,mix(vec3(.20,.085,.032),vec3(.34,.17,.075),speck),r);
		rough=mix(rough,.90,r);metallic*=1.-r;
	}
	if(bump>0.){
		float hgt=(mark+.30*fine)*bump;
		vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
		vec3 r1=cross(dy,NORMAL),r2=cross(NORMAL,dx);
		float det=dot(dx,r1);
		vec3 grad=sign(det)*(dFdx(hgt)*r1+dFdy(hgt)*r2);
		NORMAL=normalize(abs(det)*NORMAL-grad*(1.-smoothstep(.004,.02,length(fwidth(lp)))));
	}
	if(rope>.5)c*=.72+.45*n2(lp.xz*160.+lp.y*90.);
	float wet=rain_wet*(.35+.65*up);
	ALBEDO=c*mix(1.,.70,wet*(1.-metal));
	ROUGHNESS=clamp(mix(rough,.16,wet*.8),.12,.95);
	METALLIC=metallic;SPECULAR=.45;
	AO=mix(1.,open,.85);AO_LIGHT_AFFECT=.12;
}
