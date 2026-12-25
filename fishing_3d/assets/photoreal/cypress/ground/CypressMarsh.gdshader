shader_type spatial;
// renderer: forward_plus
render_mode cull_back;
#include "res://maps/Wind.gdshaderinc"
varying float head;
varying float blade_t;
varying vec3 local_p;
void vertex(){
	local_p=VERTEX;
	head=COLOR.a;
	blade_t=UV.y;
	vec3 root=MODEL_MATRIX[3].xyz;
	float length_m=max(length(MODEL_MATRIX[1].xyz),.1);
	vec2 push=wind_sway(root,1.2*length_m,TIME,2.55)*pow(max(VERTEX.y,0.),1.55)*.068;
	VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(push.x,-dot(push,push)*.2,push.y);
}
void fragment(){
	// Opaque, backed and folded leaves. Longitudinal ribs have actual extent
	// and fade at subpixel scale; no screen-space stipple or picture planes.
	float along=head>.37 ? local_p.y*80.0 : UV.x*8.+.14*sin(UV.y*11.);
	float limit=1.-smoothstep(.13,.48,fwidth(along));
	float ridge=.5+.5*cos(6.28318*along);
	float fib=head>.37 ? .09 : .064;
	vec3 c=COLOR.rgb*(1.+fib*(ridge-.5)*limit);
	ALBEDO=c;
	ROUGHNESS=head>.37 ? .84 : mix(.77,.57,clamp(blade_t,0.,1.));
	SPECULAR=head>.37 ? .18 : .28;
	BACKLIGHT=head>.37 ? vec3(0.) : c*.22;
}
