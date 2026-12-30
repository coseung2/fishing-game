shader_type spatial;
render_mode cull_back;
// A roost-bound egret glides with folded neck and trailing legs. Only the
// humerus, wrists and split primary feathers articulate; feet/bill stay put.
varying vec3 local_point;
varying float wing;
void vertex() {
	local_point = VERTEX;
	wing = abs(VERTEX.x);
	float t = TIME*3.1 + float(INSTANCE_ID)*1.87;
	float root = smoothstep(.064,.69,wing);
	float primary = smoothstep(.37,.72,wing);
	float fold=clamp(INSTANCE_CUSTOM.b,0.0,1.0);
	float flap=clamp(INSTANCE_CUSTOM.r,0.0,1.0)*(1.0-fold);
	float lag=sin(t-primary*.53);
	float bend = (lag*.25*flap+.041*(1.0-flap))*root;
	VERTEX.y += bend + .043*primary*flap*sin(t-1.14);
	VERTEX.z += .034*primary*flap*(.5+.5*cos(t-.4));
	NORMAL=normalize(vec3(NORMAL.x-sign(VERTEX.x)*.31*root*lag*flap*NORMAL.y,NORMAL.y,NORMAL.z));
	// Egret has real trailing shanks/toes. On land, lower the original legs,
	// retain a flat foot section and unfold the tucked neck.
	float foot=step(.14,local_point.z)*(1.0-smoothstep(.28,.45,COLOR.r))*(1.0-smoothstep(.055,.10,wing));
	if (foot > 0.0) {
		float l=clamp((local_point.z-.14)/.37,0.0,1.0);
		float toe=max(0.0,local_point.z-.51);
		float phase=TIME*15.0+(local_point.x<0.0?PI:0.0);
		float effort=fold*INSTANCE_CUSTOM.a;
		vec3 standing=vec3(local_point.x,-.020-.37*l+(local_point.y+.020+.064*l)*.45
			+effort*.036*max(0.0,cos(phase))*l,.14-.081*l-toe+effort*.035*sin(phase)*l);
		VERTEX=mix(VERTEX,standing,fold*foot);
		NORMAL=normalize(mix(NORMAL,vec3(NORMAL.x,-NORMAL.z,NORMAL.y),fold*foot));
	} else {
		float w=smoothstep(.085,.18,wing)*fold;
		float z=-.07+min(wing-.045,.25)*.87-clamp(wing-.295,0.0,.22)*.77+max(wing-.515,0.0)*.9;
		vec3 shut=vec3(sign(local_point.x)*(.074+.035*sin(wing/.71*PI)+.12*local_point.z),.030+local_point.y*.7+local_point.z*.13+smoothstep(.28,.53,wing)*.03,z);
		VERTEX=mix(VERTEX,shut,w);
		NORMAL=normalize(mix(NORMAL,vec3(sign(local_point.x)*.7,.7,0.0),w*.9));
		float h=(1.0-smoothstep(-.33,-.15,local_point.z))*(1.0-smoothstep(.06,.10,wing));
		VERTEX.y+=.27*h*fold;
		VERTEX.z-=.032*h*fold;
		float a=(INSTANCE_CUSTOM.g-.5)*4.0*h*fold;
		mat2 head=mat2(vec2(cos(a),-sin(a)),vec2(sin(a),cos(a)));
		vec2 neck=vec2(0.0,-.23);
		VERTEX.xz=neck+head*(VERTEX.xz-neck);
		NORMAL.xz=head*NORMAL.xz;
	}
}
void fragment() {
	// Fine parallel vanes and pale darker feather roots. Pixel filtering
	// removes their weave at distance, so the bird does not sparkle at dusk.
	float comb = UV.x*7.0 + UV.y*16.0;
	float detail = 1.0-smoothstep(.15,.75,fwidth(comb));
	float vane = sin(comb*6.2831853)*detail;
	float pen = smoothstep(.11,.29,wing);
	float along=sin(local_point.z*24.0+wing*9.0);
	ALBEDO = COLOR.rgb * (1.0 + .036*vane*pen + .013*along);
	ROUGHNESS = clamp(.86 + .045*vane*pen + .025*along, .68, .99);
	SPECULAR = .14;
}
