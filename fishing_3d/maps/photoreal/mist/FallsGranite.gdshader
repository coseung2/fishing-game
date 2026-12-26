shader_type spatial;
render_mode cull_disabled;
global uniform float rain_wet; // 0 dry, 1 soaked: WeatherLook.gd
// renderer: forward_plus
// A rock face or an earth bank (BankFace.gd): one scan laid on it from three
// sides, another (lichen and moss, leaf litter) where it lies flat enough to
// hold any, water marks down it, and soaked where it stands in the stream.
// COLOR.r: how open the point lies, 0 deep in a seam.
uniform sampler2D body_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D body_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D body_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D over_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D over_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D over_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 body_tint : source_color = vec3(1.0);
uniform float body_gain = 1.0;
uniform float body_scale = 0.4;
uniform float body_mean = 0.24; // the scan's own mean, for evening it out
uniform float body_mute = 0.0; // how much of its colour is taken from it
uniform float body_depth = 1.15;
uniform float over_gain = 1.0;
uniform float over_scale = 0.4;
// How much of the face the growth takes, and the dark water marks.
uniform float grown = 0.5;
uniform float streaks = 0.7;
uniform float layers = 0.0; // the bands of soil it was laid down in
uniform float water_y = 0.0;
// Mist-only adaptation of BankFace, preserving the map's exact granite scans.
// x: notch centre, y: measured spill crest, z: cliff front at this crest.
uniform vec3 spill_origin = vec3(0.0);
uniform float spill_half = 0.70; // MistFallsFlow.LIP_HALF and SPREAD
uniform float spill_spread = 0.72;
varying vec3 wp;
varying vec3 wn;
float h(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + 1.0), f.x), f.y); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
vec3 lay(sampler2D t, vec3 p, vec3 w) { return texture(t, p.zy).rgb * w.x + texture(t, p.xz).rgb * w.y + texture(t, p.xy).rgb * w.z; }
vec3 bump(sampler2D t, vec3 p, vec3 w, vec3 nrm, float depth) {
	vec3 x = texture(t, p.zy).rgb * 2.0 - 1.0;
	vec3 y = texture(t, p.xz).rgb * 2.0 - 1.0;
	vec3 z = texture(t, p.xy).rgb * 2.0 - 1.0;
	return normalize(nrm + (vec3(0.0, x.y, x.x) * w.x + vec3(y.x, 0.0, y.y) * w.y + vec3(z.x, z.y, 0.0) * w.z) * depth);
}
// The same scan turned and shifted, laid in broad patches among the first: its
// strongest cracks would otherwise come round every 2.8 m on one wide face.
const mat2 TURN = mat2(vec2(-0.669, 0.743), vec2(-0.743, -0.669));
vec2 turned(vec2 q) { return TURN * q * 0.83 + vec2(0.37, 0.61); }
vec3 lay_turned(sampler2D t, vec3 p, vec3 w) { return texture(t, turned(p.zy)).rgb * w.x + texture(t, turned(p.xz)).rgb * w.y + texture(t, turned(p.xy)).rgb * w.z; }
vec3 bump_turned(sampler2D t, vec3 p, vec3 w, vec3 nrm, float depth) {
	vec2 x = (texture(t, turned(p.zy)).rg * 2.0 - 1.0) * TURN;
	vec2 y = (texture(t, turned(p.xz)).rg * 2.0 - 1.0) * TURN;
	vec2 z = (texture(t, turned(p.xy)).rg * 2.0 - 1.0) * TURN;
	return normalize(nrm + (vec3(0.0, x.y, x.x) * w.x + vec3(y.x, 0.0, y.y) * w.y + vec3(z.x, z.y, 0.0) * w.z) * depth);
}
void fragment() {
	// The mirror looks up from under the water (it lacks the eye's own layer,
	// ScanTrees.EYE_LAYER): what stands below the surface is not in it.
	if ((CAMERA_VISIBLE_LAYERS & 4u) == 0u && wp.y < water_y - 0.02) discard;
	vec3 nrm = normalize(wn);
	vec3 w = pow(abs(nrm), vec3(5.0));
	w /= w.x + w.y + w.z;
	// Two sizes of the scan together, so that its repeat does not show.
	vec3 p = vec3(wp.x, -wp.y, wp.z);
	float patchy = n(wp.xz * 0.31 + wp.y * 0.23);
	vec3 one = lay(body_colour, p * body_scale, w);
	vec3 two = lay_turned(body_colour, p * body_scale, w);
	// The patches part along the stone's own lights and darks, not on a soft line.
	float other = n(vec2(wp.x + wp.z, wp.y * 1.3) * 0.42 + 17.0) * 0.7 + n(vec2(wp.x - wp.z, wp.y) * 1.1) * 0.3;
	other = smoothstep(-0.10, 0.10, other - 0.5 + (two.g - one.g) * 0.35);
	vec3 c = mix(one, two, other) * (0.55 + 0.9 * lay(body_colour, p * body_scale * 0.23, w).g / body_mean * 0.5);
	c = mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))), body_mute);
	c *= body_tint * body_gain * mix(0.78, 1.16, patchy);
	if (layers > 0.0) {
		float bed = n(vec2((wp.x + wp.z) * 0.13 + 9.0, wp.y * 5.5 + 1.4 * n(wp.xz * 0.5)));
		c *= mix(vec3(1.0), mix(vec3(0.62, 0.60, 0.58), vec3(1.34, 1.28, 1.16), smoothstep(0.3, 0.7, bed)), layers);
	}
	vec3 a = mix(lay(body_arm, p * body_scale, w), lay_turned(body_arm, p * body_scale, w), other);
	vec3 nn = normalize(mix(bump(body_relief, p * body_scale, w, nrm, body_depth), bump_turned(body_relief, p * body_scale, w, nrm, body_depth), other));
	// Growth: on what faces up, and in blotches on the rest.
	float blot = n(vec2(wp.x + wp.z, wp.y) * 1.3) * 0.6 + n(vec2(wp.x - wp.z, wp.y * 1.4) * 4.1) * 0.4;
	float g = smoothstep(0.30, 0.75, nn.y * 0.75 + blot * 0.62 - 0.55 + grown * 0.6);
	g *= smoothstep(water_y + 0.05, water_y + 0.7, wp.y + blot * 0.4);
	// Just the reported right-hand face, not all granite: heights and offsets
	// fitted to this one cliff, to be measured again if its stones move. Geometric projection
	// weights suppress elongated top-down moss on upright faces with rounded
	// lighting normals. Body scan, silhouette, other moss and mesh stay intact.
	float moss_patch=smoothstep(.82,1.09,wp.x-spill_origin.x)*(1.-smoothstep(1.86,2.17,wp.x-spill_origin.x))
		*smoothstep(1.79,2.09,wp.y)*(1.-smoothstep(2.91,3.19,wp.y))*smoothstep(spill_origin.z-1.40,spill_origin.z-.49,wp.z);
	vec3 geo=abs(cross(dFdx(wp),dFdy(wp)));
	vec3 gw=pow(geo/max(max(geo.x,geo.y),max(geo.z,.000001)),vec3(3.0));
	gw/=max(dot(gw,vec3(1.)),.00001);
	vec3 moss_w=mix(w,gw,moss_patch*.85);
	vec3 oc = lay(over_colour, p * over_scale, moss_w) * over_gain;
	vec3 oa = lay(over_arm, p * over_scale, moss_w);
	c = mix(c, oc, g);
	a = mix(a, oa, g);
	nn = normalize(mix(nn, bump(over_relief, p * over_scale, moss_w, nrm, 1.0), g));
	// Water marks, running down from the seams.
	float run = n(vec2((wp.x + wp.z) * 2.3, wp.y * 0.16)) * 0.6 + n(vec2((wp.x + wp.z) * 7.0, wp.y * 0.3 + 5.0)) * 0.4;
	run=mix(run,blot,moss_patch*.79);
	c *= 1.0 - streaks * 0.62 * smoothstep(0.52, 0.76, run) * (1.0 - g) * (1.0 - abs(nrm.y));
	float open = COLOR.r;
	c *= mix(0.34, 1.0, smoothstep(0.1, 0.85, open));
	// Drawn up unevenly into the soil or the stone.
	float line = water_y + 0.05 + 0.42 * pow(n(vec2(wp.x + wp.z, 3.0) * 0.9), 2.0) + 0.14 * n(vec2(wp.x - wp.z, wp.y) * 3.1);
	float wet = max(1.0 - smoothstep(line - 0.04, line + 0.30, wp.y), 0.0);
	c = mix(c, c * vec3(0.46, 0.52, 0.36), wet);
	float travel_fraction = clamp((spill_origin.y - wp.y) / max(spill_origin.y, 1.0), 0., 1.);
	float main_x = spill_origin.x + .13*travel_fraction + .09*sin(travel_fraction*4.6)*travel_fraction;
	float side_x = spill_origin.x + mix(-.31, -.78, smoothstep(.01,.31,travel_fraction)) - .18*sin(travel_fraction*5.5);
	// Outer extent measured from actual fall/film edges, not their centre.
	float main_r=spill_half-.09*smoothstep(0.,.24,travel_fraction)+spill_spread*smoothstep(.22,1.,travel_fraction);
	float film_r=.064;
	float edge_distance=min(abs(wp.x-main_x)-main_r,abs(wp.x-side_x)-film_r);
	float reach=.45+.31*clamp(.61*blot+.39*run,0.,1.);
	float crossing=1.-smoothstep(max(.14,reach-.34),reach,edge_distance);
	float runoff=crossing*smoothstep(spill_origin.z-1.85,spill_origin.z-.52,wp.z)
		*(1.-smoothstep(spill_origin.y-.02,spill_origin.y+.22,wp.y))*smoothstep(-.12,.21,wp.y);
	c*=mix(vec3(1.),vec3(.47,.485,.49),runoff*(.86+.14*blot));
	ALBEDO = c * mix(1.0, 0.62, rain_wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(FRONT_FACING ? nn : -nn, 0.0)).xyz);
	ROUGHNESS = mix(mix(max(a.g, 0.72), 0.66, wet), 0.38, rain_wet);
	// Wet, but no mirror: a flat block face must not flash as one bright tile.
	ROUGHNESS = mix(ROUGHNESS, .36+.16*(1.-blot),runoff*.92);
	SPECULAR = mix(mix(0.22, 0.12, wet),.34,runoff);
	AO = a.r * mix(0.45, 1.0, open);
	AO_LIGHT_AFFECT = 0.45;
}
