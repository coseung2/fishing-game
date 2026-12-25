shader_type spatial;
render_mode cull_back;
// A real mud/litter scan for the small pockets seen between distant trunks.
// No unlit band or artificial mountain colour painted across the horizon.
global uniform float rain_wet;
uniform sampler2D colour : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D arm : filter_linear_mipmap, repeat_enable;
varying vec2 ground_xz;
void vertex(){ ground_xz = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz; }
void fragment(){
	vec2 uv=ground_xz*.19;
	vec3 a=texture(arm,uv).rgb;
	vec3 c=texture(colour,uv).rgb;
	ALBEDO=c*mix(vec3(.78,.81,.67),vec3(.90,.92,.74),COLOR.g)*mix(1.0,.76,rain_wet);
	NORMAL_MAP=texture(relief,uv).rgb; NORMAL_MAP_DEPTH=.38;
	ROUGHNESS=mix(max(.68,a.g),.66,rain_wet);
	SPECULAR=.12;
	AO=mix(.65,1.0,a.r); AO_LIGHT_AFFECT=.18;
}
