shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
// The shore's granite over a boulder scan: the scan keeps its light and dark
// and a breath of its rust, the stone goes to the grey of the east coast, and
// the tide writes its bands across it at the height the sea stands.
global uniform float rain_wet;
uniform sampler2D albedo_map:source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map:hint_normal,filter_linear_mipmap_anisotropic;
uniform sampler2D arm_map:filter_linear_mipmap_anisotropic;
uniform float tone=1.;
varying vec3 wp;
varying vec3 wn;
float h2(vec2 q){vec3 a=fract(q.xyx*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}
float n2(vec2 q){vec2 i=floor(q),f=fract(q);f=f*f*(3.-2.*f);return mix(mix(h2(i),h2(i+vec2(1,0)),f.x),mix(h2(i+vec2(0,1)),h2(i+1.),f.x),f.y);}
float fbm(vec2 q){return n2(q)*.53+n2(q*2.13+7.1)*.27+n2(q*4.37+3.3)*.13+n2(q*9.1)*.07;}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize(mat3(MODEL_MATRIX)*NORMAL);}
void fragment(){
	if((CAMERA_VISIBLE_LAYERS&4u)==0u&&wp.y<-.035)discard;
	vec3 raw=texture(albedo_map,UV).rgb;
	vec3 arm=texture(arm_map,UV).rgb;
	float lum=dot(raw,vec3(.30,.59,.11));
	vec2 at=wp.xz*.8+wp.y*vec2(.7,.5);
	float big=fbm(at*1.3),fine=fbm(at*9.);
	vec3 c=mix(vec3(.050,.049,.046),vec3(.262,.247,.222),smoothstep(.02,.42,lum));
	c=mix(c,raw*vec3(.72,.80,.92),.20);
	// Feldspar and mica: a salt-and-pepper grain up close, gone at a distance.
	float px=length(fwidth(wp));
	c*=1.+(h2(floor(UV*900.))-.5)*.34*(1.-smoothstep(.002,.008,px));
	c*=(.80+.42*big)*tone;
	float y=wp.y+.16*(big-.5)+.07*(fine-.5);
	float under=1.-smoothstep(.02,.16,y);
	float damp=1.-smoothstep(.34,.70,y);
	float black=damp*(1.-under);
	c=mix(c,c*vec3(.30,.295,.27),damp*.92);
	c*=mix(1.,.14,under); // Drowned stone keeps its dark under clear water.
	c=mix(c,vec3(.022,.024,.018),black*smoothstep(.42,.62,fine+.2*big)*.65);
	float weed=under*smoothstep(.38,.60,fbm(at*4.2+7.))*smoothstep(-.35,.35,wn.y);
	c=mix(c,vec3(.016,.019,.008)*(.6+.8*fine),weed*.85);
	// Barnacles in crusts along the top of the wet.
	float crust=(1.-smoothstep(.0,.16,abs(y-.46)))*smoothstep(.50,.66,fbm(at*5.+21.));
	vec2 g=wp.xz*46.+wp.y*31.;
	float cap=1.-smoothstep(.16,.42,length(fract(g)-.5+.3*(vec2(h2(floor(g)),h2(floor(g)+7.))-.5)));
	c=mix(c,vec3(.36,.345,.31),crust*cap*.75*(1.-smoothstep(.004,.014,px)));
	// Sand lies in the lee at the foot of a dry stone.
	ALBEDO=c*mix(1.,.62,rain_wet);
	float rough=clamp(arm.g*.35+.58,.5,.95);
	rough=mix(rough,.40+.25*fine,damp*.8);
	rough=mix(rough,.30,under*.6);
	ROUGHNESS=mix(rough,.24,rain_wet*.7);
	SPECULAR=.42;METALLIC=0.;
	NORMAL_MAP=texture(normal_map,UV).rgb;NORMAL_MAP_DEPTH=1.15;
	AO=arm.r;AO_LIGHT_AFFECT=.25;
}
