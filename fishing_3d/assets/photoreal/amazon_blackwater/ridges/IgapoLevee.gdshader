shader_type spatial;
render_mode cull_back;
global uniform float rain_wet;
// The low strip is a closed annular volume. The primary camera sees the
// sunlit tan sand under the shallow water; the underwater mirror cannot.
uniform sampler2D sand : source_color, filter_linear_mipmap,repeat_enable;
uniform sampler2D sand_n : hint_normal, filter_linear_mipmap,repeat_enable;
uniform sampler2D sand_arm : filter_linear_mipmap,repeat_enable;
uniform sampler2D litter : source_color, filter_linear_mipmap,repeat_enable;
uniform sampler2D litter_n : hint_normal, filter_linear_mipmap,repeat_enable;
uniform sampler2D litter_arm : filter_linear_mipmap,repeat_enable;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	if(CAMERA_POSITION_WORLD.y<0.&&wp.y<0.)discard;
	float soil=COLOR.g;vec2 a=wp.xz*.34,b=wp.xz*.27+vec2(.71,.18);
	vec3 packed=mix(texture(sand_arm,a).rgb,texture(litter_arm,b).rgb,soil);
	vec3 base=mix(texture(sand,a).rgb*vec3(1.28,1.12,.91),texture(litter,b).rgb*vec3(.91,.79,.61),soil);
	float wet=max(rain_wet,1.-smoothstep(-.10,.40,wp.y));
	// Seen between the stems from over the river, the floor of a closed wood is
	// dark; lit, it stood there as a brown wall.
	base*=mix(1.,.38,soil*smoothstep(.5,2.0,wp.y));
	ALBEDO=base*mix(1.,.68,wet);
	NORMAL_MAP=mix(texture(sand_n,a).rgb,texture(litter_n,b).rgb,soil);
	NORMAL_MAP_DEPTH=.48;
	ROUGHNESS=mix(max(.74,packed.g),.51,wet);SPECULAR=mix(.07,.19,wet);
	AO=mix(.74,1.,packed.r);AO_LIGHT_AFFECT=.15;
}
