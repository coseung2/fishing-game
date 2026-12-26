shader_type spatial;
// renderer: forward_plus
// One closed stream, FRONT faces only. No screen read / no framebuffer copy.
// UV.x = across-flow signed metres; UV.y = physical time of travel (seconds).
render_mode blend_mix, cull_back, depth_draw_never, diffuse_burley, specular_schlick_ggx;
global uniform vec3 day_light;
uniform sampler2D flow_field : repeat_enable, filter_linear_mipmap_anisotropic;
// Small moving changes of thickness travel through the water, not the rock or
// camera. The first clear metre is almost motionless at its wetted contour.
void vertex(){
	float d=UV2.x;
	float elapsed=UV.y-TIME;
	float strength=smoothstep(.10,.71,d);
	float breath=sin(elapsed*8.9+UV.x*10.5)*.013+sin(elapsed*17.1-UV.x*6.0)*.009;
	VERTEX+=NORMAL*(strength*breath+strength*COLOR.g*.006*sin(elapsed*25.3));
}
void fragment(){
	float aget=UV.y-TIME;
	float d=UV2.x;
	vec4 body=texture(flow_field,vec2(UV.x*.70+.043*COLOR.b+.33,aget*.52+.14));
	vec4 grit=texture(flow_field,vec2(UV.x*1.89+.21*body.g+.26,aget*1.31-.09*body.r));
	float side=abs(COLOR.r*2.-1.);
	float below=smoothstep(.126,.80,d);
	float air=clamp(below*(.65+.35*body.g)+COLOR.g*.30*smoothstep(.13,.26,d),0.,1.);
	float curl=.52*body.g+.32*grit.r+.16*grit.b;
	float foam=smoothstep(.48-air*.29,.76-air*.23,curl)*air;
	float rim=pow(1.-abs(dot(normalize(NORMAL),normalize(VIEW))),2.7);
	float skin=.11+.13*body.r+.17*rim;
	// Irregular entrained-air windows; do not stamp repeated holes on the rim.
	float torn=smoothstep(.14,.46,body.g+.23*grit.b+.16*(1.-side)-below*.24);
	float opacity=mix(skin,.58+.36*foam,air);
	opacity*=mix(1.,torn,below*(.26+.68*smoothstep(.60,.97,side)));
	vec3 clear_water=vec3(.103,.171,.176)*(.78+.30*body.r);
	vec3 entrained=mix(vec3(.40,.50,.52),vec3(.85,.89,.865),grit.b*.29+body.g*.71);
	vec3 sky_state=clamp(day_light,vec3(0.),vec3(1.));
	ALBEDO=mix(clear_water,entrained,foam)*mix(vec3(.63),vec3(1.),sky_state);
	vec3 nrm=normalize(NORMAL);
	vec3 lateral=normalize((VIEW_MATRIX*vec4(1.,0.,0.,0.)).xyz);
	vec3 vertical=normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz);
	NORMAL=normalize(nrm + lateral*(body.a-.50)*.34 + vertical*(grit.b-.5)*air*.14);
	ROUGHNESS=mix(.075,.55+.17*body.b,foam);
	SPECULAR=mix(.48,.23,foam);
	ALPHA=clamp(opacity,.025,.96);
}
