shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx, depth_draw_opaque;
// Solbaram private painted mild steel pipes. World units are metres.
// The weathered enamel is diffuse and chalked; corrosion develops at
// actual saddle welds, post roots and intermittently under the rails.
uniform sampler2D rust_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_scan : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_scan : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 pigment : source_color = vec4(0.89,0.76,0.16,1.0);
global uniform vec3 day_light;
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
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);}
void fragment(){
	vec3 n=normalize(wn);
	vec3 w=pow(abs(n),vec3(4.));w/=max(dot(w,vec3(1.)),.0001);
	vec3 p=wp*4.2;
	float h=wp.y-deck_y;
	float bay=(first_post_z-wp.z)/2.5;
	float post_dist=abs(bay-round(bay))*2.5;
	float post_weather=hash3(vec3(round(bay),17.,11.));
	float footprint=length(fwidth(wp));
	float aa=max(.0025,footprint);
	float at_post=1.-smoothstep(.037,.096+aa,post_dist);
	float foot=at_post*(1.-smoothstep(.035,.23+post_weather*.12,h));
	float saddle_y=min(abs(h-.55),abs(h-1.02));
	float joint=at_post*(1.-smoothstep(.018,.054+aa,saddle_y));
	float longitudinal=noise3(vec3(wp.x*13.,wp.y*12.,wp.z*2.7)+vec3(31.));
	float condensation=(1.-smoothstep(-.70,-.10,n.y))*smoothstep(.57,.85,longitudinal);
	// Centimetre-scale clusters and millimetre-scale torn edges; no
	// repeating longitudinal rings on otherwise intact coating.
	float macro=noise3(wp*vec3(21.,20.,13.)+vec3(7.));
	float flake=noise3(wp*115.+vec3(39.));
	float edge_grit=noise3(wp*310.+vec3(9.));
	float fine=1.-smoothstep(.004,.027,footprint);
	float stress=max(foot*(.58+.36*post_weather),max(joint*(.54+.36*post_weather),condensation*.48));
	float field=stress*.78+macro*.29+(flake-.5)*.16*fine+(edge_grit-.5)*.046*fine;
	float fw=max(.018,fwidth(field));
	// Primer survives beyond the exposed-oxide island; the narrow
	// irregular shoulder is a paint-thickness lip, not a black outline.
	float primer=smoothstep(.46-fw,.46+fw,field);
	float corrosion=smoothstep(.65-fw,.65+fw,field);
	float flaked=max(0.,primer-corrosion);
	vec3 oxide=sample_tri(rust_scan,p,w);
	vec3 arm=sample_tri(arm_scan,p,w);
	float faded=noise3(vec3(wp.x*3.7,wp.y*11.,wp.z*.85)+vec3(3.));
	float chalk=noise3(wp*vec3(25.,31.,19.)+vec3(19.));
	float micro=(noise3(wp*218.)-.5)*fine;
	// 0.62 linear reflected pigment gain, calibrated for local 4.6
	// sun energy. Fading reduces saturation, not global exposure.
	vec3 enamel=pigment.rgb*.62*mix(.87,1.06,faded);
	float gray=dot(enamel,vec3(.2126,.7152,.0722));
	enamel=mix(enamel,vec3(gray),.09+.13*chalk);
	enamel*=1.+micro*.055;
	vec3 groundcoat=vec3(.152,.103,.050)*(0.82+macro*.27);
	vec3 oxidized=oxide*vec3(.63,.49,.35);
	ALBEDO=mix(mix(enamel,groundcoat,primer),oxidized,corrosion);
	// By moonlight the eye keeps the shape and loses the paint's colour.
	float moonlit=1.-smoothstep(.10,.45,dot(clamp(day_light,vec3(0.),vec3(1.)),vec3(.2126,.7152,.0722)));
	ALBEDO=mix(ALBEDO,vec3(dot(ALBEDO,vec3(.3,.59,.11)))*vec3(.62,.70,.80)*.42,moonlit*.52);
	ROUGHNESS=clamp(mix(.65+.19*chalk+.045*micro,.81+.13*macro,primer)+.035*flaked,0.,1.);
	ROUGHNESS=mix(ROUGHNESS,clamp(arm.g,.77,.99),corrosion);
	METALLIC=0.;
	SPECULAR=mix(.24,.13,primer);
	AO=mix(.98,max(.60,arm.r),corrosion);
	// Whiteout blend for existing scanned oxide; intact paint has only
	// subtle nonuniform relief. Chipped film is physically microns to
	// fractions of a millimetre, not centimetre displacement.
	vec3 tx=texture(normal_scan,p.zy).rgb*2.-1.;
	vec3 ty=texture(normal_scan,p.xz).rgb*2.-1.;
	vec3 tz=texture(normal_scan,p.xy).rgb*2.-1.;
	float amount=mix(.10,.68,corrosion);
	tx=vec3(tx.xy*amount+n.zy,abs(tx.z)*n.x);
	ty=vec3(ty.xy*amount+n.xz,abs(ty.z)*n.y);
	tz=vec3(tz.xy*amount+n.xy,abs(tz.z)*n.z);
	vec3 nw=normalize(tx.zyx*w.x+ty.xzy*w.y+tz.xyz*w.z);
	vec3 vn=normalize((VIEW_MATRIX*vec4(nw,0.)).xyz);
	// Derivative bump of real coating lip height; fades naturally
	// below pixel footprint and is capped to avoid specular sparkles.
	float relief=(.00018*(1.-primer)+.00007*flaked+.00004*micro)*fine;
	vec3 px=dFdx(VERTEX),py=dFdy(VERTEX);
	vec3 r1=cross(py,vn),r2=cross(vn,px);
	float det=dot(px,r1);
	vec3 grad=dFdx(relief)*r1+dFdy(relief)*r2;
	if(abs(det)>1.e-12) vn=normalize(vn-sign(det)*min(length(grad)/abs(det),.22)*grad/max(length(grad),1.e-10));
	NORMAL=vn;
}
