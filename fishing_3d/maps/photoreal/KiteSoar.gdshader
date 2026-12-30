shader_type spatial;
render_mode cull_back;
#include "res://maps/photoreal/BirdShade.gdshaderinc"
// The black kite on the wing (FlockLooks.kite(), -z ahead, COLOR.r .5 a wing
// and 1 the tail). It mostly sails on spread wings, the hand hanging a little
// from a raised arm and the fingers turned up, steering with a twisted tail,
// and only now and then beats slowly. Its plumage is the sitting kite's
// (KiteSnag.gd): dark brown with a paler head, and from below a pale window at
// the root of the fingers and bars across the flight feathers.
uniform vec3 dark : source_color = vec3(.180, .149, .125);   // 2e2620
uniform vec3 back : source_color = vec3(.298, .227, .165);   // 4c3a2a
uniform vec3 brown : source_color = vec3(.545, .420, .290);  // 8b6b4a
uniform vec3 pale : source_color = vec3(.612, .522, .412);   // 9c8569
uniform vec3 window : source_color = vec3(.780, .730, .640);
uniform vec3 wax : source_color = vec3(.761, .604, .227);    // c29a3a
varying vec3 at;
varying float under;
float hash3(vec3 p) { p = fract(p * .1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = p - i;
	f = f * f * (3. - 2. * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() {
	at = VERTEX;
	under = smoothstep(.1, -.5, NORMAL.y);
	float id = float(INSTANCE_ID);
	float fold = clamp(INSTANCE_CUSTOM.b,0.0,1.0);
	float extent = abs(VERTEX.x) / .9;
	// Beats come in a short run when the flight path climbs, or once in a while.
	float burst = smoothstep(.70, .92, sin(TIME * .41 + id * 2.6) * .62 + clamp(INSTANCE_CUSTOM.r, 0., 1.) * .42);
	burst *= 1.0-fold;
	float phase = TIME * 7.2 + id * 1.83;
	float wing = smoothstep(.07, .6, extent) * step(.25, COLOR.r) * step(COLOR.r, .75);
	VERTEX.y += step(.25, COLOR.r) * step(COLOR.r, .75) * (-.060 * smoothstep(.45, .85, extent) * (1. - burst)
		+ (.070 - .035 * burst) * smoothstep(.78, 1.0, extent));
	float a = (.085 * (1. - burst) + sin(phase - extent * 1.5) * .46 * burst) * wing * sign(VERTEX.x);
	mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	VERTEX.xy = turn * VERTEX.xy;
	NORMAL.xy = turn * NORMAL.xy;
	float tail = step(.75, COLOR.r) * smoothstep(.11, .24, VERTEX.z);
	float twist = (sin(TIME * .83 + id * 3.7) * .26 + sin(TIME * 1.9 + id) * .08) * tail * (1.0-fold);
	mat2 lean = mat2(vec2(cos(twist), sin(twist)), vec2(-sin(twist), cos(twist)));
	VERTEX.xy = lean * VERTEX.xy;
	NORMAL.xy = lean * NORMAL.xy;
	// Fold in three sections, like the gull but with the longer broad hand.
	if (COLOR.r > .25 && COLOR.r < .75) {
		float x=abs(at.x), side=sign(at.x);
		float z=-.08+min(x-.035,.32)*.82-clamp(x-.355,0.0,.25)*.72+max(x-.605,0.0)*.83;
		float w=smoothstep(.035,.16,x)*fold;
		vec3 shut=vec3(side*(.073+.035*sin(x/.915*PI)+at.z*.15),.019+at.y*.8+at.z*.15+smoothstep(.3,.6,x)*.023,z);
		VERTEX=mix(VERTEX,shut,w);
		NORMAL=normalize(mix(NORMAL,vec3(side*.70,.70,0.0),.9*w));
	} else if (COLOR.r < .25) {
		float h=1.0-smoothstep(-.24,-.13,at.z);
		float a=(INSTANCE_CUSTOM.g-.5)*4.0*h*fold;
		mat2 head=mat2(vec2(cos(a),-sin(a)),vec2(sin(a),cos(a)));
		VERTEX.xz=vec2(0.0,-.15)+head*(VERTEX.xz-vec2(0.0,-.15));
		NORMAL.xz=head*NORMAL.xz;
	}
}
void fragment() {
	float x = abs(at.x), z = at.z;
	float mottle = vnoise(at * vec3(34., 34., 15.));
	float streak = vnoise(at * vec3(95., 95., 17.) + 3.);
	// Bars fade into their middle tone once too fine for the screen to hold.
	float fine = 1. - smoothstep(.25, .7, fwidth(z * 30.));
	vec3 col = back * (.82 + .36 * mottle);
	if (COLOR.r > .75) {
		float bar = mix(.5, smoothstep(.35, .65, abs(fract(z * 15.) - .5) * 2.), fine);
		col = mix(mix(back, brown, .35), dark, bar * .45);
		col = mix(col, mix(brown, pale, .35), under * .45 * (1. - bar * .6));
	} else if (COLOR.r > .25) {
		// How far back across the wing: its front edge swings out from the body.
		float lead = -.115 - .069 * smoothstep(.04, .40, x) + .062 * smoothstep(.45, .665, x);
		float chord = (z - lead) / .25;
		float flight = max(smoothstep(.34, .50, chord), smoothstep(.62, .68, x));
		float bar = mix(.5, smoothstep(.3, .7, abs(fract(z * 27. + x * 1.4) - .5) * 2.), fine);
		// Above: dark, with a paler band slanting across the inner coverts.
		float band = (1. - smoothstep(.018, .055, abs(z - (.035 - x * .16)))) * (1. - smoothstep(.38, .55, x));
		col = mix(col, dark, flight);
		col = mix(col, mix(brown, pale, .4) * (.8 + .4 * streak), band * .7 * (1. - under));
		// Below: warm coverts, barred grey flight feathers, the pale window.
		vec3 lining = mix(back, brown, .55 * streak + .15);
		vec3 quills = mix(mix(pale, back, .55), dark, bar * .42);
		vec3 below = mix(lining, quills, flight);
		float win = 1. - smoothstep(.6, 1.15, length(vec2((x - .63) / .095, (z + .025) / .095)) + (mottle - .5) * .5);
		below = mix(below, mix(window, pale, bar * .65), win);
		col = mix(col, below, under);
		col = mix(col, dark, smoothstep(.75, .83, x));
	} else {
		vec3 belly = mix(back, brown, .35 + .65 * smoothstep(-.02, .12, z)) * (.6 + .8 * streak);
		col = mix(col, belly, under);
		float head = 1. - smoothstep(-.19, -.12, z);
		col = mix(col, mix(pale, back, smoothstep(.45, .75, streak) * .6), head);
		col = mix(col, dark, (1. - smoothstep(.010, .019, length(vec3(x - .037, at.y - .022, z + .228)))));
		col = mix(col, wax, 1. - smoothstep(.006, .010, abs(z + .268)));
		col = mix(col, dark * .6, 1. - smoothstep(-.284, -.278, z));
	}
	col *= .66; // A dark bird: full sun on it bleached the plumage to sand.
	ALBEDO = col;
	ROUGHNESS = .78;
	SPECULAR = .14;
	// The sky's light comes through the thin quills a little.
	EMISSION = col * under * .07 * step(.25, COLOR.r);
	AO = bird_shade(INV_VIEW_MATRIX, NORMAL);
	AO_LIGHT_AFFECT = .35;
}
