shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// White water where the swell meets rock or mud. UV.y runs from the rock or
// shore edge (0) out to sea (1); UV.x along the edge. Each swell surges in,
// thickens into lacy foam against the rock and drains back; between surges
// a thin wet line of bubbles stays at the edge. The surges follow the same
// three swells as Water.gdshader and MapBase.swell_at, on the same clock
// (swell_time, the place's own, set each frame by MapBase), so the foam
// pulses with the water and the floats.
uniform vec3 foam_color : source_color = vec3(0.95, 0.97, 0.97);
uniform float strength = 1.0;
// Metres of edge per UV.x unit, so lace keeps its size on long bands.
uniform float length_m = 40.0;
uniform float speed = 1.0;
uniform float swell_time = 0.0;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);q=fract(q);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
void fragment(){
	float t=TIME*speed;
	float x=UV.x*length_m;
	// The same swell as the water surface, on the same clock: in phase per place.
	float s=swell_time;
	float m=.65+.7*n(wp.xz*.013+vec2(s*.02,0.));
	float swell=(sin(dot(wp.xz,vec2(.11,.19))-s*.9)*.5
		+sin(dot(wp.xz,vec2(-.23,.07))-s*1.3)*.3
		+sin(dot(wp.xz,vec2(.05,-.29))-s*1.7+2.*n(wp.xz*.031))*.2)*m;
	float surge=smoothstep(-.3,.9,swell);
	// How far out the white water reaches this moment, ragged along the edge.
	float reach=.08+.6*surge+(n(vec2(x*.25,t*.3))-.5)*.25;
	float inside=1.-smoothstep(reach-.15,reach+.05,UV.y);
	// Lace: holes and threads, never a solid sheet except right at the rock.
	float lace=n(vec2(x*2.2,UV.y*16.-t*.7))*.6+n(vec2(x*.8+5.,UV.y*7.+t*.35))*.4;
	float threads=smoothstep(.48,.7,lace);
	float foam=inside*threads*(.55+.45*surge);
	// The thin white line where water meets rock, thickest after a surge.
	foam=max(foam,(1.-smoothstep(0.,.1+.12*surge,UV.y))*smoothstep(.3,.6,n(vec2(x*3.,t*.5)))*.9);
	// Fizz left behind as the water drains.
	foam=max(foam,step(.82,n(vec2(x*6.,UV.y*24.+t*.6)))*inside*.6);
	ALBEDO=foam_color;
	ALPHA=clamp(foam*strength,0.,1.)*(1.-smoothstep(.6,1.,UV.y));
}
