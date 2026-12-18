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
// Autumn: green leaf pixels take this colour, keeping their light and dark;
// trunks and branches (not green) keep the bake's colour.
uniform vec3 recolor : source_color = vec3(1.0);
uniform float recolor_amount = 0.0;
#include "res://maps/CrownSway.gdshaderinc"
varying float k;
void vertex(){
	vec3 p=MODEL_MATRIX[3].xyz;
	k=0.86+0.14*sin(p.x*29.+p.z);
	crown_sheet_view=crown_vertex(VERTEX,NORMAL,MODEL_MATRIX,MODELVIEW_MATRIX,TIME);
}
void fragment(){
	vec4 tex=texture(foliage,UV);
	// Sheets turned edge-on thin out, so the crossing never shows as a fin.
	tex.a*=smoothstep(.08,.35,crown_edge(VIEW));
	vec3 c=tex.rgb*tint;
	if(recolor_amount>0.){
		float leaf=clamp((tex.g-tex.b)*12.,0.,1.)*(1.-clamp((tex.r-tex.g)*6.,0.,1.));
		float lum=dot(tex.rgb,vec3(.299,.587,.114));
		c=mix(c,lum*recolor*2.6,recolor_amount*leaf);
	}
	ALBEDO=c*k;
	ALPHA=tex.a;
	ALPHA_SCISSOR_THRESHOLD=.45;
	ALPHA_ANTIALIASING_EDGE=.3;
	ALPHA_TEXTURE_COORDINATE=UV*vec2(textureSize(foliage,0));
	NORMAL_MAP=texture(foliage_normal,UV).rgb;
	NORMAL_MAP_DEPTH=1.;
	ROUGHNESS=.78;
	SPECULAR=.35;
	BACKLIGHT=c*vec3(.55,.7,.35);
}
