// The part of the surface that answers to what touches it (LiveWater.gd): a
// square of the world, its slopes in rg, its curvature in b, its height in a.
uniform sampler2D live_map : hint_default_black, filter_linear, repeat_disable;
// Where the square begins (x, z), one over its width, and how much it counts.
uniform vec4 live_at = vec4(0.0);

// How far a point lies inside it, 0 outside.
float live_here(vec2 x) {
	if (live_at.w <= 0.0) return 0.0;
	vec2 u = abs((x - live_at.xy) * live_at.z - 0.5);
	return live_at.w * (1.0 - smoothstep(0.42, 0.49, max(u.x, u.y)));
}

// Read smoothly between the cells: straight steps from one to the next would
// show as teeth along whatever the slope turns.
vec4 live_soft(vec2 u) {
	vec2 size = vec2(textureSize(live_map, 0));
	vec2 h = 0.5 / size;
	return (textureLod(live_map, u + vec2(-h.x, -h.y), 0.0) + textureLod(live_map, u + vec2(h.x, -h.y), 0.0)
		+ textureLod(live_map, u + vec2(-h.x, h.y), 0.0) + textureLod(live_map, u + h, 0.0)) * 0.25;
}

// `way` is the ground a pixel covers, as a vector away from the eye: far off,
// several of the grid's cells lie under one pixel and are taken together.
vec4 live_water(vec2 x, vec2 way) {
	vec2 u = (x - live_at.xy) * live_at.z;
	vec2 s = way * live_at.z * 0.25;
	vec4 moved = (live_soft(u - s * 1.5) + live_soft(u - s * 0.5) + live_soft(u + s * 0.5) + live_soft(u + s * 1.5)) * 0.25;
	// What moves about as fast as its own rings piles them into one ridge. Water
	// so steep would have fallen over: small slopes stay, great ones level off.
	moved.rg /= 1.0 + length(moved.rg) / 0.22;
	return moved;
}
