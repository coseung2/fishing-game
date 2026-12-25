shader_type spatial;
// renderer: forward_plus
render_mode cull_back;
#include "res://maps/Wind.gdshaderinc"
varying float head;
varying float blade_t;
varying vec3 local_p;
float mh(vec3 p){ p=fract(p*.1031); p+=dot(p,p.zyx+31.32); return fract((p.x+p.y)*p.z); }
float mn(vec3 p){ vec3 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
	return mix(mix(mix(mh(i),mh(i+vec3(1,0,0)),f.x),mix(mh(i+vec3(0,1,0)),mh(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(mh(i+vec3(0,0,1)),mh(i+vec3(1,0,1)),f.x),mix(mh(i+vec3(0,1,1)),mh(i+vec3(1,1,1)),f.x),f.y),f.z); }
void vertex(){
	local_p=VERTEX;
	head=COLOR.a;
	blade_t=UV.y;
	vec3 root=MODEL_MATRIX[3].xyz;
	float length_m=max(length(MODEL_MATRIX[1].xyz),.1);
	vec2 push=wind_sway(root,1.2*length_m,TIME,2.55)*pow(max(VERTEX.y,0.),1.55)*.068;
	vec3 way=make_way(root,MAIN_CAM_INV_VIEW_MATRIX[3].xyz,VERTEX.y*length_m,1.0);
	VERTEX+=inverse(mat3(MODEL_MATRIX))*(vec3(push.x,-dot(push,push)*.2,push.y)+way);
}
void fragment(){
	// Opaque, backed and folded leaves. Longitudinal ribs have actual extent
	// and fade at subpixel scale; no screen-space stipple or picture planes.
	float along=head>.37 ? local_p.y*80.0 : UV.x*8.+.14*sin(UV.y*11.);
	float limit=1.-smoothstep(.13,.48,fwidth(along));
	float ridge=.5+.5*cos(6.28318*along);
	float fib=head>.37 ? .09 : .064;
	vec3 c=COLOR.rgb*(1.+fib*(ridge-.5)*limit);
	if(head>.37){
		// Packed seed down, not turned wood: fine velvet grain, worn paler
		// patches where the fluff lets go, and a soft light rim at the edge.
		float grain=mn(local_p*vec3(900.,420.,900.))*limit+.5*(1.-limit);
		float worn=smoothstep(.60,.86,mn(local_p*vec3(64.,30.,64.)));
		c=COLOR.rgb*vec3(.43,.38,.36)*(.74+.52*grain);
		c=mix(c,vec3(.150,.098,.058)*(.8+.4*grain),worn*.18);
		c+=vec3(.030,.021,.013)*pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.5);
	}
	ALBEDO=c;
	ROUGHNESS=head>.37 ? .97 : mix(.77,.57,clamp(blade_t,0.,1.));
	SPECULAR=head>.37 ? .06 : .28;
	BACKLIGHT=head>.37 ? vec3(0.) : c*.22;
}
