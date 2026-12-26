shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Vertex-colored mineral, painted sheet, joinery and hardware; not for glazing.
// World-space pattern, scaled in metres. Works with geometry merged into a batch.
// No screen reads, no texture uploads, no second render pass.
global uniform vec3 day_light;
uniform float metal_mix : hint_range(0., 1.) = 0.15;
uniform float wall_mix : hint_range(0., 1.) = 0.0;
// Weathered fieldstone chunks only: pull linear stone albedo down from the
// sun-bleached chalk toward the slack grey of the authored masonry study.
uniform float masonry_mix : hint_range(0., 1.) = 0.0;
// Village walls only: spray texture, hairline cracks, sill damp and soil splash inside 12 m.
uniform float near_detail : hint_range(0., 1.) = 0.0;
varying vec3 wp;
varying vec3 wn;
float h3(vec3 p) {
	p = fract(p * vec3(.1031, .1030, .0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float val(vec3 p) {
	vec3 c = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(mix(h3(c),h3(c+vec3(1,0,0)),f.x),
				   mix(h3(c+vec3(0,1,0)),h3(c+vec3(1,1,0)),f.x),f.y),
			   mix(mix(h3(c+vec3(0,0,1)),h3(c+vec3(1,0,1)),f.x),
				   mix(h3(c+vec3(0,1,1)),h3(c+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 n = normalize(wn);
	float fp = max(length(dFdx(wp)), length(dFdy(wp)));
	float near_mask = 1.0-smoothstep(.006,.045,fp);
	float broad = val(wp*.73+vec3(4.8,9.2,1.7));
	float streak = val(wp*vec3(3.1,.30,2.9)+vec3(2.,11.,5.));
	float grain = val(wp*27.0+vec3(1.,.6,13.));
	float salt = smoothstep(.63,.86,streak+.08*(broad-.5))*(1.0-abs(n.y));
	float tone = .90 + .15*broad + (grain-.5)*.075*near_mask;
	// The harbour's sun is strong: at their painted values the walls burnt out
	// beside the front row (HarbourPlaster.gdshader keeps to the same half).
	// COLOR.a == 0 carries painted roof colours already in linear albedo; other
	// finishes keep their dark mineral vertex values and need the sun lift.
	float roof_paint = 1.0 - step(.05,COLOR.a);
	vec3 finish = max(COLOR.rgb,vec3(.008)) * tone * mix(mix(.34,.56,broad), 1.0, roof_paint);
	finish *= mix(1.0, .40, wall_mix);
	// Rain draws dirt down the upright faces and leaves moss at the joints.
	float upright = 1.0-smoothstep(.35,.75,abs(n.y));
	float tongue = val(vec3(wp.x*2.3,wp.y*.22,wp.z*2.3)+17.)*.65 + val(vec3(wp.x*6.7,wp.y*.5,wp.z*6.7)+5.)*.35;
	finish *= mix(vec3(1.),vec3(.40,.39,.34),smoothstep(.42,.72,tongue)*upright*.80);
	finish = mix(finish,finish*vec3(.62,.70,.48),smoothstep(.55,.75,val(wp*vec3(1.1,1.6,1.1)+41.))*upright*.55);
	if(masonry_mix > 0.0) {
		float stone_drift = val(wp*vec3(.27,.41,.27)+vec3(3.1,7.4,1.9))*.62+val(wp*vec3(.83,1.17,.83)+vec3(11.,2.,6.))*.38;
		float stone_shift = smoothstep(.34,.70,stone_drift);
		vec3 stone_grade = mix(vec3(.44,.51,.69),vec3(.55,.51,.58),stone_shift);
		finish *= mix(vec3(1.),stone_grade,masonry_mix);
	}
	float night = 1.0 - smoothstep(.22,.70,dot(day_light,vec3(.333333)));
	vec3 albedo = mix(finish, mix(finish*vec3(.80,.80,.74),vec3(.12,.122,.11),.12),salt*.37);
	// Close-range mineral detail: only inside 12 m, so the far wall colour stays put.
	if(near_detail > 0.0 && wall_mix > 0.5) {
		float ndist = length(CAMERA_POSITION_WORLD - wp);
		float near = 1.0 - smoothstep(7.0, 12.0, ndist);
		if(near > 0.001) {
			float lx = UV.x;
			float ly = UV.y;
			float spray = val(vec3(wp.x*137., wp.y*161., wp.z*137.) + 3.7);
			float mist = val(vec3(wp.x*17., wp.y*23., wp.z*17.) + 8.1);
			float grain = val(vec3(wp.x*41., wp.y*67., wp.z*41.) + 6.3);
			// Cement spray coat: fine aggregate over coarser trowelled clouds,
			// without the 1 cm lattice that read as mosaic blocks up close.
			albedo *= mix(1.0, (.86 + .22*spray)*(.91 + .16*mist)*(.94 + .12*grain), near*upright);
			// Soft trowel mottling and rain wash instead of outline-like contours.
			float mottle = val(vec3(wp.x*3.7, wp.y*2.1, wp.z*3.7) + 11.);
			albedo *= mix(1.0, .86 + .28*mottle, near*upright*.40);
			float wash = smoothstep(.58,.86, val(vec3(lx*2.3, ly*.50, 27.)));
			albedo = mix(albedo, albedo*.84, wash*near*.24*upright);
			// Short, broken hairline cracks high on the wall; no long loops.
			float c1 = abs(val(vec3(lx*13.0, ly*11.0, 3.1)) - .5);
			float c2 = abs(val(vec3(lx*25.0 + 7., ly*21.0, 9.3)) - .5);
			float gate = smoothstep(.72,.86, val(vec3(lx*5.1, ly*3.9, 17.3)));
			float crack = max(1.0 - smoothstep(.004,.014,c1), .55*(1.0 - smoothstep(.004,.012,c2)))*gate;
			albedo = mix(albedo, albedo*.48, crack*near*.46*upright);
			// Damp mineral trail below the three typical sill bands.
			float sill = 0.0;
			for(int k=0;k<3;k++) {
				float sy = .88 + float(k)*2.82;
				float below = sy - ly;
				float band = smoothstep(-.04,.05,below)*(1.0 - smoothstep(.04,.72,below));
				float at_x = smoothstep(.28,.60, val(vec3(lx*.90, 2.7, float(k)+3.)));
				float drip = 1.0 - smoothstep(.0,.085, abs(val(vec3(lx*8.6, 3.1, float(k)+11.)) - .5));
				sill = max(sill, band*at_x*mix(.35,1.0,drip));
			}
			albedo = mix(albedo, albedo*vec3(.38,.34,.28), sill*near*.92*upright);
			// Splashed soil and rain grit at the foot of the wall.
			float splash = (1.0 - smoothstep(.02,1.15,ly))*(.55 + .45*val(vec3(lx*7.5, 1.0, 4.2)));
			splash *= (.60 + .40*val(vec3(lx*42., ly*23., 6.3)));
			albedo = mix(albedo, albedo*vec3(.36,.29,.20), splash*near*.90);
		}
	}
	// The hill walls should not glow pale blue under moonlit ambient.
	albedo *= mix(1.0, .38, night*wall_mix);
	ALBEDO = albedo;
	// Selected room backs carry alpha .25 (warm bulb) or .75 (cool fluorescent).
	// The transparent glass is separate. About one window in three is lit.
	float warm = 1.0 - step(.05,abs(COLOR.a-.25));
	float cool = 1.0 - step(.05,abs(COLOR.a-.75));
	// Tone per house: amber to soft white bulbs, white to bluish or greenish
	// tubes, varied strength, and a few nominally lit rooms left dark.
	vec3 wpq = floor(wp * 64.0 + .5) / 64.0;
	vec3 tone_cell = floor(wpq / vec3(10.0, 13.0, 10.0));
	float th1 = h3(tone_cell + vec3(17.3, 5.1, 9.7));
	float th2 = fract(th1 * 7.37 + .19);
	vec3 warm_tone = mix(vec3(.95,.68,.42), vec3(1.0,.83,.58), th1);
	vec3 cool_tone = mix(vec3(.74,.87,1.0), vec3(.84,1.0,.93), th1);
	float glow_gain = th2 < .10 ? .03 : mix(.64, 1.48, th2);
	EMISSION = (warm_tone*warm + cool_tone*cool)*night*.55*glow_gain;
	ROUGHNESS = clamp(.77 + (streak-.5)*.17 + near_mask*(grain-.5)*.08 - metal_mix*.23,.39,.95);
	METALLIC = metal_mix*(.70+.26*broad);
	SPECULAR = .32 + .19*metal_mix;
	// Metric finite differences: subtle grazing highlights; near mask prevents distant shimmer.
	float gx = val((wp+vec3(.009,0.,0.))*27.+vec3(1.,.6,13.))-grain;
	float gy = val((wp+vec3(0.,.009,0.))*27.+vec3(1.,.6,13.))-grain;
	float gz = val((wp+vec3(0.,0.,.009))*27.+vec3(1.,.6,13.))-grain;
	vec3 grad = vec3(gx,gy,gz);
	vec3 perturbed = normalize(n - (grad - n*dot(n,grad))*.135*near_mask);
	NORMAL = normalize((VIEW_MATRIX * vec4(perturbed,0.)).xyz);
}
