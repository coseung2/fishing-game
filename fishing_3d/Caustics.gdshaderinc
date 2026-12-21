// Tank-local light field shared by the back wall and the fish.
float water_light(vec2 p, float t) {
	vec2 q = p * 5.0;
	q += 0.75 * sin(q.yx * 1.47 + vec2(t, -t * 0.71));
	float line = sin(q.x + t * 0.63) + cos(q.y - t) + 0.42 * sin(q.x + q.y + t);
	return 1.0 - smoothstep(0.0, 0.23, abs(line));
}
