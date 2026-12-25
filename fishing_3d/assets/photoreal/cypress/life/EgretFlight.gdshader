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
	float flap=clamp(INSTANCE_CUSTOM.r,0.0,1.0);
	float lag=sin(t-primary*.53);
	float bend = (lag*.25*flap+.041*(1.0-flap))*root;
	VERTEX.y += bend + .043*primary*flap*sin(t-1.14);
	VERTEX.z += .034*primary*flap*(.5+.5*cos(t-.4));
	NORMAL=normalize(vec3(NORMAL.x-sign(VERTEX.x)*.31*root*lag*flap*NORMAL.y,NORMAL.y,NORMAL.z));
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
