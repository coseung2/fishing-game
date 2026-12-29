shader_type spatial;
// The sitting kite's plumage (KiteSnag.gd): the mesh's own colours, broken by
// fine streaks lying along the body.
varying vec3 own;
float hash3(vec3 p) { p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = p - i;
	f = f * f * (3. - 2. * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() { own = VERTEX; }
void fragment() {
	float streak = vnoise(own * vec3(130., 45., 34.));
	float mottle = vnoise(own * 38. + 4.);
	ALBEDO = COLOR.rgb * (.68 + .42 * streak + .22 * mottle);
	ROUGHNESS = .7;
	SPECULAR = .22;
}
