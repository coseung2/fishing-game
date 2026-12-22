shader_type spatial;
// renderer: forward_plus
// The stick itself (Chemlight.gd): glowing liquid behind clear plastic, with a
// bubble at its upper end.
uniform float level = 0.0;
uniform vec3 glow : source_color = vec3(0.62, 1.0, 0.22);
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float bubble = smoothstep(0.86, 0.90, UV.y);
	vec3 body = mix(glow, vec3(0.82, 1.0, 0.70), 0.35);
	ALBEDO = vec3(0.30, 0.36, 0.22);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	EMISSION = body * level * mix(3.2, 0.9, bubble) * (1.0 - 0.45 * rim);
}
