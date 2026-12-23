shader_type spatial;
// renderer: forward_plus
// A sea bird (SeaBirds.gd). UV.x runs out along the wing, UV.y marks what is
// wing. INSTANCE_CUSTOM: how hard it is beating, its own place in the beat.
render_mode cull_disabled;
uniform float elbow = 0.25;
uniform float beat = 3.3;

void vertex() {
	if (UV.y > 0.5) {
		float t = (TIME * beat + INSTANCE_CUSTOM.y) * 6.2832;
		float work = INSTANCE_CUSTOM.x;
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
		VERTEX = vec3(side * at.x - flat_y * s, at.y + flat_y * c, VERTEX.z);
		NORMAL = n;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	BACKLIGHT = COLOR.rgb * 0.25;
}
