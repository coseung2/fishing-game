shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_back;
global uniform vec3 day_light;
// Village houses opt in: an opaque day interior/curtain instead of seeing sky through.
uniform float backing = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz; }
void fragment() {
	ALBEDO=mix(vec3(.39,.42,.40),COLOR.rgb,.62);
	float facing=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	float fres=pow(1.-facing,3.);
	ROUGHNESS=mix(.18,.36,clamp(COLOR.r*1.5,0.,1.));
	METALLIC=0.;SPECULAR=.72;
	// By day a room is dark behind its pane and the glass shows the sky; after
	// dark the pane all but goes and the lit room shows.
	float day=smoothstep(.25,.75,dot(day_light,vec3(.333)));
	ALBEDO=mix(ALBEDO,vec3(.035,.045,.048),day*.92);
	ALPHA=mix(mix(.18,.82,day),mix(.82,.94,day),fres);
	if(backing > 0.5) {
		// A dark room or drawn curtain behind the pane; opaque by day so no sky shows,
		// still translucent at night so a lit room back can shine through.
		float fold = .5 + .5*sin(wp.y*10.5 + sin(wp.x*2.7 + wp.z*2.3)*1.3);
		fold = smoothstep(.18,.82,fold);
		vec3 room = mix(vec3(.022,.025,.030), vec3(.105,.100,.090), fold*mix(.25,.75,day));
		ALBEDO = mix(ALBEDO, room, day);
		ALPHA = mix(ALPHA, 1.0, day*.97);
	}
}
