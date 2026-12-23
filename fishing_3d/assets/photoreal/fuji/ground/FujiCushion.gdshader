shader_type spatial;
// renderer: forward_plus
render_mode cull_back;
global uniform float rain_wet;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
varying vec3 local;
void vertex(){
	local=VERTEX;
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	p.y=ground_base(p.xz)+ground_lift(p.xz,3.3)+VERTEX.y*length(MODEL_MATRIX[1].xyz)-.003;
	VERTEX=(inverse(MODEL_MATRIX)*vec4(p,1.)).xyz;
}
void fragment(){
	// Measured colours from individual Moss 01 shoots, baked to closed geometry.
	// Core, radiating shoots and russet spore cases intercept light differently.
	float strand=smoothstep(.012,.076,local.y);
	float tonal=.93+.075*sin(local.x*78.+local.z*107.+local.y*19.);
	ALBEDO=COLOR.rgb*tonal*mix(.83,1.13,strand)*mix(1.,.82,rain_wet);
	BACKLIGHT=ALBEDO*.13*strand;
	ROUGHNESS=mix(.92-.09*strand,.65,rain_wet);
	SPECULAR=mix(.073,.15,rain_wet);
}
