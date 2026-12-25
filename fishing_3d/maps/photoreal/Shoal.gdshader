shader_type spatial;
// renderer: forward_plus
// A school of fish, one MultiMesh (LakeLife.gd). The node is the school: its
// +X is where it is going. Every instance keeps a slot in it, strays from the
// slot on its own slow track, and bends its body as it swims.
// INSTANCE_CUSTOM: phase, pace, stray, how readily it turns its flank.
render_mode cull_disabled;
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float fins = 0.0;
uniform vec3 tint = vec3(1.0);
uniform float wag = 0.10;
// Metres per second it cruises at, against which straying turns its head.
uniform float cruise = 0.12;
// The lake's own colour, which takes a fish back as it sinks away: the water
// shader only thins what lies far under it, and a fish is close.
uniform vec3 water = vec3(0.012, 0.030, 0.024);
uniform float haze = 1.3;
// How much its wet skin glints: 0 in the open sea, where at a slant it would
// throw back a sky it cannot see.
uniform float sheen = 1.0;
// Light that has gone a couple of metres into the sea comes from all round and
// no longer from the sun: where this is set the fish is lit by it alone.
uniform vec3 soft = vec3(0.0);
varying float deep;
instance uniform vec3 centre = vec3(0.0);
instance uniform float beat = 0.0;
instance uniform float spread = 1.0;
instance uniform float curve = 0.0;
instance uniform float fear = 0.0;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 ahead = MODEL_MATRIX[0].xyz / size;
	vec3 side = MODEL_MATRIX[2].xyz / size;
	float id = INSTANCE_CUSTOM.x * 6.2832;
	float pace = 0.8 + 0.4 * INSTANCE_CUSTOM.y;
	float stray = INSTANCE_CUSTOM.z;
	float t = TIME * pace;

	// Where it is: its slot, loosened or drawn in, then its own wandering.
	vec3 slot = (MODEL_MATRIX[3].xyz - centre) * vec3(spread, 1.0, spread);
	float along = dot(slot, ahead);
	float a1 = t * 0.83 + id * 3.0, a2 = t * 0.61 + id * 5.0, a3 = t * 1.7 + id;
	float off_x = stray * (0.7 * sin(a1) + 0.3 * sin(a3 * 1.3));
	float off_z = stray * (0.75 * sin(a2) + 0.25 * sin(a3));
	float v_x = stray * 0.7 * 0.83 * pace * cos(a1);
	float v_z = stray * (0.75 * 0.61 * pace * cos(a2) + 0.25 * 1.7 * pace * cos(a3));
	// The ones behind are still on the old heading while the first ones turn.
	off_z += curve * along * abs(along);
	float yaw = atan(v_z, cruise + max(v_x, -cruise * 0.7)) + 2.0 * curve * abs(along)
		+ fear * (fract(id * 7.13) - 0.5) * 1.6;
	vec3 at = centre + slot + ahead * off_x + side * off_z + vec3(0.0, 0.018 * sin(t * 0.7 + id * 2.0), 0.0);

	// The body: head at +0.5. The wave runs back and grows toward the tail.
	float back = 0.5 - VERTEX.x;
	float swing = beat * pace + id;
	float bend = wag * (1.0 + fear) * back * back * 1.35;
	vec3 p = VERTEX;
	p.z += bend * sin(swing - back * 4.6) + yaw * 0.10 * back * back;
	vec3 n = NORMAL;
	n.x += n.z * bend * 2.4 * cos(swing - back * 4.6);
	// Now and then one leans over and its silver flank catches the sun.
	float lean = 0.95 * smoothstep(0.93, 1.0, sin(t * 0.9 + id * 11.0)) * INSTANCE_CUSTOM.w + fear * 0.7 * sin(id * 17.0);
	mat2 roll = mat2(vec2(cos(lean), sin(lean)), vec2(-sin(lean), cos(lean)));
	p.yz = roll * p.yz;
	n.yz = roll * n.yz;
	vec3 fwd = ahead * cos(yaw) + side * sin(yaw);
	vec3 rgt = side * cos(yaw) - ahead * sin(yaw);
	vec3 world = at + (fwd * p.x + vec3(0.0, 1.0, 0.0) * p.y + rgt * p.z) * size;
	vec3 wn = normalize(fwd * n.x + vec3(0.0, 1.0, 0.0) * n.y + rgt * n.z);
	deep = max(-world.y, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * wn);
}

void fragment() {
	vec4 c = texture(skin, UV);
	if (fins > 0.5) {
		ALPHA = c.a;
		ALPHA_SCISSOR_THRESHOLD = 0.35;
		BACKLIGHT = c.rgb * 0.4;
	}
	float clear = exp(-deep * haze);
	ALBEDO = c.rgb * tint * clear;
	EMISSION = water * (1.0 - clear);
	if (soft.g > 0.0) {
		// Dark back and white belly lie close together through so much water.
		EMISSION += mix(vec3(0.17), c.rgb, 0.4) * tint * clear * soft * (0.72 + 0.28 * (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
		ALBEDO = vec3(0.0);
	}
	// Wet skin under water has little left to glint against.
	METALLIC = 0.0;
	ROUGHNESS = 0.45;
	SPECULAR = 0.35 * clear * sheen;
}
