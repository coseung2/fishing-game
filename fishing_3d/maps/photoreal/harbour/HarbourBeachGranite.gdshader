shader_type spatial;
render_mode cull_back;

// Dark granite beach masses only; Poly Haven CC0 seaside_rock retained.
// Source-color samples are linear in Forward+. The scan's luminance and
// chroma survive a bounded 10–16% linear reflectance remap.
uniform sampler2D scan_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D scan_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D scan_arm : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);
}
float hash3(vec3 p){p=fract(p*.3183099+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float noise3(vec3 p){
	vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(mix(hash3(i),hash3(i+vec3(1,0,0)),f.x),mix(hash3(i+vec3(0,1,0)),hash3(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash3(i+vec3(0,0,1)),hash3(i+vec3(1,0,1)),f.x),mix(hash3(i+vec3(0,1,1)),hash3(i+vec3(1,1,1)),f.x),f.y),f.z);
}
vec3 weights(vec3 n){vec3 w=pow(abs(n),vec3(4.));return w/max(dot(w,vec3(1.)),.001);}
vec3 tri(sampler2D s,vec3 p,vec3 n){
	vec3 w=weights(n);
	return texture(s,p.zy).rgb*w.x+texture(s,p.xz).rgb*w.y+texture(s,p.xy).rgb*w.z;
}
vec3 tri_normal(vec3 p,vec3 n){
	vec3 w=weights(n);
	vec3 tx=texture(scan_normal,p.zy).rgb*2.-1.;
	vec3 ty=texture(scan_normal,p.xz).rgb*2.-1.;
	vec3 tz=texture(scan_normal,p.xy).rgb*2.-1.;
	tx=vec3(tx.xy+n.zy,abs(tx.z)*n.x);
	ty=vec3(ty.xy+n.xz,abs(ty.z)*n.y);
	tz=vec3(tz.xy+n.xy,abs(tz.z)*n.z);
	return normalize(tx.zyx*w.x+ty.xzy*w.y+tz.xyz*w.z);
}
void fragment(){
	if(CAMERA_POSITION_WORLD.y<0. && wp.y<0.)discard;
	vec3 n=normalize(wn);
	vec3 p=wp*.92;
	vec3 scan=tri(scan_albedo,p,n);
	const vec3 L=vec3(.2126,.7152,.0722);
	float lum=max(.0001,dot(scan,L));
	float broad=noise3(wp*.60);
	// Scan contrast plus slower mottling; bounded luminance not a flat tint.
	float reflectance=.10+.06*clamp(.72*smoothstep(.025,.38,lum)+.28*broad,0.,1.);
	vec3 tint=mix(vec3(1.),clamp(scan/lum,vec3(.65),vec3(1.35)),.34);
	tint/=max(.001,dot(tint,L));
	vec3 dry=tint*reflectance;
	// Ragged 30 cm splash band. Its upper bound is world-space, not local.
	float edge=.30+.035*(noise3(wp*vec3(2.,.10,2.))-.5);
	float wet=1.-smoothstep(edge-.07,edge,wp.y);
	float algae=(1.-smoothstep(.09,.22,wp.y))*smoothstep(-.30,-.06,wp.y)*smoothstep(.50,.78,noise3(wp*4.));
	vec3 wet_col=mix(dry*.25,vec3(.017,.023,.014),algae*.65);
	// Small pale barnacle mottles only inside spray band, never a salt-white stripe.
	float shell=smoothstep(.80,.93,noise3(wp*35.))*(1.-smoothstep(.07,.18,wp.y))*smoothstep(-.16,-.02,wp.y);
	wet_col=mix(wet_col,vec3(.15,.14,.12),shell*.35);
	ALBEDO=mix(dry,wet_col,wet);
	vec3 arm=tri(scan_arm,p,n);AO=arm.r;AO_LIGHT_AFFECT=.35;
	ROUGHNESS=mix(clamp(arm.g,.62,.98),mix(.30,.78,algae),wet);
	SPECULAR=mix(.24,.40,wet);
	METALLIC=0.;
	vec3 nw=tri_normal(p,n);
	NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(nw,0.)).xyz,.78));
}
