shader_type spatial;
// Photoreal tier's tree crowns: the same crossed sheets as Crown.gdshader,
// but lit. The atlas is baked in Blender from Poly Haven tree models
// (tools/blender/bake_tree_impostors.py): colour with the crown's own
// occlusion, and a camera-space normal per leaf, so each sheet takes the sun
// and the shade like the tree it was baked from. Leaf edges stay crisp with
// alpha-to-coverage under MSAA, and light shows through from behind.
render_mode cull_disabled, depth_prepass_alpha;
uniform sampler2D foliage : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D foliage_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
#include "res://maps/Wind.gdshaderinc"
varying float k;
void vertex(){
	vec3 p=MODEL_MATRIX[3].xyz;
	k=0.86+0.14*sin(p.x*29.+p.z);
	VERTEX.x+=sin(TIME*1.1+p.z*.4+VERTEX.y*3.)*.006*VERTEX.y;
	if(gust>0.){vec2 push=wind_push(p,TIME,1.)*VERTEX.y*VERTEX.y*.28;VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(push.x,0.,push.y);}
}
void fragment(){
	vec4 tex=texture(foliage,UV);
	ALBEDO=tex.rgb*tint*k;
	ALPHA=tex.a;
	ALPHA_SCISSOR_THRESHOLD=.45;
	ALPHA_ANTIALIASING_EDGE=.3;
	ALPHA_TEXTURE_COORDINATE=UV*vec2(textureSize(foliage,0));
	NORMAL_MAP=texture(foliage_normal,UV).rgb;
	NORMAL_MAP_DEPTH=1.;
	ROUGHNESS=.78;
	SPECULAR=.35;
	BACKLIGHT=tex.rgb*vec3(.55,.7,.35);
}
