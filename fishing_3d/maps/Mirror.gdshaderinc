// The picture in the water (`surface`), read through the camera that drew it
// (maps/PlanarMirror.gd passes it), so that a turn or a step taken since the
// picture does not drag the reflection along with the view. It lives in maps/,
// not maps/photoreal/, because the web tier's water reads it too.
//
// Everything is measured as the view measures it: 0 to 1 across the screen,
// upside down, as the mirror camera sees things. mirror_tex() then finds that
// in the picture itself.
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

// Where the picture holds what flat water shows to an eye at `eye` looking
// at `at`: found from the point where that ray meets y = 0, the plane the
// mirror turns over.
vec2 mirror_uv(vec3 eye, vec3 at, vec2 screen_uv, float flip) {
	if (mirror_given && eye.y > 0.0 && eye.y - at.y > 0.0001) {
		vec3 on = eye + (at - eye) * (eye.y / (eye.y - at.y));
		vec4 c = mirror_vp * vec4(on, 1.0);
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
