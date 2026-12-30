shader_type spatial;
render_mode cull_back;
#include "res://maps/photoreal/BirdShade.gdshaderinc"
#include "res://maps/photoreal/FoldedBirdWing.gdshaderinc"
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
	} else if (UV2.y>.5) {
		// The wing bases overlap the wide body: use the authored wing tag,
		// not |x|, so the shoulder closes without moving chest feathers.
		float s=clamp((wing-.048)/(.710-.048),0.0,1.0);
		vec3 shut,shut_n;
		float face=NORMAL.y >= 0.0 ? 1.0 : -1.0;
		closed_wing(s,UV2.x,face,sign(local_point.x),-.165,.350,.089,.105,.068,0.0,shut,shut_n);
		VERTEX=mix(VERTEX,shut,fold);
		NORMAL=normalize(mix(NORMAL,shut_n,fold));
		rest_chest(VERTEX,NORMAL,.09,fold,.155);
	} else {
		// Keep the original tucked S and retract it toward the breast. The
		// head used to stretch .27 m vertically as though on a straight stalk.
		float h=1.0-smoothstep(-.32,-.15,local_point.z);
		VERTEX.y+=.067*h*fold;
		VERTEX.z+=.077*h*fold;
		float a=(INSTANCE_CUSTOM.g-.5)*4.0*h*fold;
		mat2 head=mat2(vec2(cos(a),-sin(a)),vec2(sin(a),cos(a)));
		vec2 neck=vec2(0.0,-.20);
		VERTEX.xz=neck+head*(VERTEX.xz-neck);
		NORMAL.xz=head*NORMAL.xz;
		rest_chest(VERTEX,NORMAL,.09,fold,.155);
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
	AO = bird_shade(INV_VIEW_MATRIX, NORMAL);
	AO_LIGHT_AFFECT = .35;
}
