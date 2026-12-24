shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Solbaram private painted pipe: corrosion begins at welded seams and
// wet baseplates, not equally through every square of the yellow enamel.
uniform sampler2D rust_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_scan : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_scan : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 pigment : source_color = vec4(0.89,0.76,0.16,1.0);
uniform float deck_y = 2.0;
uniform float first_post_z = 32.0;
varying vec3 wp;
varying vec3 wn;
float hash3(vec3 p){p=fract(p*.3183099+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float noise3(vec3 p){
	vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(mix(hash3(i),hash3(i+vec3(1,0,0)),f.x),mix(hash3(i+vec3(0,1,0)),hash3(i+vec3(1,1,0)),f.x),f.y),
	       mix(mix(hash3(i+vec3(0,0,1)),hash3(i+vec3(1,0,1)),f.x),mix(hash3(i+vec3(0,1,1)),hash3(i+vec3(1,1,1)),f.x),f.y),f.z);
}
vec3 sample_tri(sampler2D tex,vec3 p,vec3 w){return texture(tex,p.zy).rgb*w.x+texture(tex,p.xz).rgb*w.y+texture(tex,p.xy).rgb*w.z;}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);}
void fragment(){
	vec3 n=normalize(wn);
	vec3 w=pow(abs(n),vec3(4.));w/=max(dot(w,vec3(1.)),.0001);
	vec3 p=wp*4.2;
	float height=wp.y-deck_y;
	float bay=(first_post_z-wp.z)/2.5;
	float post_dist=abs(bay-round(bay))*2.5;
	float post_weather=hash3(vec3(round(bay),17.,11.));
	float footprint=length(fwidth(wp));
	float feather=max(.014,footprint);
	// Real post roots, handrail welds, underside condensation and
	// irregular lengthwise runs. Unrelated paint stays intact.
	float at_post=1.-smoothstep(.045,.13+feather,post_dist);
	float base=at_post*(1.-smoothstep(.04,.34+post_weather*.12,height));
	float weld_y=min(abs(height-.55),abs(height-1.02));
	float weld=at_post*(1.-smoothstep(.025,.072+feather,weld_y));
	float bands=noise3(vec3(wp.x*11.,wp.y*7.,wp.z*1.8)+vec3(31.));
	float underside=(1.-smoothstep(-.65,-.12,n.y))*smoothstep(.60,.85,bands);
	float patch=noise3(wp*vec3(19.,11.,8.)+vec3(7.));
	float exposed=clamp(max(base*(.50+.48*post_weather),max(weld*(.35+.57*post_weather),underside*.56)),0.,1.);
	float corrosion=smoothstep(.24,.66,exposed+patch*.22-.12);
	vec3 oxide=sample_tri(rust_scan,p,w);
	vec3 arm=sample_tri(arm_scan,p,w);
	float mottle=noise3(vec3(wp.x*3.,wp.y*7.,wp.z*.6));
	vec3 enamel=pigment.rgb*mix(.87,1.07,mottle);
	// Protect distant fine pits from aliasing but retain the broad rust.
	float fine=(1.-smoothstep(.012,.07,footprint));
	enamel*=1.+(noise3(wp*63.)-.5)*.07*fine;
	ALBEDO=mix(enamel,oxide*vec3(.94,.66,.46),corrosion);
	ROUGHNESS=mix(.48+.12*mottle,clamp(arm.g,.62,1.),corrosion);
	METALLIC=mix(.02,.08,corrosion);
	AO=mix(.95,arm.r,corrosion);
	// Actual scanned oxide relief with a much subtler variation on enamel.
	vec3 tx=texture(normal_scan,p.zy).rgb*2.-1.;
	vec3 ty=texture(normal_scan,p.xz).rgb*2.-1.;
	vec3 tz=texture(normal_scan,p.xy).rgb*2.-1.;
	float amount=mix(.12,.85,corrosion);
	tx=vec3(tx.xy*amount+n.zy,abs(tx.z)*n.x);
	ty=vec3(ty.xy*amount+n.xz,abs(ty.z)*n.y);
	tz=vec3(tz.xy*amount+n.xy,abs(tz.z)*n.z);
	vec3 nw=normalize(tx.zyx*w.x+ty.xzy*w.y+tz.xyz*w.z);
	NORMAL=normalize((VIEW_MATRIX*vec4(nw,0.)).xyz);
}
