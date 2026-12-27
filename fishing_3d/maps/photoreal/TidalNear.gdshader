shader_type spatial;
// renderer: forward_plus
// Small ground clutter of the tidal flat (TidalNear.gd): crab burrow mouths,
// their pellets, half-buried shell and low ripple bands. Colour is per vertex.
render_mode cull_disabled;
uniform float wet = 0.05;
// The mesh's own colour is read at half strength (dark burrow mouths, pellets
// and shell); a clod of mud keeps its full mud colour.
uniform float gain = 0.5;
uniform vec3 tint = vec3(0.30, 0.25, 0.21);
// 0 by day, 1 at night: pale shell, shards and pellets drop to the same dim
// blue-grey as the night mud instead of standing up as white flecks.
uniform float night = 0.0;
varying vec3 own;
varying float rnd;
varying vec3 vcol;
varying vec3 world_at;

void vertex() {
	own = tint;
	vcol = COLOR.rgb;
	rnd = INSTANCE_CUSTOM.x;
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Drowned burrows, pellets and shells do not show in the water's mirror.
	if (CAMERA_POSITION_WORLD.y < 0.0 && world_at.y < 0.0) discard;
	float g = fract(sin(rnd * 91.7 + 3.1) * 43758.5);
	// Mesh colours carry rim/dark burrow mouths, pellets and shell bands.
	vec3 c = vcol * gain * (0.86 + 0.28 * g);
	if (night > 0.0) {
		float nl = dot(c, vec3(0.30, 0.59, 0.11));
		c = mix(c, vec3(nl) * vec3(0.44, 0.52, 0.70), night);
	}
	float grain = fract(sin(dot(floor(FRAGCOORD.xy * 0.7), vec2(12.9898, 78.233))) * 43758.5);
	ALBEDO = c * (0.92 + 0.16 * grain);
	ROUGHNESS = mix(0.98, 0.86, wet);
	SPECULAR = mix(0.05, 0.0, smoothstep(0.5, 1.0, wet));
}
