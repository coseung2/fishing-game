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
		// The bake is green leaf in linear light (luminance about .03-.16).
		// Keep that shading, but map it to an autumn palette: crimson in the
		// shade, scarlet to vermilion in the light. Multiplying green
		// luminance by a red tint only produced rusty brown.
		float leaf=clamp((tex.g-tex.b)*14.,0.,1.)*(1.-clamp((tex.r-tex.g)*5.,0.,1.));
		float lum=dot(tex.rgb,vec3(.299,.587,.114));
		float t=clamp((lum-.03)/.13,0.,1.);
		vec3 hue=recolor/max(max(recolor.r,recolor.g),max(recolor.b,.0001));
		float warm=clamp(hue.g*2.2,0.,1.);
		// Real maples are not one flat scarlet: each tree turns at its own
		// pace (crimson, orange, some still yellow-green), and the colour is
		// a little dusty, not neon. k is this tree's own number.
		float turn=fract(k*37.1);
		warm=clamp(warm+turn*.55-.15,0.,1.);
		vec3 deep=vec3(.20,.018,.010);
		vec3 mid=mix(vec3(.46,.050,.018),vec3(.52,.14,.025),warm);
		vec3 hot=mix(vec3(.70,.17,.040),vec3(.74,.36,.060),warm);
		vec3 col=mix(deep,mid,smoothstep(0.,.52,t));
		col=mix(col,hot,smoothstep(.52,1.,t));
		col*=mix(.88,1.04,t);
		// Keep some of the bake's own leaf colour so the crown keeps its
		// texture and the odd green patch.
		c=mix(c,col,recolor_amount*leaf*mix(.78,.92,turn));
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
