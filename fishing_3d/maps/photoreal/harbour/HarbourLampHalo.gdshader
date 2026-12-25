shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_disabled,shadows_disabled,fog_disabled;
// The bloom of a harbour light in damp air, turned to whoever looks.
uniform vec3 colour:source_color=vec3(1.);
uniform float power=0.;
void vertex(){
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
	float r=length(UV*2.-1.);
	float core=exp(-r*r*90.)*3.2;
	float veil=exp(-r*7.)*.30*(1.-smoothstep(.7,1.,r));
	ALBEDO=(mix(colour,vec3(1.),.55*exp(-r*r*160.))*core+colour*veil)*power;
}
