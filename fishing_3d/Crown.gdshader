shader_type spatial;
// Web tree crowns: crossed sheets cut from nature/trees.webp. They take the
// sun, the ambient and the shadows like everything else, so dusk, fog and
// weather darken and tint them with the land instead of leaving them as a
// flat bright layer. Light falls on a soft upward normal (a crown is round,
// not a sheet), tipped a little toward the side the sheet faces.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform sampler2D foliage : source_color,filter_linear_mipmap,repeat_disable;
uniform vec3 tint = vec3(.76,.86,.89);
uniform float gain = .74;
#include "res://maps/CrownSway.gdshaderinc"
varying float k;
void vertex(){
	vec3 p=MODEL_MATRIX[3].xyz;
	k=0.72+0.21*sin(p.x*29.+p.z);
	crown_sheet_view=crown_vertex(VERTEX,NORMAL,MODEL_MATRIX,MODELVIEW_MATRIX,TIME);
}
void fragment(){
	vec4 tex=texture(foliage,UV);
	// Sheets turned edge-on to the camera thin out, so the crossing never
	// shows as a hard fin.
	float edge=crown_edge(VIEW);
	if(tex.a<mix(.92,.48,smoothstep(.1,.4,edge)))discard;
	ALBEDO=tex.rgb*tint*k*(1.-.41*UV.y)*gain;
	vec3 side=normalize(crown_sheet_view);
	if(dot(side,VIEW)<0.)side=-side;
	NORMAL=normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz*.8+side*.45);
}
