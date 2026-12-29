// The picture in the water (`surface`), read through the camera that drew it
// (maps/PlanarMirror.gd passes it), by the way the water throws the view. A
// turn taken since the picture then leaves the reflection where it was, and so
// does a step for what is far off: the woods across the water, the sky. What
// stands close by is off by the step until the next picture. It lives in maps/,
// not maps/photoreal/, because the web tier's water reads it too.
//
// Everything is measured as the view measures it: 0 to 1 across the screen,
// upside down, as the mirror camera sees things. mirror_tex() then finds that
// in the picture itself, which is a little wider than the view so that a turn
// before the next picture finds something at the edges; mirror_read() reads
// it there.
//
// `flip` is sign(PROJECTION_MATRIX[1][1]): which way up this renderer draws.
//
// PlanarMirror.uv, way_uv and tex do the same sums in GDScript for
// tests/MirrorProjectionTrial.gd; change both together.

// The projection times the view of the camera that drew the picture.
uniform mat4 mirror_vp;
// False until PlanarMirror passes a camera (tools that fill `surface`
// themselves): the picture is then taken to be this very view's.
uniform bool mirror_given = false;
// The view's share of the picture, across and down (1: no wider than it).
uniform float mirror_narrow = 1.0;
// One over the metres past the water at which what it mirrors is taken to
// stand (0: endlessly far).
uniform float mirror_nearness = 0.0;

vec2 mirror_tex(vec2 uv) {
	return (uv - 0.5) * mirror_narrow + 0.5;
}

// The picture at `uv`, the coordinate kept within low..high. Past a side or
// the bottom of a widened picture (a turn that outran the margin) it gives
// over to the sky along the picture's top rather than drawing out the edge.
// Above the top is left to the edge: that is the sky as it stands there.
vec3 mirror_read(sampler2D picture, vec2 uv, float low, float high) {
	vec2 t = mirror_tex(uv);
	vec3 seen = texture(picture, clamp(t, vec2(low), vec2(high))).rgb;
	if (mirror_narrow < 1.0) {
		float past = max(max(-t.x, t.x - 1.0), t.y - 1.0);
		if (past > 0.0) {
			vec3 sky = (textureLod(picture, vec2(0.2, 0.03), 0.0).rgb + textureLod(picture, vec2(0.5, 0.03), 0.0).rgb
				+ textureLod(picture, vec2(0.8, 0.03), 0.0).rgb) / 3.0;
			seen = mix(seen, sky, smoothstep(0.0, 0.03, past));
		}
	}
	return seen;
}

// Where the picture holds what flat water shows to an eye at `eye` looking
// at `at`: the ray meets y = 0, the plane the mirror turns over, and what is
// mirrored stands on past that point as the mirror camera sees it.
vec2 mirror_uv(vec3 eye, vec3 at, vec2 screen_uv, float flip) {
	if (mirror_given && eye.y > 0.0 && eye.y - at.y > 0.0001) {
		vec3 on = eye + (at - eye) * (eye.y / (eye.y - at.y));
		// The point 1 / mirror_nearness past `on`; a bare direction at 0.
		vec3 way = normalize(on - vec3(eye.x, -eye.y, eye.z));
		vec4 c = mirror_vp * vec4(on * mirror_nearness + way, mirror_nearness);
		if (c.w > 0.0001) {
			return vec2(0.5) + vec2(0.5, 0.5 * flip) * c.xy / c.w;
		}
	}
	return vec2(screen_uv.x, 1.0 - screen_uv.y);
}

// The same for a ray thrown off the water toward `way` (world, going up).
// Only with mirror_given.
vec2 mirror_way_uv(vec3 way, float flip) {
	vec4 c = mirror_vp * vec4(way, 0.0);
	return vec2(0.5) + vec2(0.5, 0.5 * flip) * c.xy / max(c.w, 0.12);
}
