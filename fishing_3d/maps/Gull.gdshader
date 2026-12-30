shader_type spatial;
render_mode cull_disabled;
#include "res://maps/photoreal/BirdShade.gdshaderinc"
#include "res://maps/photoreal/FoldedBirdWing.gdshaderinc"
// Live channels: work, head yaw, wing fold, and 0 idle/air | .5 water | 1 walk.
uniform vec3 color : source_color = vec3(0.92, 0.93, 0.92);
uniform vec3 tips : source_color = vec3(0.12, 0.12, 0.13);
uniform vec3 mantle : source_color = vec3(.125,.14,.16);
uniform vec3 feet : source_color = vec3(.91,.70,.18);
uniform float beat_rate = 5.5;
uniform float modelled = 0.0;
uniform bool black_tailed = false;
varying float span;
varying float leg;
varying float plumage;
varying vec3 original;
// Along the wing, across it, how much of a wing this is, and how folded.
varying vec4 vane;
void vertex() {
	original = VERTEX;
	span = abs(VERTEX.x);
	leg = modelled > 0.0 ? step(1.5, UV.y) : 0.0;
	float fold = clamp(INSTANCE_CUSTOM.b, 0.0, 1.0);
	float phase = TIME * beat_rate + float(INSTANCE_ID) * 1.7;
	float work = clamp(INSTANCE_CUSTOM.r, 0.0, 1.0) * (1.0 - fold);
	float side = sign(VERTEX.x);
	float wing = modelled > 0.0 ? step(0.5, UV.y) * (1.0 - leg) : smoothstep(.07, .15, span);
	plumage = smoothstep(.08,.72,NORMAL.y)*smoothstep(-.21,-.105,VERTEX.z);
	vane = vec4(clamp((span-.045)/.790,0.0,1.0), UV2.x, wing*modelled, fold);
	if (leg > 0.5) {
		float ankle = smoothstep(.047, .15, -VERTEX.y);
		float walk = step(.75, INSTANCE_CUSTOM.a) * fold;
		float afloat = 1.0 - smoothstep(.04, .20, abs(INSTANCE_CUSTOM.a-.50));
		float gait = sin(TIME * 15.0 + (side < 0.0 ? PI : 0.0));
		VERTEX.z += (1.0-fold)*.080*ankle + .035*gait*walk*ankle;
		VERTEX.y += (1.0-fold)*.100*ankle + max(0.0, cos(TIME*15.0 + (side<0.0 ? PI : 0.0)))*.026*ankle*walk;
		// Fold the actual tarsi and all toe vertices into the body volume.
		// Water transparency must never reveal a pair of vertical yellow legs.
		VERTEX = mix(VERTEX, vec3(original.x*.38, -.018-.012*ankle,
			.018+original.z*.31), afloat);
	} else if (wing > 0.0) {
		vec3 v = VERTEX;
		float lift = (sin(phase - smoothstep(.32,.8,span)*.7)*.58*work + .10*(1.0-work))*smoothstep(.045,.65,span)*side;
		mat2 flap = mat2(vec2(cos(lift),sin(lift)),vec2(-sin(lift),cos(lift)));
		vec2 hinge = vec2(side*.045,.012);
		VERTEX.xy = hinge + flap*(v.xy-hinge);
		NORMAL.xy = flap*NORMAL.xy;
		float s = clamp((span-.045)/.790,0.0,1.0);
		float chord = modelled > 0.0 ? UV2.x : clamp((v.z+.08)/.18,0.0,1.0);
		float face = modelled > 0.0 ? (UV2.y>.5 ? 1.0:-1.0) : 1.0;
		// A narrow pale feather margin, not a white stripe up the spine.
		float flying_plumage = face>0.0 ? 1.0-.34*smoothstep(.91,1.0,chord)*(1.0-smoothstep(.55,.75,s)) : .04;
		plumage = mix(flying_plumage, .96, fold * smoothstep(.10,.35,chord));
		// Keep the original shoulder joint inside the body's dressed plumage.
		vec3 shut, shut_n;
		closed_wing(s,chord,face,side,-.150,.376,.080,.070,.022,1.0,shut,shut_n);
		float w = fold * wing;
		VERTEX = mix(VERTEX, shut, w);
		NORMAL = normalize(mix(NORMAL, shut_n, w));
		rest_chest(VERTEX,NORMAL,.018,fold,.205);
	} else {
		// Where the shut wing meets the shoulder the coat under it is grey too:
		// the line between them is feathers, not where two meshes happen to cut.
		plumage = max(plumage, fold*smoothstep(-.215,-.185,original.z)*smoothstep(-.045,-.015,original.y));
		// Retract the head onto the raised shoulders. Preserve the bill and
		// skull shape; only the flexible neck interpolates the translation.
		float turn = (INSTANCE_CUSTOM.g-.5)*4.0;
		float head = 1.0-smoothstep(-.28,-.12,VERTEX.z);
		VERTEX.z += .078*head*fold;
		VERTEX.y += .022*head*fold;
		float a = turn*head*fold;
		vec2 neck = vec2(0.0,-.16);
		mat2 yaw = mat2(vec2(cos(a),-sin(a)),vec2(sin(a),cos(a)));
		VERTEX.xz = neck+yaw*(VERTEX.xz-neck);
		NORMAL.xz=yaw*NORMAL.xz;
		float tuck = -smoothstep(.55,1.3,abs(turn))*head*fold*.52;
		mat2 bow = mat2(vec2(cos(tuck),sin(tuck)),vec2(-sin(tuck),cos(tuck)));
		VERTEX.yz=vec2(.014,-.15)+bow*(VERTEX.yz-vec2(.014,-.15));
		NORMAL.yz=bow*NORMAL.yz;
		rest_chest(VERTEX,NORMAL,.018,fold,.205);
	}
}
void fragment() {
	vec3 coat = modelled > 0.0 ? mix(color * COLOR.rgb, tips, COLOR.a) : mix(color, tips, smoothstep(0.65, 0.85, span));
	if (leg > 0.5) coat = black_tailed ? feet : COLOR.rgb*mix(vec3(.28), color, .6);
	else if (black_tailed) {
		coat = mix(color * (modelled > 0.0 ? COLOR.rgb : vec3(1.0)), mantle, plumage);
		float ink = modelled > 0.0 ? max(COLOR.a, vane.z*smoothstep(.60,.74,vane.x+.04*vane.y)) : smoothstep(.58,.72,span);
		// The black band precedes a narrow white tail edge; not a black rump.
		ink = max(ink,smoothstep(.317,.327,original.z)*(1.0-smoothstep(.372,.383,original.z)));
		coat = mix(coat,vec3(.014,.014,.016),ink);
		if (modelled>.0 && UV.y<.5 && original.z<-.235) {
			float eye = length((original.yz-vec2(.038,-.279))/vec2(.0055,.006));
			float aa = max(.18,fwidth(eye));
			coat = mix(coat,vec3(.012),1.0-smoothstep(1.0-aa,1.0+aa,eye));
		}
	}
	// The feathers of the wing: long vanes behind, short coverts in front of
	// them. Each lies over the next and leaves a fine dark seam, and the edge
	// of the coverts a soft step. Gone before they would crawl far away.
	float near = 1.0 - smoothstep(.004, .012, fwidth(original.x) + fwidth(original.z));
	float rows = vane.x * 26.0 + vane.y * mix(1.4, 3.2, vane.x);
	float seam = smoothstep(.40, .50, abs(fract(rows) - .5)) * smoothstep(.30, .46, vane.y);
	float covert = smoothstep(.30, .40, vane.y) * (1.0 - smoothstep(.40, .56, vane.y));
	coat *= 1.0 - vane.z * near * (.34 * seam + .16 * covert);
	// White feathers send back about three quarters of the light: any whiter
	// and the sunny side, the shaded side and the sky are all one white.
	ALBEDO = coat * .80;
	ROUGHNESS = 0.78;
	// Down has no sheen: seen along the wing it would mirror the bright sky.
	SPECULAR = leg > .5 ? .4 : .08;
	// The engine has turned the inner sides already.
	NORMAL = bird_facing(NORMAL, VIEW);
	float tucked = (1.0 - vane.z) * vane.w * smoothstep(.02, -.05, original.y) * .25;
	AO = bird_shade(INV_VIEW_MATRIX, NORMAL) - tucked;
	AO_LIGHT_AFFECT = .35;
}
