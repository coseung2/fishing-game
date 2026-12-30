shader_type spatial;
render_mode cull_back;
#include "res://maps/photoreal/BirdShade.gdshaderinc"
uniform float half_span = 0.252;
uniform float beat = 5.7;
// 1 takes the edge off the colours, where a sky makes them glare.
uniform float muted = 0.0;
// Original non-flock feather users keep their previous pose and custom data.
uniform bool live_flock = false;
varying float extent;
varying vec3 at;
void vertex() {
	at = VERTEX;
	extent=abs(VERTEX.x)/half_span;
	float wing_weight = smoothstep(0.12,0.98,extent);
	float wrist = smoothstep(0.50,0.97,extent);
	float phase=TIME*beat+float(INSTANCE_ID)*1.83;
	float f=clamp(INSTANCE_CUSTOM.r,0.0,1.0);
	float fold=live_flock?clamp(INSTANCE_CUSTOM.b,0.0,1.0):0.0;
	float angle=.15+(sin(phase-wrist*.53)*.44-.08)*f*(1.0-fold);
	// Droop at the wrist lags the forearm; volume, not a flipping card.
	float x=VERTEX.x, y=VERTEX.y;
	float a=angle*wing_weight*sign(x);
	VERTEX.xy=vec2(cos(a)*x-sin(a)*y,sin(a)*x+cos(a)*y);
	VERTEX.z+=half_span*.055*wrist*(cos(phase-.6)*f+.24);
	NORMAL.xy=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*NORMAL.xy;
	NORMAL=normalize(NORMAL);
	if (live_flock) {
		float w=smoothstep(.17,.35,extent)*fold;
		float u=extent;
		float zh=half_span*(-.12+min(u-.08,.30)*.82-clamp(u-.38,0.0,.24)*.69+max(u-.62,0.0)*.82);
		vec3 shut=vec3(sign(at.x)*(half_span*(.13+.055*sin(min(u,1.0)*PI))+at.z*.10),half_span*.048+at.y*.7+at.z*.13,zh);
		VERTEX=mix(VERTEX,shut,w);
		NORMAL=normalize(mix(NORMAL,vec3(sign(at.x)*.7,.7,0.0),w*.9));
		float h=(1.0-smoothstep(-half_span*.37,-half_span*.16,at.z))*(1.0-smoothstep(.14,.30,extent));
		float a=(INSTANCE_CUSTOM.g-.5)*4.0*h*fold;
		mat2 head=mat2(vec2(cos(a),-sin(a)),vec2(sin(a),cos(a)));
		vec2 neck=vec2(0.0,-half_span*.19);
		VERTEX.xz=neck+head*(VERTEX.xz-neck);
		NORMAL.xz=head*NORMAL.xz;
	}
}
void fragment(){
	float rib=UV.x*8.3+UV.y*13.7;
	float resolved=1.0-smoothstep(.15,.8,fwidth(rib));
	float barb=sin(rib*6.283185)*resolved*smoothstep(.13,.42,extent);
	float shoulder=sin(at.z*40.0+at.x*7.0)*.011;
	// Mesh colors are authored as sRGB field-guide swatches. Forward+ shades in
	// linear light; otherwise a charcoal crown and scarlet feathers look chalky.
	vec3 swatch=COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		swatch=mix(swatch/12.92,pow((swatch+.055)/1.055,vec3(2.4)),step(vec3(.04045),swatch));
	}
	float grey=dot(swatch,vec3(.2126,.7152,.0722));
	swatch=mix(swatch,vec3(grey),.35*muted)*(1.0-.3*muted);
	ALBEDO=swatch*(1.0+.042*barb+shoulder);
	ROUGHNESS=clamp(.85+.053*barb+shoulder,.72,.98);
	SPECULAR=.13;
	AO = bird_shade(INV_VIEW_MATRIX, NORMAL);
	AO_LIGHT_AFFECT = .35;
}
