// How a bird stands in the light of an open place, for every bird's shader.
// Belly and underwing look down on dark water and at each other, not at the sky.
float bird_shade(mat4 inv_view, vec3 normal) {
	float down = -(inv_view * vec4(normal, 0.0)).y;
	return 1.0 - .55 * smoothstep(-.35, .9, down);
}

// A smoothed normal may lean away from the eye at a thin edge: stood up again.
vec3 bird_facing(vec3 normal, vec3 view) {
	return normalize(normal + view * max(0.0, .02 - dot(normal, view)));
}
