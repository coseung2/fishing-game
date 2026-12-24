shader_type spatial;
// renderer: forward_plus
render_mode cull_back;
global uniform float rain_wet;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D micro : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D pores : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float dry_specular : hint_range(0.05,0.10)=0.07;
varying vec3 wp;
varying flat vec2 tile;
varying float variant;
varying float core;
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float id=floor(min(COLOR.a,.999)*4.);
	tile=vec2(mod(id,2.),floor(id/2.));
	variant=COLOR.r;
	core=COLOR.g;
}
void fragment(){
	// Clip just the underwater *fragment* in the reflected-camera pass.
	// A block straddling the surface keeps the reflected portion that is dry.
	if(CAMERA_POSITION_WORLD.y<-.015 && wp.y<-.001) discard;
	vec2 local=UV/mix(.34,.54,variant);
	vec2 uv=tile*.5+vec2(.0625)+fract(local)*.375;
	vec2 dx=dFdx(local)*.375;vec2 dy=dFdy(local)*.375;
	vec3 stone=textureGrad(grain,uv,dx,dy).rgb;
	// Equalize only the four photographed atlas tile medians, measured
	// sRGB luma .479/.530/.493/.578; keep broad mineral variation.
	stone*=mix(mix(1.06,.89,tile.x),mix(1.02,.78,tile.x),tile.y);
	float l=dot(stone,vec3(.2126,.7152,.0722));
	float compressed=l>.24?.24+.14*(1.-exp(-(l-.24)/.14)):l;
	stone*=compressed/max(l,.0001);
	vec3 micro_n=textureGrad(micro,uv,dx,dy).rgb;
	vec3 arm=textureGrad(pores,uv,dx,dy).rgb;
	// Broad mineral staining is independent of the small repeating pore field.
	float oxid=.5+.5*sin(wp.x*.83+wp.z*.71+variant*9.+.74*sin(wp.x*1.63+wp.y*2.12));
	float level=.114+.035*sin(wp.x*1.27+wp.z*.52)+.029*sin(wp.x*3.17+wp.z*1.27);
	float wet=1.-smoothstep(level-.055,level+.10,wp.y);
	float r=max(wet,rain_wet*.77);
	ALBEDO=stone*mix(vec3(.78,.80,.81),vec3(1.04,.98,.89),oxid)*mix(.78,.98,variant)*mix(.61,1.,core)*mix(vec3(1.),vec3(.53,.57,.60),r);
	NORMAL_MAP=micro_n;NORMAL_MAP_DEPTH=mix(.43,.33,r);
	AO=mix(.53,1.,arm.r)*mix(.74,1.,core);
	ROUGHNESS=mix(clamp(.42+.54*arm.g,.65,.97),.39+.12*arm.g,r);
	SPECULAR=mix(dry_specular,.29,r);
}
