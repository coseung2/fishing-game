shader_type spatial;
render_mode cull_disabled;
// A live bird: INSTANCE_CUSTOM = wing work, signed head angle encoded around
// .5, wing fold and walking effort. Modelled birds have UV.y=1 on the wing
// and UV.y=2 on the feet. Existing low-detail birds use the span as a mask.
uniform vec3 color : source_color = vec3(0.92, 0.93, 0.92);
uniform vec3 tips : source_color = vec3(0.12, 0.12, 0.13);
uniform float beat_rate = 5.5;
uniform float modelled = 0.0;
varying float span;
varying float leg;
void vertex() {
	span = abs(VERTEX.x);
	leg = modelled > 0.0 ? step(1.5, UV.y) : 0.0;
	float fold = clamp(INSTANCE_CUSTOM.b, 0.0, 1.0);
	float phase = TIME * beat_rate + float(INSTANCE_ID) * 1.7;
	float work = clamp(INSTANCE_CUSTOM.r, 0.0, 1.0) * (1.0 - fold);
	float side = sign(VERTEX.x);
	float wing = modelled > 0.0 ? step(0.5, UV.y) * (1.0 - leg) : smoothstep(.07, .15, span);
	if (leg > 0.5) {
		// Fold the ankle under the belly for flight. On land the alternating
		// feet have a lifted swing and a flat stance, never dig into the deck.
		float ankle = smoothstep(.047, .15, -VERTEX.y);
		float walk = clamp(INSTANCE_CUSTOM.a, 0.0, 1.0) * fold;
		float gait = sin(TIME * 15.0 + (side < 0.0 ? PI : 0.0));
		VERTEX.z += (1.0-fold)*.080*ankle + .035*gait*walk*ankle;
		VERTEX.y += (1.0-fold)*.100*ankle + max(0.0, cos(TIME*15.0 + (side<0.0 ? PI : 0.0)))*.026*ankle*walk;
	} else if (wing > 0.0) {
		vec3 v = VERTEX;
		// The shoulder leads and the outer hand follows, rather than the
		// old rigid parabolic flapping of the entire silhouette.
		float lift = (sin(phase - smoothstep(.32,.8,span)*.7)*.58*work + .10*(1.0-work))*smoothstep(.045,.65,span)*side;
		mat2 flap = mat2(vec2(cos(lift),sin(lift)),vec2(-sin(lift),cos(lift)));
		vec2 hinge = vec2(side*.045,.012);
		VERTEX.xy = hinge + flap*(v.xy-hinge);
		NORMAL.xy = flap*NORMAL.xy;
		// An arm swept back, wrist folded forward, and primaries tucked aft.
		// Preserve some chord/thickness instead of collapsing a wing to a line.
		float z = -.10 + min(span-.045,.255)*.92
			- clamp(span-.30,0.0,.24)*.78 + max(span-.54,0.0)*1.0;
		float w = smoothstep(.045,.18,span)*fold*wing;
		vec3 shut = vec3(side*(.077+.025*sin(clamp((span-.045)/.79,0.0,1.0)*PI)+v.z*.13),
			.025+v.y*.60+v.z*.18+smoothstep(.32,.58,span)*.024,z);
		VERTEX = mix(VERTEX, shut, w);
		NORMAL = normalize(mix(NORMAL, vec3(side*.7,.68,0),w*.92));
	} else {
		// The neck remains attached while head and bill look aside and down.
		float turn = (INSTANCE_CUSTOM.g-.5)*4.0;
		float head = 1.0-smoothstep(-.26,-.14,VERTEX.z);
		float a = turn*head*fold;
		vec2 neck = vec2(0.0,-.17);
		mat2 yaw = mat2(vec2(cos(a),-sin(a)),vec2(sin(a),cos(a)));
		VERTEX.xz = neck+yaw*(VERTEX.xz-neck);
		NORMAL.xz=yaw*NORMAL.xz;
		float tuck = -smoothstep(.55,1.3,abs(turn))*head*fold*.52;
		mat2 bow = mat2(vec2(cos(tuck),sin(tuck)),vec2(-sin(tuck),cos(tuck)));
		VERTEX.yz=vec2(.014,-.17)+bow*(VERTEX.yz-vec2(.014,-.17));
		NORMAL.yz=bow*NORMAL.yz;
	}
}
void fragment() {
	ALBEDO = leg > 0.5 ? COLOR.rgb*mix(vec3(.28), color, .6) : (modelled > 0.0 ? mix(color * COLOR.rgb, tips, COLOR.a) : mix(color, tips, smoothstep(0.65, 0.85, span)));
	ROUGHNESS = 0.8;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
