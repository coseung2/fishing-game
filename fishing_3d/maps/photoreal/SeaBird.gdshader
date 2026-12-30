shader_type spatial;
// renderer: forward_plus
// A sea bird (SeaBirds.gd). UV.x runs out along the wing, UV.y marks what is
// wing. INSTANCE_CUSTOM: how hard it is beating, its own place in the beat,
// how far its wings are folded, and how far off it is (1: a dark silhouette).
render_mode cull_disabled, fog_disabled;
#include "res://maps/photoreal/BirdShade.gdshaderinc"
#include "res://maps/photoreal/FoldedBirdWing.gdshaderinc"
global uniform vec3 day_light;
uniform float elbow = 0.25;
uniform float beat = 3.3;
// Only the decorative live gulls use the head/foot channels. Keep the
// shearwaters' original per-instance phase, silhouette and fish signal.
uniform bool live_gull = false;
varying float v_far;
varying float v_foot;

void vertex() {
	v_far = live_gull ? 0.0 : INSTANCE_CUSTOM.w;
	v_foot = live_gull ? step(1.5,UV.y) : 0.0;
	if (v_foot > 0.5) {
		float fold=clamp(INSTANCE_CUSTOM.z,0.0,1.0);
		float ankle=smoothstep(.028,.090,-VERTEX.y);
		float walk=fold*step(.75,INSTANCE_CUSTOM.w);
		float afloat=1.0-smoothstep(.04,.20,abs(INSTANCE_CUSTOM.w-.5));
		vec3 tucked=vec3(VERTEX.x*.30,-.008-.006*ankle,.007+VERTEX.z*.22);
		float phase=TIME*15.0+(VERTEX.x<0.0?PI:0.0);
		VERTEX.z+=(1.0-fold)*.048*ankle+.021*sin(phase)*walk*ankle;
		VERTEX.y+=(1.0-fold)*.060*ankle+.016*max(0.0,cos(phase))*walk*ankle;
		VERTEX = mix(VERTEX, tucked, afloat);
	} else if (UV.y > 0.5) {
		float t = (TIME * beat + (live_gull ? float(INSTANCE_ID)*.271 : INSTANCE_CUSTOM.y)) * 6.2832;
		float work = INSTANCE_CUSTOM.x;
		if (live_gull) work *= 1.0-clamp(INSTANCE_CUSTOM.z,0.0,1.0);
		// The arm leads, the hand comes after it; gliding, the wing is held up
		// from the shoulder and down again past the wrist.
		float arm = mix(0.13, 0.46 * sin(t) + 0.10, work);
		float hand = mix(-0.24, 0.62 * sin(t - 0.9) - 0.12, work);
		float side = sign(VERTEX.x);
		float out_ = abs(VERTEX.x);
		float inner = min(out_, elbow);
		float outer = max(out_ - elbow, 0.0);
		float bend = arm + hand;
		vec2 at = vec2(cos(arm), sin(arm)) * inner + vec2(cos(bend), sin(bend)) * outer;
		float tip = out_ > elbow ? bend : arm;
		// The rib turns with the bone it stands on.
		float c = cos(tip), s = sin(tip) * side;
		vec3 n = vec3(NORMAL.x * c - NORMAL.y * s, NORMAL.x * s + NORMAL.y * c, NORMAL.z);
		float flat_y = VERTEX.y;
		vec3 open = vec3(side * at.x - flat_y * s, at.y + flat_y * c, VERTEX.z);
		// Folded, the wing lies back along the flank: its front edge low on the
		// side, its feathers over the back, its tip by the tail.
		float fold = INSTANCE_CUSTOM.z;
		float feather = clamp(VERTEX.z + 0.10, -0.02, 0.17);
		vec3 shut = vec3(side * (0.036 - 0.19 * feather), 0.004 + 0.21 * feather,-0.10 + out_ * 0.60);
		vec3 shut_n=vec3(side * 0.65, 0.76, 0.0);
		if (live_gull) {
			float face = UV2.y>.5 ? 1.0 : -1.0;
			closed_wing(UV.x,UV2.x,face,side,-.063,.230,.032,.034,.010,1.0,shut,shut_n);
		}
		VERTEX = mix(open, shut, fold);
		NORMAL = normalize(mix(n, shut_n, fold));
		if (live_gull) rest_chest(VERTEX,NORMAL,.008,fold,.205);
	} else if (live_gull) {
		float w=1.0-smoothstep(-.18,-.075,VERTEX.z);
		float turn=(INSTANCE_CUSTOM.y-.5)*4.0;
		float tuck=clamp(INSTANCE_CUSTOM.z,0.0,1.0);
		VERTEX.z+=.037*w*tuck;
		VERTEX.y+=.012*w*tuck;
		float a=w*turn*tuck;
		mat2 head=mat2(vec2(cos(a),-sin(a)),vec2(sin(a),cos(a)));
		VERTEX.xz=vec2(0.0,-.10)+head*(VERTEX.xz-vec2(0.0,-.10));
		NORMAL.xz=head*NORMAL.xz;
		float bend=-smoothstep(.55,1.3,abs(turn))*tuck*w*.45;
		mat2 bow=mat2(vec2(cos(bend),sin(bend)),vec2(-sin(bend),cos(bend)));
		VERTEX.yz=vec2(.006,-.10)+bow*(VERTEX.yz-vec2(.006,-.10));
		NORMAL.yz=bow*NORMAL.yz;
		rest_chest(VERTEX,NORMAL,.008,tuck,.205);
	}
}

void fragment() {
	// At night a bird is a dark shape against the water, not a white lamp.
	vec3 dim = clamp(day_light * 2.2, vec3(0.14), vec3(1.0));
	vec3 coat=COLOR.rgb;
	if (live_gull) {
		// SeaBirds supplies linear vertex colours. Darken the grey mantle,
		// not the white belly, ochre bill or the already black primaries.
		float grey = smoothstep(.12,.25,coat.r)*(1.0-smoothstep(.42,.67,coat.r));
		coat*=mix(1.0,.47,grey);
		if (v_foot>.5) coat=vec3(.80,.47,.045);
	}
	ALBEDO = mix(coat * dim, vec3(0.008, 0.007, 0.0065), v_far);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2 * (1.0 - v_far);
	NORMAL = bird_facing(NORMAL, VIEW);
	// The far shape is only a dark speck: it keeps its even tone.
	AO = mix(bird_shade(INV_VIEW_MATRIX, NORMAL), 1.0, v_far);
	AO_LIGHT_AFFECT = .35;
	BACKLIGHT = coat * 0.25 * (1.0 - v_far) * dim;
}
