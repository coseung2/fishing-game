// Shared by Crown.gdshader (web) and CrownLit.gdshader (photoreal tier).
// Crowns are a few crossed sheets, so two things give them away: they stand
// still, and a sheet seen edge-on reads as a flat fin. crown_vertex() sways
// the whole crown from its base (two slow swings, so no two trees move
// alike) and flutters the leaves; crown_edge() is how squarely the camera
// sees the sheet (0 edge-on .. 1 face-on), for the fragment to thin out
// sheets turned away.
#include "res://maps/Wind.gdshaderinc"
uniform float breeze = 1.0;
varying vec3 crown_sheet_view;
// Returns the sheet's facing in view space, for the crown_sheet_view varying
// (a varying can only be written in vertex() itself).
vec3 crown_vertex(inout vec3 v, vec3 n, mat4 model, mat4 modelview, float t) {
	vec3 p = model[3].xyz;
	float h = clamp(v.y, 0.0, 1.0);
	float tall = length(model[1].xyz);
	float ph = w_hash(floor(p.x * 1.7) + floor(p.z * 1.7) * 31.0) * 6.283;
	float sway = sin(t * 0.83 + ph) * 0.6 + sin(t * 1.37 + ph * 1.9) * 0.3 + sin(t * 0.31 + ph * 0.6) * 0.5;
	vec2 dir = normalize(wind_dir);
	// Lean in metres at the top: about 1.5 % of the height, bent at the base.
	vec2 lean = dir * sway * 0.015 * tall * h * h * breeze;
	// Leaves: a quick shiver that differs across the crown.
	float leaf = sin(t * 5.1 + ph * 3.0 + (v.x + v.z) * 19.0 + v.y * 11.0) * 0.012 * tall * h * breeze;
	vec3 push = vec3(lean.x + leaf * dir.y, leaf * 0.4, lean.y - leaf * dir.x);
	if (gust > 0.0) {
		vec2 g = wind_push(p, t, 1.0) * h * h * 0.28;
		push += vec3(g.x, 0.0, g.y);
	}
	v += inverse(mat3(model)) * push;
	return normalize((modelview * vec4(n, 0.0)).xyz);
}
float crown_edge(vec3 view) {
	return abs(dot(normalize(crown_sheet_view), view));
}
