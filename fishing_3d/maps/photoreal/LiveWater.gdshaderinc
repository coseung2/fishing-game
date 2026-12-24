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

// `way` is the ground a pixel covers, as a vector away from the eye: far off,
// several of the grid's cells lie under one pixel and are taken together.
vec4 live_water(vec2 x, vec2 way) {
	vec2 u = (x - live_at.xy) * live_at.z;
	vec2 s = way * live_at.z * 0.25;
	return (textureLod(live_map, u - s * 1.5, 0.0) + textureLod(live_map, u - s * 0.5, 0.0)
		+ textureLod(live_map, u + s * 0.5, 0.0) + textureLod(live_map, u + s * 1.5, 0.0)) * 0.25;
}
