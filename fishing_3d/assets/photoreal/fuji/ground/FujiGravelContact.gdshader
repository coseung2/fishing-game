shader_type spatial;
// renderer: forward_plus
// One contact shadow per physical gravel stone; ellipse follows the actual
// scanned stone's oriented footprint and slopes with the same ground field.
render_mode blend_mix,unshaded,cull_back,depth_draw_never,shadows_disabled,fog_disabled;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
varying float fade;
void vertex(){
	vec3 at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec3 root=MODEL_MATRIX[3].xyz;
	float d=max(abs(root.x-ground_eye.x),abs(root.z-ground_eye.z));
	float lod=mix(2.3,5.2,smoothstep(4.83,5.12,d));
	at.y=ground_base(at.xz)+(1.-smoothstep(20.8,21.,d))*(.004+ground_lift(at.xz,lod))+.0011;
	vec4 eye=VIEW_MATRIX*vec4(at,1.);
	fade=1.-smoothstep(7.,13.,length(eye.xyz));
	eye.xyz*=1.-.003/max(.25,length(eye.xyz));
	POSITION=fade>0.?PROJECTION_MATRIX*eye:vec4(0.,0.,-2.,1.);
}
void fragment(){
	ALBEDO=vec3(.021,.017,.012);
	ALPHA=COLOR.a*fade*.78;
}
