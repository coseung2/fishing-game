shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_back;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void fragment(){
	float run=hash(vec2(floor(UV.x*43.),3.2));
	float edge=1.-smoothstep(.23,.92,UV.y+run*.39);
	ALBEDO=COLOR.rgb;ROUGHNESS=.97;SPECULAR=.1;
	ALPHA=COLOR.a*edge*(.34+.48*run);
}
