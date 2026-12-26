shader_type spatial;
// renderer: forward_plus
// Thin *solid-coverage* ridges: rock shows between wet glints/white lobes.
// No blended pass, depth/prepass ambiguity, emission, FBM, or dots on the hem.
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
global uniform vec3 day_light;
uniform sampler2D flow_field : repeat_enable, filter_linear_mipmap_anisotropic;
void fragment(){
	float t=UV.y-TIME;
	float fork=smoothstep(1.3,1.8,UV2.y);
	vec4 n=texture(flow_field,vec2(UV.x*1.02+.42*UV2.y+.04*COLOR.b,t*.56));
	vec4 fine=texture(flow_field,vec2(UV.x*3.8+.34+n.g*.11,t*1.29+.08));
	float lobe=n.r*.56+n.g*.26+fine.r*.18;
	float ends=smoothstep(.015,.15,UV2.x)*(1.-smoothstep(.84,.998,UV2.x));
	float cutoff=mix(.39,.34,fork)+mix(.12,.30,fork)*(1.-ends);
	if(lobe<cutoff)discard;
	float froth=smoothstep(.48,.80,lobe)*(.20+.30*UV2.x+.50*fork);
	vec3 dark=vec3(.082,.137,.139);
	vec3 light=mix(vec3(.52,.63,.64),vec3(.80,.84,.82),n.b);
	ALBEDO=mix(dark,light,froth)*mix(vec3(.64),vec3(1.),clamp(day_light,vec3(0),vec3(1)));
	ROUGHNESS=mix(.12,.62,froth);
	SPECULAR=mix(.49,.23,froth);
}
