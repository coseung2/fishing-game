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
		vec3 deep=vec3(.30,.006,.004);
		vec3 mid=mix(vec3(.64,.020,.006),vec3(.66,.045,.006),warm);
		vec3 hot=mix(vec3(.92,.16,.012),vec3(.95,.28,.018),warm);
		vec3 col=mix(deep,mid,smoothstep(0.,.52,t));
		col=mix(col,hot,smoothstep(.52,1.,t));
		col*=mix(.88,1.06,t);
		c=mix(c,col,recolor_amount*leaf);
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
