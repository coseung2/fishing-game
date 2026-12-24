shader_type spatial;
// renderer: forward_plus
// Actual tufts mounted in the coping joints. Unlike turf, geometry stays
// anchored to the surveyed mortar surface, not the promenade height map.
render_mode cull_back,diffuse_burley;
global uniform float rain_wet;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
	float shoots=smoothstep(.012,.076,local.y);
	float grain=.94+.07*sin(local.x*78.+local.z*107.+local.y*19.);
	ALBEDO=COLOR.rgb*grain*mix(.64,.88,shoots)*(1.-.18*rain_wet);
	BACKLIGHT=ALBEDO*.10*shoots;
	AO=mix(.59,.94,shoots);
	ROUGHNESS=mix(.92,.72,rain_wet);
	SPECULAR=mix(.055,.11,rain_wet);
}
