shader_type spatial;
render_mode cull_disabled,depth_draw_opaque;
uniform vec3 pigment : source_color = vec3(.26,.35,.30);
void fragment(){
	// 40–55mm openings, 5mm fibre. Coordinates are actual mesh metres.
	vec2 p=UV;
	p+=.012*vec2(sin(UV.y*15.),sin(UV.x*13.));
	vec2 q=vec2(p.x+p.y,p.x-p.y)*18.0;
	vec2 d=abs(fract(q+.5)-.5);
	float yarn=1.-smoothstep(.085,.155,min(d.x,d.y));
	float knots=1.-smoothstep(.13,.24,length(d));
	ALBEDO=pigment*(.80+.20*knots+.08*sin(q.x*5.2+q.y*3.9));
	ROUGHNESS=.88;SPECULAR=.22;
	ALPHA=max(yarn,knots);
	ALPHA_SCISSOR_THRESHOLD=.47;
}
