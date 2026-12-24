shader_type spatial;
render_mode cull_back;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_arm : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 wn;
float h3(vec3 p){p=fract(p*.3183099+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float vn3(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(mix(h3(i),h3(i+vec3(1,0,0)),f.x),mix(h3(i+vec3(0,1,0)),h3(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(h3(i+vec3(0,0,1)),h3(i+vec3(1,0,1)),f.x),mix(h3(i+vec3(0,1,1)),h3(i+vec3(1,1,1)),f.x),f.y),f.z);}
float fbm3(vec3 p){float s=0.,a=.5;for(int k=0;k<3;k++){s+=a*vn3(p);p*=2.03;a*=.5;}return s;}
void vertex() {
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
vec3 triplanar(sampler2D tex,vec3 q,vec3 n) {
	vec3 w=pow(abs(n),vec3(4.));
	w/=max(w.x+w.y+w.z,.0001);
	return texture(tex,q.zy).rgb*w.x+texture(tex,q.xz).rgb*w.y+texture(tex,q.xy).rgb*w.z;
}
vec3 tri_normal(sampler2D tex,vec3 q,vec3 n) {
	vec3 w=pow(abs(n),vec3(4.));w/=max(w.x+w.y+w.z,.0001);
	vec3 tx=texture(tex,q.zy).rgb*2.-1.;
	vec3 ty=texture(tex,q.xz).rgb*2.-1.;
	vec3 tz=texture(tex,q.xy).rgb*2.-1.;
	tx=vec3(tx.xy+n.zy,abs(tx.z)*n.x);
	ty=vec3(ty.xy+n.xz,abs(ty.z)*n.y);
	tz=vec3(tz.xy+n.xy,abs(tz.z)*n.z);
	return normalize(tx.zyx*w.x+ty.xzy*w.y+tz.xyz*w.z);
}
void fragment() {
	if(CAMERA_POSITION_WORLD.y<0.0&&wp.y<0.0)discard;
	vec3 n=normalize(wn);
	// Beds dip obliquely and wander in thickness: shear the height coordinate
	// along x/z, then warp it so no horizontal stripe ever rings the island.
	float warp=fbm3(vec3(wp.x*.024+3.,wp.y*.045,wp.z*.024-7.))*5.5;
	float sl=wp.y+.44*wp.x-.27*wp.z+warp;
	float strata=fbm3(vec3(wp.x*.012+11.,sl*.17,wp.z*.012+5.));
	float seam=smoothstep(.50,.66,fbm3(vec3(wp.x*.018-4.,sl*.28+2.,wp.z*.018+7.)));
	float hold=texture(soil_albedo,wp.xz*.011+sl*.006).g+texture(soil_albedo,wp.zy*.031).g*.6;
	float veg_band=smoothstep(.40,.56,fbm3(vec3(wp.x*.016+7.,sl*.15+4.,wp.z*.016-3.)));
	float crown=smoothstep(24.,42.,wp.y);
	float green=max(COLOR.r*mix(.55,1.,crown)+.20*smoothstep(.33,.58,fbm3(vec3(wp.x*.014+7.,wp.y*.27,wp.z*.014)))*smoothstep(5.,19.,wp.y)*(1.-seam*.5),smoothstep(.08,.50,n.y+hold*.8-.12)*smoothstep(3.,10.,wp.y)*veg_band*.95);
	vec3 fine=wp*.31;
	vec3 broad=wp*.067;
	vec3 rock=mix(triplanar(rock_albedo,fine,n),triplanar(rock_albedo,broad,n),.42);
	rock*=mix(.50,1.24,smoothstep(.20,.78,strata));
	rock=mix(rock,rock*.28,seam*.80);
	vec3 soil=triplanar(soil_albedo,wp*.20,n);
	float rust=clamp((COLOR.g-.28)*.85,0.,.32)*smoothstep(2.,20.,wp.y);
	vec3 basalt=rock*mix(vec3(.27,.29,.33),vec3(.44,.33,.23),rust);
	// Soil/litter scan is a proxy for the evergreen slope surface, not leaf cards.
	vec3 grass=soil*vec3(.34,.47,.25);
	vec3 lit=mix(basalt*vec3(.50,.50,.52),grass*vec3(.70,.78,.52),green);
	vec3 arm=mix(triplanar(rock_arm,fine,n),triplanar(soil_arm,wp*.20,n),green);
	AO=mix(.72,1.,arm.r);
	// Sea air: distant islands lose a little contrast toward the horizon, but
	// stay dark volcanic rock, not white snow.
	float aerial=smoothstep(420.,1700.,distance(wp,CAMERA_POSITION_WORLD));
	vec3 haze=vec3(.055,.068,.080);
	ALBEDO=mix(lit,haze,aerial*.15);
	ROUGHNESS=clamp(mix(arm.g,.94,aerial*.6),.69,1.);
	SPECULAR=.22*(1.-.55*aerial);
	METALLIC=0.;
	vec3 detail=mix(tri_normal(rock_normal,fine,n),tri_normal(soil_normal,wp*.20,n),green);
	NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(normalize(detail),0.)).xyz,.42*(1.-.55*aerial)));
}
