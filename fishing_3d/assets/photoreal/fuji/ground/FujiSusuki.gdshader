shader_type spatial;
// renderer: forward_plus
// Opaque, closed culms, folded blades, spikelets and awns. COLOR.a is the
// botanical part (not opacity). Real silhouettes; no painted alpha seed heads.
#include "res://maps/Wind.gdshaderinc"
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
global uniform float rain_wet;
varying vec3 pigment;
varying float organ;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float high = max(at.y - root.y, 0.0);
	vec2 bend = wind_sway(root, length(MODEL_MATRIX[1].xyz)*1.7, TIME, 2.5) * high*high;
	at.xz += bend;
	at.y -= dot(bend,bend)*.25;
	at.y += ground_lift(root.xz, 4.5);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	pigment = COLOR.rgb;
	organ = COLOR.a;
}

void fragment() {
	// Interpolated dry/gold/green pigment, optical midrib, longitudinal fibres
	// and fibrous, non-glossy plumes. Fade fine lines before they alias.
	float blade = smoothstep(.18,.28,organ)*(1.-smoothstep(.46,.55,organ));
	float plume = smoothstep(.75,.87,organ);
	float rib = 1.-smoothstep(.025,.11,abs(UV.x-.5));
	float thread = sin(100.*UV.x+.8*sin(8.*UV.y));
	thread *= 1.-smoothstep(.7,3.,fwidth(UV.x)*100.);
	vec3 c = pigment * (1.+blade*(.12*rib+.045*thread));
	ALBEDO = c * mix(1.,.70,rain_wet);
	ROUGHNESS = mix(.73+.16*plume+.045*blade*thread,.52,rain_wet);
	SPECULAR = mix(.09,.19,rain_wet);
	AO = mix(.76,1.,smoothstep(.0,.75,UV.y));
	AO_LIGHT_AFFECT=.12;
	BACKLIGHT = c * (.10+.18*blade+.32*plume);
}
