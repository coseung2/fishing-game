shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// Jeju sea foam: the same swell-driven white water as maps/Foam.gdshader, but
// lit by the scene instead of the weather shader's unlit day colour, so it is
// white in clear daylight and goes dark with the sea at night.
uniform vec3 foam_color : source_color = vec3(0.92, 0.95, 0.95);
uniform float strength = 1.0;
uniform float length_m = 26.0;
uniform float speed = 1.0;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
#include "res://maps/Swell.gdshaderinc"
void fragment(){
	float t=TIME*speed;
	float x=UV.x*length_m;
	float swell=swell_shape(wp.xz,swell_time);
	float surge=smoothstep(-.3,.9,swell);
	// How far out the white water reaches this moment, ragged along the edge.
	float reach=.28+.82*surge+(n(vec2(x*.25,t*.3))-.5)*.30;
	float inside=1.-smoothstep(reach-.22,reach+.08,UV.y);
	// Lace: holes and threads, never a solid sheet except right at the rock.
	float lace=n(vec2(x*2.2,UV.y*16.-t*.7))*.6+n(vec2(x*.8+5.,UV.y*7.+t*.35))*.4;
	float threads=smoothstep(.38,.58,lace);
	float foam=inside*threads*(.72+.28*surge);
	// A thick white collar where the water meets the rock, never a hairline.
	foam=max(foam,(1.-smoothstep(.04,.34+.18*surge,UV.y))*(.58+.42*smoothstep(.22,.52,n(vec2(x*3.,t*.5))))*.97);
	// Fizz left behind as the water drains.
	foam=max(foam,step(.76,n(vec2(x*6.,UV.y*24.+t*.6)))*inside*.72);
	ALBEDO=foam_color;
	EMISSION=foam_color*.18;
	ROUGHNESS=.92;
	SPECULAR=.0;
	METALLIC=0.;
	ALPHA=clamp(foam*strength,0.,.96)*(1.-smoothstep(.80,1.,UV.y));
}
