shader_type spatial;
// renderer: forward_plus
// Small ground clutter of the tidal flat (TidalNear.gd): crab burrow mouths,
// their pellets, half-buried shell and low ripple bands. Colour is per vertex.
render_mode cull_disabled;
uniform float wet = 0.05;
uniform vec3 tint = vec3(0.30, 0.25, 0.21);
varying vec3 own;
varying float rnd;

void vertex() {
	own = tint;
	rnd = INSTANCE_CUSTOM.x;
}

void fragment() {
	float g = fract(sin(rnd * 91.7 + 3.1) * 43758.5);
	vec3 c = own * (0.84 + 0.32 * g);
	float grain = fract(sin(dot(floor(FRAGCOORD.xy * 0.7), vec2(12.9898, 78.233))) * 43758.5);
	ALBEDO = c * (0.92 + 0.16 * grain);
	ROUGHNESS = mix(0.98, 0.86, wet);
	SPECULAR = mix(0.05, 0.0, smoothstep(0.5, 1.0, wet));
}
