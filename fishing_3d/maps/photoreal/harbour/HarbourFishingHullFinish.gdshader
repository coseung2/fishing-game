shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
// Preserve the exact existing boat wear; local moving hull frame, CC0 painted metal scan ONLY where streak/rub/tide masks already exist.
uniform vec4 pigment:source_color=vec4(.92,.90,.86,1.);
uniform vec4 bottom_paint:source_color=vec4(.24,.07,.05,1.);
uniform float boat_length=9.4;
uniform float boat_seed=71.;
uniform sampler2D gelcoat : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scan_mix=0.0;
uniform sampler2D rust_scan : source_color, filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D rust_normal : hint_normal, filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D rust_arm : filter_linear_mipmap_anisotropic,repeat_enable;
uniform float rust_mix=0.0;
varying vec3 lp;
varying vec3 ln;
varying vec3 bx;
varying vec3 by;
varying vec3 bz;
varying float world_y;
float h3(vec3 p){p=fract(p*.3183099+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float vn(vec3 p){
	vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(mix(h3(i),h3(i+vec3(1,0,0)),f.x),mix(h3(i+vec3(0,1,0)),h3(i+vec3(1,1,0)),f.x),f.y),
	       mix(mix(h3(i+vec3(0,0,1)),h3(i+vec3(1,0,1)),f.x),mix(h3(i+vec3(0,1,1)),h3(i+vec3(1,1,1)),f.x),f.y),f.z);
}
float fbm(vec3 p){return vn(p)*.55+vn(p*2.03+7.1)*.3+vn(p*4.13+13.7)*.15;}
float h2(vec2 q){vec3 a=fract(q.xyx*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}
float n2(vec2 q){vec2 i=floor(q),f=fract(q);f=f*f*(3.-2.*f);return mix(mix(h2(i),h2(i+vec2(1,0)),f.x),mix(h2(i+vec2(0,1)),h2(i+1.),f.x),f.y);}
float fbm2(vec2 q){return n2(q)*.53+n2(q*2.13+7.1)*.27+n2(q*4.37+3.3)*.13+n2(q*9.1)*.07;}
// A run of dirty water d metres under the edge it leaves (as BoatSkin's).
float drip(float x,float d,float wide,float chance,float seed){
	float cell=floor(x/wide);
	if(d<0.||h2(vec2(cell,seed))>chance)return 0.;
	float k=h2(vec2(cell,seed+7.));
	float len=.06+.70*k*k;
	float w=.010+.026*h2(vec2(cell,seed+13.));
	float at=(.2+.6*h2(vec2(cell,seed+3.)))*wide+.022*(n2(vec2(d*5.,cell+seed))-.5);
	float off=abs(x-cell*wide-at);
	return (1.-smoothstep(w*.25,w*(1.+.9*d/len),off))*(1.-smoothstep(len*.2,len,d))*smoothstep(0.,.018,d)*(.35+.65*k)*(.5+.5*n2(vec2(x*55.+seed,d*7.5)));
}
vec3 tri(sampler2D tex,vec3 p,vec3 w){return texture(tex,p.zy).rgb*w.x+texture(tex,p.xz).rgb*w.y+texture(tex,p.xy).rgb*w.z;}
void vertex(){
	lp=VERTEX;ln=NORMAL;
	bx=MODEL_MATRIX[0].xyz;by=MODEL_MATRIX[1].xyz;bz=MODEL_MATRIX[2].xyz;
	world_y=(MODEL_MATRIX*vec4(VERTEX,1.)).y;
}
void fragment(){
	if ((CAMERA_VISIBLE_LAYERS & 4u)==0u && world_y<-.035)discard;
	vec3 n=normalize(ln);
	vec3 w=pow(abs(n),vec3(4.));w/=max(dot(w,vec3(1.)),.0001);
	vec3 p=lp+vec3(boat_seed*.37,0.,boat_seed*.71);
	float grain=fbm(p*6.);
	float wet=1.-smoothstep(.07,.23,lp.y+.018*(grain-.5));
	float salt=(1.-smoothstep(.015,.075,abs(lp.y-.17+.025*(grain-.5))))*.37;
	float near_fender=min(abs(lp.z+boat_length*.08),abs(lp.z-boat_length*.27));
	float anchor=exp(-near_fender*near_fender*100.);
	float streak=anchor*(1.-smoothstep(.37,.72,lp.y))*(.22+.78*vn(p*vec3(8.,1.8,36.)));
	float uneven=smoothstep(.34,.75,fbm(p*vec3(3.,11.,2.5)));
	// Sea exposure is evaluated in the boat's frame at actual fender stations.
	float side=clamp(abs(n.x)*1.6,0.,1.);
	float vertical=lp.y-(.50+.07*sin(lp.z*1.2+boat_seed));
	float scuff=exp(-near_fender*near_fender*9.-vertical*vertical*13.)*side;
	float rust_veins=smoothstep(.42,.74,fbm(p*vec3(13.,2.2,44.)))*anchor*side*(1.-smoothstep(.28,.86,lp.y))*smoothstep(.02,.13,lp.y);
	float tide_grime=(1.-smoothstep(.06,.24,abs(lp.y-.10+.028*(grain-.5))))*side*smoothstep(.27,.66,fbm(p*vec3(11.,6.,2.4)));

	vec3 c=mix(bottom_paint.rgb,pigment.rgb,smoothstep(.07,.13,lp.y+.012*(grain-.5)));
	c*=mix(.9,1.04,grain);
	c=mix(c,c*vec3(.53,.61,.59),wet*.42);
	c=mix(c,c*vec3(.60,.40,.28),streak*.68*uneven);
	c=mix(c,vec3(.69,.67,.59),salt);
	c=mix(c,c*vec3(.46,.30,.17),rust_veins*.74);
	c=mix(c,mix(c*.60,vec3(.10,.09,.075),.4),scuff*(.30+.40*uneven));
	c=mix(c,c*vec3(.40,.47,.39),tide_grime*.42);
	float rough=.55+.15*uneven-.16*wet+.14*scuff+.10*rust_veins;
	// Years of deck water over the strake: a broken grey film, narrow runs under
	// it, rust from the stanchion feet, and weed in a fringe over the water.
	float along=clamp(lp.z/boat_length+.5,0.,1.);
	float under=.64+.62*pow(1.-along,2.4)+.06*along+.07*pow(1.-along,4.)-lp.y;
	vec2 wall=vec2(lp.z+boat_seed*3.1,lp.y);
	float speck=fbm2(wall*23.);
	float film=smoothstep(.45,.74,mix(fbm2(wall*1.1+5.),fbm2(vec2(wall.x*5.2,wall.y*.55)+31.),.55)+.42*(speck-.5)+.20*(n2(wall*70.)-.5))*side;
	float over=smoothstep(.12,.20,lp.y);
	c=mix(c,c*vec3(.70,.67,.58),film*over*.62);
	float runs=clamp(drip(wall.x,under,.17,.46,3.)+.8*drip(wall.x,under,.41,.60,34.)+.6*drip(wall.x+.07,under,.11,.30,57.),0.,1.)*side*over;
	c=mix(c,c*vec3(.52,.47,.38),runs*.72);
	float weep=clamp(drip(wall.x,under,.93,.62,71.)+.7*drip(wall.x+.4,under,1.37,.5,83.),0.,1.)*side*over;
	c=mix(c,vec3(.33,.155,.06),weep*.62);
	float weed=(1.-smoothstep(.10,.17+.10*n2(vec2(wall.x*7.,2.)),lp.y))*smoothstep(-.02,.05,lp.y)*side;
	c=mix(c,vec3(.075,.095,.040),weed*(.35+.45*speck));
	rough=mix(rough,.80,clamp(film*.5+runs+weep,0.,1.)*.6);
	if(scan_mix>0.){
		vec3 dp=lp*.8;
		float lum=dot(tri(gelcoat,dp,w),vec3(.299,.587,.114));
		c*=mix(1.,mix(.80,1.06,smoothstep(.055,.48,lum)),scan_mix);
		vec3 tx=texture(surface_normal,dp.zy).rgb*2.-1.;
		vec3 ty=texture(surface_normal,dp.xz).rgb*2.-1.;
		vec3 tz=texture(surface_normal,dp.xy).rgb*2.-1.;
		tx=vec3(tx.xy*.3+n.zy,abs(tx.z)*n.x);
		ty=vec3(ty.xy*.3+n.xz,abs(ty.z)*n.y);
		tz=vec3(tz.xy*.3+n.xy,abs(tz.z)*n.z);
		vec3 nn=normalize(mix(n,normalize(tx.zyx*w.x+ty.xzy*w.y+tz.xyz*w.z),scan_mix));
		NORMAL=normalize((VIEW_MATRIX*vec4(bx*nn.x+by*nn.y+bz*nn.z,0.)).xyz);
	}
	// FRP remains dielectric; real CC0 paint/rust scan modulates only stains.
	float mask=rust_mix*clamp(max(scuff*.7,max(rust_veins,tide_grime*.85)),0.,1.);
	if(mask>0.001){
		vec3 dp=p*2.1;
		vec3 rs=tri(rust_scan,dp,w);
		vec3 arm=tri(rust_arm,dp,w);
		float lum=dot(rs,vec3(.299,.587,.114));
		c=mix(c,c*(.52+.83*lum)*vec3(1.10,.91,.79),mask);
		rough=mix(rough,clamp(arm.g,.4,.9),mask);
		AO=mix(1.,arm.r,mask);
		vec3 tx=texture(rust_normal,dp.zy).rgb*2.-1.;
		vec3 ty=texture(rust_normal,dp.xz).rgb*2.-1.;
		vec3 tz=texture(rust_normal,dp.xy).rgb*2.-1.;
		tx=vec3(tx.xy*.30+n.zy,abs(tx.z)*n.x);
		ty=vec3(ty.xy*.30+n.xz,abs(ty.z)*n.y);
		tz=vec3(tz.xy*.30+n.xy,abs(tz.z)*n.z);
		vec3 nn=normalize(tx.zyx*w.x+ty.xzy*w.y+tz.xyz*w.z);
		NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(bx*nn.x+by*nn.y+bz*nn.z,0.)).xyz,mask));
	}
	// Small irregular barnacle caps around the antifouling waterline.
	float colony=smoothstep(.43,.68,fbm(p*vec3(9.,5.,9.)));
	vec3 grains=fract(lp*34.)-.5;
	float shell=1.-smoothstep(.13,.30,length(grains.yz));
	float shell_band=(1.-smoothstep(.08,.15,lp.y))*smoothstep(-.16,-.05,lp.y);
	c=mix(c,c*.70+vec3(.095,.075,.05),shell*shell_band*colony*side*.68*(1.-smoothstep(.012,.035,length(fwidth(lp)))));
	// (White gelcoat is .55 to .6 in full sun here; more only burns out.)
	ALBEDO=c*.62;ROUGHNESS=clamp(rough,.21,.82);METALLIC=0.;SPECULAR=.42;
}
