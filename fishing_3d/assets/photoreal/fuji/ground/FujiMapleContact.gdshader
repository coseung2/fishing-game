shader_type spatial;
// renderer: forward_plus
// Contact silhouette is the real closed maple blade, not an atlas alpha.
render_mode blend_mix, unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform vec3 to_sun = vec3(.4,.6,.4);
uniform float sunlit = 1.0;
varying float high;
varying float near;
void vertex(){
	vec3 at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	high=max(VERTEX.y*length(MODEL_MATRIX[1].xyz),0.);
	at.xz-=to_sun.xz/max(to_sun.y,.3)*high*mix(.25,1.,sunlit);
	at.y=ground_base(at.xz)+.004+ground_lift(at.xz,3.);
	vec4 eye=VIEW_MATRIX*vec4(at,1.);
	near=1.-smoothstep(6.,9.,length(eye.xyz));
	eye.xyz*=1.-.009/max(length(eye.xyz),.2);
	POSITION=near>0.?PROJECTION_MATRIX*eye:vec4(0.,0.,-2.,1.);
}
void fragment(){
	ALBEDO=vec3(.022,.016,.011);
	ALPHA=mix(.72,.33,clamp(high/.035,0.,1.))*mix(.62,1.,sunlit)*near;
}
