shader_type spatial;
// renderer: forward_plus
// Darters over the water (LakeLife.gd, life/dragonfly.glb). part 0: the body,
// coloured by its surface; part 1: the four wings, clear film between veins.
// INSTANCE_CUSTOM: wing beat 0..1 (0 perched), seed.
render_mode cull_disabled;
uniform float part = 0.0;
uniform vec3 colour = vec3(0.4, 0.04, 0.015);
varying float beat;

void vertex() {
	beat = INSTANCE_CUSTOM.x;
	if (part > 0.5) {
		float s = sign(VERTEX.z);
		// Fore and hind wings beat out of step; at rest they droop forward.
		float angle = mix(-0.16, 0.62 * sin(TIME * 190.0 + VERTEX.x * 9.0 + INSTANCE_CUSTOM.y * 40.0), beat);
		float out_ = abs(VERTEX.z) - 0.03;
		VERTEX.y += sin(angle) * out_;
		VERTEX.z = s * (0.03 + cos(angle) * out_);
		VERTEX.x += (1.0 - beat) * 0.18 * out_;
	}
}

float vein(float x, float w) { return smoothstep(w, 0.0, abs(fract(x) - 0.5) - 0.5 + w); }

void fragment() {
	if (part > 0.5) {
		// Long veins from the root, a lattice of cells between them, the
		// dark cell near the tip that every darter wears.
		vec2 q = UV;
		float longv = max(vein(q.y * 6.0 + q.x * 0.8, 0.06), smoothstep(0.05, 0.0, q.y));
		float cells = vein(q.x * 26.0 + floor(q.y * 6.0) * 0.5, 0.06) * 0.6;
		float spot = step(0.80, q.x) * step(q.x, 0.89) * step(q.y, 0.16);
		float ink = max(max(longv, cells), spot);
		float amber = smoothstep(0.16, 0.0, q.x);
		ALBEDO = mix(mix(vec3(0.75, 0.78, 0.76), vec3(0.55, 0.26, 0.05), amber), vec3(0.09, 0.05, 0.03), ink);
		ALPHA = mix(0.07 + 0.35 * amber, 0.7, ink) * mix(1.0, 0.45, beat);
		ROUGHNESS = 0.12;
		SPECULAR = 0.8;
	} else {
		ALBEDO = colour;
		ROUGHNESS = 0.42;
		SPECULAR = 0.55;
	}
}
