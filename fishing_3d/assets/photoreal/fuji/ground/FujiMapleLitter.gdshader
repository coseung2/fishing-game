shader_type spatial;
// renderer: forward_plus
// Detached MomijiBlade closed solid follows the fine terrain without
// flattening its curled margin. No leaf silhouette from an alpha card.
render_mode cull_back, diffuse_burley;
global uniform float rain_wet;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform sampler2D tissue : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_detail : filter_linear_mipmap_anisotropic, repeat_enable;
varying flat float own;
void vertex() {
	vec3 at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float size=length(MODEL_MATRIX[1].xyz);
	at.y=ground_base(at.xz)+.009+ground_lift(at.xz,3.)+VERTEX.y*size;
	VERTEX=(inverse(MODEL_MATRIX)*vec4(at,1.)).xyz;
	own=fract(sin(dot(floor(MODEL_MATRIX[3].xz*17.),vec2(12.9898,78.233)))*43758.5453);
}
void fragment(){
	vec3 p=COLOR.rgb;
	p=mix(p,vec3(p.r*.86,p.g*1.53,p.b*.72),smoothstep(.28,.82,own));
	p*=mix(.52,.97,fract(own*13.91));
	ALBEDO=p*clamp(texture(tissue,UV).rgb*1.72,vec3(.65),vec3(1.26))*(1.-.25*rain_wet);
	vec3 d=texture(surface_detail,UV).rgb;
	vec2 xy=d.rg*2.-1.;
	NORMAL_MAP=vec3(xy*.5+.5,sqrt(max(0.,1.-dot(xy,xy)))*.5+.5);
	NORMAL_MAP_DEPTH=.28;
	ROUGHNESS=mix(clamp(d.b,.68,.98),.52,rain_wet);
	SPECULAR=mix(.035,.14,rain_wet);
	AO=.85;
}
